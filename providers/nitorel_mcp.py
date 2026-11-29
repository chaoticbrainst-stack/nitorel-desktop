#!/usr/bin/env python3
"""Read-only Nitorel MCP client. Credentials stored via Secret Service."""
import base64
import hashlib
import json
import secrets
import subprocess
import sys
import time
import urllib.request
import urllib.parse
import urllib.error
from http.server import HTTPServer, BaseHTTPRequestHandler
from datetime import date

AUTH = "https://auth.nitorel.com"
MCP = "https://mcp.nitorel.com/mcp"
VERSION = "2025-06-18"
ATTRS = ["application", "com.nitorel.desktop", "service", "nitorel-mcp"]

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None

def http(url, body=None, token=None, form=False):
    if not (url.startswith(AUTH+"/") or url == MCP):
        raise ValueError("Unexpected endpoint")
    headers = {"Accept":"application/json, text/event-stream", "User-Agent":"NitorelDesktop/0.1 (Linux; MCP client)"}
    if token:
        headers["Authorization"] = "Bearer "+token
        headers["MCP-Protocol-Version"] = VERSION
    data = None
    if body is not None:
        data = (urllib.parse.urlencode(body) if form else json.dumps(body)).encode()
        headers["Content-Type"] = "application/x-www-form-urlencoded" if form else "application/json"
    request = urllib.request.Request(url, data=data, headers=headers)
    try:
        with urllib.request.build_opener(NoRedirect()).open(request, timeout=20) as response:
            raw = response.read(2000001)
            if len(raw)>2000000:
                raise ValueError("Response too large")
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        e.nitorel_endpoint = urllib.parse.urlsplit(url).netloc + urllib.parse.urlsplit(url).path
        e.nitorel_method = request.get_method()
        e.nitorel_cf_mitigated = e.headers.get("cf-mitigated","") == "challenge"
        raise

def metadata():
    m = http(AUTH+"/.well-known/oauth-authorization-server")
    for k in ("registration_endpoint","authorization_endpoint","token_endpoint"):
        u = m.get(k,"")
        if not u.startswith(AUTH+"/"):
            raise ValueError("Unexpected OAuth endpoint")
    return m

def secret(action, value=None):
    cmd = ["secret-tool",action]
    if action == "store":
        cmd += ["--label=Nitorel Desktop MCP"]
    p = subprocess.run(cmd+ATTRS,input=value,text=True,capture_output=True,timeout=60)
    if action == "lookup" and p.returncode == 1:
        return None
    if p.returncode:
        raise ValueError("OS keyring operation failed")
    return p.stdout.strip()

def save(session):
    secret("store",json.dumps(session))

class McpFailure(Exception):
    pass


def rpc(token, method, params=None, notification=False):
    msg = {"jsonrpc":"2.0","method":method,"params":params or {}}
    if not notification:
        msg["id"] = 1
    r = http(MCP,msg,token)
    if notification:
        return {}
    if r.get("id") != 1 or "error" in r:
        raise ValueError("MCP request rejected")
    result = r.get("result",{})
    if result.get("isError"):
        for item in result.get("content", []):
            msg = item.get("text", "") if isinstance(item, dict) else ""
            if msg.startswith("Habit upstream HTTP ") and msg[len("Habit upstream HTTP "):] in [str(x) for x in range(400,600)]:
                raise McpFailure(msg)
            if msg == "Habit service binding missing.":
                raise McpFailure(msg)
        raise McpFailure("MCP tool failed on server")
    return result

def call(token, name, args):
    r = rpc(token,"tools/call",{"name":name,"arguments":args})
    data = r.get("structuredContent")
    if not isinstance(data,dict):
        raise ValueError("Missing structured MCP response")
    return data

def login():
    m = metadata()
    state = secrets.token_urlsafe(32)
    verifier = secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("=")
    result = {}
    class Callback(BaseHTTPRequestHandler):
        def log_message(self,*args):
            pass
        def do_GET(self):
            url = urllib.parse.urlsplit(self.path)
            q = urllib.parse.parse_qs(url.query)
            if url.path != "/callback" or not secrets.compare_digest(q.get("state",[""])[0],state):
                self.send_error(400)
                return
            result.update({k:v[0] for k,v in q.items()})
            self.send_response(200)
            self.send_header("Content-Type","text/plain; charset=utf-8")
            self.send_header("Cache-Control","no-store")
            self.end_headers()
            self.wfile.write(b"Authorization response received. Return to Nitorel Desktop.")
    with HTTPServer(("127.0.0.1",0),Callback) as server:
        redirect = "http://127.0.0.1:%d/callback"%server.server_port
        registration = http(m["registration_endpoint"],{"client_name":"Nitorel Desktop","redirect_uris":[redirect],"token_endpoint_auth_method":"none","grant_types":["authorization_code","refresh_token"],"response_types":["code"]})
        client = registration["client_id"]
        scope = "openid profile email offline_access"
        q = {"client_id":client,"redirect_uri":redirect,"response_type":"code","scope":scope,"state":state,"code_challenge":challenge,"code_challenge_method":"S256","prompt":"consent"}
        subprocess.Popen(["xdg-open",m["authorization_endpoint"]+"?"+urllib.parse.urlencode(q)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        end = time.monotonic()+180
        server.timeout = 1
        while not result and time.monotonic()<end:
            server.handle_request()
        if "code" not in result or "error" in result:
            raise ValueError("Authorization denied or timed out")
        t = http(m["token_endpoint"],{"grant_type":"authorization_code","client_id":client,"code":result["code"],"redirect_uri":redirect,"code_verifier":verifier},form=True)
    token = t["access_token"]
    account = call(token,"get_account",{})
    save({"client_id":client,"access_token":token,"refresh_token":t.get("refresh_token"),"expires":time.time()+int(t.get("expires_in",3600))})
    return account

def access():
    raw = secret("lookup")
    if not raw:
        raise ValueError("Connect your Nitorel account first")
    s = json.loads(raw)
    if s["expires"] <= time.time()+60:
        if not s.get("refresh_token"):
            raise ValueError("Session expired; reconnect")
        t = http(metadata()["token_endpoint"],{"grant_type":"refresh_token","client_id":s["client_id"],"refresh_token":s["refresh_token"]},form=True)
        s.update(access_token=t["access_token"],refresh_token=t.get("refresh_token",s["refresh_token"]),expires=time.time()+int(t.get("expires_in",3600)))
        save(s)
    return s["access_token"]

def main():
    try:
        op = sys.argv[1]
        if op == "connect":
            data = login()
        elif op == "disconnect":
            if secret("lookup"):
                secret("clear")
            data = {"disconnected":True}
        elif op == "account":
            data = call(access(),"get_account",{})
        elif op == "habits":
            day = date.fromisoformat(sys.argv[2]).isoformat()
            token = access()
            available = rpc(token,"tools/list").get("tools",[])
            if not any(t.get("name") == "list_habits" for t in available):
                print(json.dumps({"ok":False,"error":"Habit MCP tool not deployed"}))
                return 1
            data = call(token,"list_habits",{"date":day})
            if data.get("date") != day or not isinstance(data.get("habits"),list):
                raise ValueError("Invalid Habit response")
        elif op == "planner":
            start,end = map(date.fromisoformat,sys.argv[2:4])
            if not 0 <= (end-start).days <= 61:
                raise ValueError("Invalid date range")
            data = call(access(),"list_planner_entries",{"from":start.isoformat(),"to":end.isoformat()})
        else:
            raise ValueError("Unsupported operation")
        print(json.dumps({"ok":True,"data":data},ensure_ascii=False))
    except urllib.error.HTTPError as e:
        print(json.dumps({"ok":False,"error":"HTTP "+str(e.code),"endpoint":getattr(e,"nitorel_endpoint","unknown"),"method":getattr(e,"nitorel_method","unknown"),"cloudflareChallenge":getattr(e,"nitorel_cf_mitigated",False)}))
        return 1
    except McpFailure as e:
        print(json.dumps({"ok":False,"error":str(e)}))
        return 1
    except Exception:
        print(json.dumps({"ok":False,"error":"MCP operation failed; check Secret Service, network and authorization"}))
        return 1
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
