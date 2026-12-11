#!/usr/bin/env python3
"""Nitorel MCP client. Credentials stored via Secret Service."""
import base64
import hashlib
import json
import re
import secrets
import subprocess
import sys
import time
import urllib.request
import urllib.parse
import urllib.error
from http.server import HTTPServer, BaseHTTPRequestHandler
from datetime import date
if __package__:
    from .common import credential_lock
else:
    from common import credential_lock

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
            if msg == "Marks upstream HTTP 402":
                raise McpFailure("Your Marks plan is full. Nitorel Pro removes the limit.")
            if msg.startswith("Marks upstream HTTP ") and msg[len("Marks upstream HTTP "):] in {"401", "403"}:
                raise McpFailure("Authorize Nitorel Marks in Settings")
        raise McpFailure("MCP tool failed on server")
    return result

def call(token, name, args):
    r = rpc(token,"tools/call",{"name":name,"arguments":args})
    data = r.get("structuredContent")
    if not isinstance(data,dict):
        raise ValueError("Missing structured MCP response")
    return data

SCOPES = {"habit": ("habit:write",), "dump": ("dump:read", "dump:write"), "marks": ("marks:read", "marks:write")}


def tool_properties(tools, name):
    """The input properties a tool advertises; newer servers add fields the desktop can then use."""
    for tool in tools:
        if isinstance(tool, dict) and tool.get("name") == name:
            schema = tool.get("inputSchema")
            properties = schema.get("properties") if isinstance(schema, dict) else None
            return properties if isinstance(properties, dict) else {}
    return {}


def marks_library_offered(tools):
    view = tool_properties(tools, "list_marks").get("view")
    views = view.get("enum") if isinstance(view, dict) else None
    listing = tool_properties(tools, "list_marks")
    return isinstance(views, list) and {"read", "archive"} <= set(views) and {"tag", "offset"} <= set(listing)


def marks_edit_offered(tools):
    return {"title", "note", "tags", "collection_id"} <= set(tool_properties(tools, "update_mark"))


def account_details(session, token, account):
    tools = [tool for tool in rpc(token, "tools/list").get("tools", []) if isinstance(tool, dict)]
    supported = {tool.get("name") for tool in tools}
    granted = set((session.get("scope") or "").split())
    return {**account, "capabilities": {
        "habitRead": "list_habits" in supported,
        "habitWriteOffered": "check_in_habit" in supported,
        "habitWrite": "check_in_habit" in supported and "habit:write" in granted,
        "dumpRead": "get_dump_inbox" in supported and "dump:read" in granted,
        "dumpOffered": bool({"get_dump_inbox", "capture_dump_note"} & supported),
        "dumpWriteOffered": "capture_dump_note" in supported,
        "dumpWrite": "capture_dump_note" in supported and "dump:write" in granted,
        "plannerRead": "list_planner_entries" in supported,
        "marksOffered": "list_marks" in supported,
        "marksRead": "list_marks" in supported and "marks:read" in granted,
        "marksWrite": {"save_mark", "update_mark"} <= supported and "marks:write" in granted,
        # Library views (read, archive, tags, paging) and content edits (title, note, tags, collection).
        "marksLibrary": "marks:read" in granted and marks_library_offered(tools),
        "marksEdit": "marks:write" in granted and marks_edit_offered(tools),
        "dailyRead": "get_daily_note" in supported and "marks:read" in granted,
        "dailyWrite": "save_daily_note" in supported and "marks:write" in granted,
    }}


def login(extra_scopes=()):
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
        requested_scopes = set(extra_scopes)
        scope += " " + " ".join(sorted(requested_scopes)) if requested_scopes else ""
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
    session = {"client_id": client, "access_token": token, "refresh_token": t.get("refresh_token"),
               "expires": time.time() + int(t.get("expires_in", 3600)), "scope": t.get("scope", "")}
    data = account_details(session, token, account)
    if not set(extra_scopes).issubset((session.get("scope") or "").split()):
        raise McpFailure("Nitorel did not grant the requested permission")
    with credential_lock("nitorel-mcp"):
        save(session)
    return data

def _active_session():
    raw = secret("lookup")
    if not raw:
        raise ValueError("Connect your Nitorel account first")
    s = json.loads(raw)
    if s["expires"] <= time.time()+60:
        if not s.get("refresh_token"):
            raise ValueError("Session expired; reconnect")
        t = http(metadata()["token_endpoint"],{"grant_type":"refresh_token","client_id":s["client_id"],"refresh_token":s["refresh_token"]},form=True)
        s.update(access_token=t["access_token"],refresh_token=t.get("refresh_token",s["refresh_token"]),expires=time.time()+int(t.get("expires_in",3600)),scope=t.get("scope",s.get("scope","")))
        save(s)
    return s

def active_session():
    with credential_lock("nitorel-mcp"):
        return _active_session()


def require_scope(session, scope):
    if scope not in (session.get("scope") or "").split():
        raise McpFailure("Authorize this Nitorel write permission in Settings")


def operation_key(payload):
    key = payload["operationId"]
    if not isinstance(key, str) or not re.fullmatch(r"[A-Za-z0-9_.:-]{16,128}", key):
        raise ValueError("Invalid operation ID")
    return key


DUMP_PAGE = 50
MARKS_PAGE = 50
MARK_VIEWS = {"inbox", "read_later", "favorites", "read", "archive", "all"}
MARK_FIELDS = ("id", "url", "title", "description", "note", "domain", "tags", "collectionId",
               "inbox", "readLater", "read", "favorite", "archived", "createdAt", "updatedAt")


def dump_list_name(value):
    """An empty name selects the Inbox: notes without a [[list]] link."""
    if value is None:
        return ""
    if not isinstance(value, str) or len(value.strip()) > 80:
        raise McpFailure("Dump list names are limited to 80 characters")
    return value.strip()


def dump_names(values, size, limit):
    names = []
    for value in values if isinstance(values, list) else []:
        name = value.strip() if isinstance(value, str) else ""
        if name and len(name) <= size and name.casefold() not in {known.casefold() for known in names}:
            names.append(name)
    return names[:limit]


def operation(op, payload):
    if op == "connect":
        return login()
    if op == "authorize":
        if payload["service"] not in SCOPES:
            raise ValueError("Invalid permission")
        old = active_session()
        scopes = {scope for service_scopes in SCOPES.values() for scope in service_scopes}.intersection((old.get("scope") or "").split())
        return login(scopes | set(SCOPES[payload["service"]]))
    if op == "disconnect":
        with credential_lock("nitorel-mcp"):
            if secret("lookup"):
                secret("clear")
        return {"disconnected": True}
    session = active_session()
    token = session["access_token"]
    if op == "account":
        return account_details(session, token, call(token, "get_account", {}))
    if op in {"habits", "habit-check-in"}:
        day = date.fromisoformat(payload["date"]).isoformat()
        if op == "habit-check-in":
            require_scope(session, "habit:write")
            current = call(token, "list_habits", {"date": day})
            if current.get("date") != day or not isinstance(current.get("habits"), list):
                raise ValueError("Invalid Habit response")
            habit = next((item for item in current["habits"] if item.get("id") == payload["habitId"]), None)
            if not isinstance(habit, dict) or type(habit.get("progress")) not in (int, float) or type(habit.get("target")) not in (int, float):
                raise McpFailure("Habit is not available for the selected day")
            requested = payload.get("value")
            if type(requested) not in (int, float) or not 0 <= requested <= habit["target"]:
                raise ValueError("Invalid Habit progress")
            if requested == habit["progress"]:
                raise McpFailure("Habit progress is already at that value")
            action = "undo" if requested < habit["progress"] else "complete"
            arguments = {"date": day, "habit_id": payload["habitId"], "action": action,
                         "expected_progress": habit["progress"], "operation_id": operation_key(payload)}
            if action == "complete" and habit.get("duration"):
                arguments["minutes"] = min(1440, requested - habit["progress"])
            result = call(token, "check_in_habit", {
                **arguments,
            })
            if result.get("operation_id") != payload["operationId"]:
                raise McpFailure("Habit write was not acknowledged")
            return result
        data = call(token, "list_habits", {"date": day})
        if data.get("date") != day or not isinstance(data.get("habits"), list):
            raise ValueError("Invalid Habit response")
        return data
    if op == "dump-list":
        if "dump:read" not in (session.get("scope") or "").split():
            raise McpFailure("Authorize Nitorel Dump read access in Settings")
        name = dump_list_name(payload.get("list"))
        arguments = {"limit": DUMP_PAGE}
        if name:
            arguments["list"] = name
        data = call(token, "get_dump_inbox", arguments)
        if not isinstance(data.get("items"), list) or type(data.get("count")) is not int:
            raise ValueError("Invalid Dump response")
        items = [{"id": item["id"], "text": item["text"], "createdAt": item.get("createdAt")}
                 for item in data["items"]
                 if isinstance(item, dict) and isinstance(item.get("id"), str) and isinstance(item.get("text"), str)]
        return {"list": name, "count": data["count"], "items": items,
                "lists": dump_names(data.get("lists"), 80, 100), "tags": dump_names(data.get("tags"), 60, 100)}
    if op == "dump-capture":
        require_scope(session, "dump:write")
        body = payload["text"].strip()
        if not 1 <= len(body) <= 2000:
            raise ValueError("Capture must contain 1–2,000 characters")
        name = dump_list_name(payload.get("list"))
        tags = payload.get("tags", [])
        if not isinstance(tags, list) or not all(isinstance(tag, str) for tag in tags):
            raise ValueError("Invalid Dump tags")
        tags = list(dict.fromkeys(tag.strip().lstrip("#").strip() for tag in tags if tag.strip().lstrip("#").strip()))
        if len(tags) > 20 or any(len(tag) > 60 for tag in tags):
            raise McpFailure("Use up to 20 tags of at most 60 characters")
        data = call(token, "capture_dump_note", {"text": body, "list": name,
                    "tags": tags, "operation_id": operation_key(payload)})
        if data.get("operation_id") != payload["operationId"] or not data.get("id"):
            raise McpFailure("Dump write was not acknowledged")
        return {**data, "list": name}
    if op == "planner-list":
        first, last = date.fromisoformat(payload["from"]), date.fromisoformat(payload["to"])
        if not 0 <= (last - first).days <= 61:
            raise McpFailure("Choose a planner range of up to 62 days")
        data = call(token, "list_planner_entries", {"from": first.isoformat(), "to": last.isoformat()})
        entries = [{"id": item["id"], "title": item["title"], "date": item["date"],
                    "time": item.get("time") if isinstance(item.get("time"), str) else None,
                    "completed": item.get("completed") is True}
                   for item in data.get("entries", []) if isinstance(item, dict)
                   and isinstance(item.get("id"), str) and isinstance(item.get("title"), str)
                   and isinstance(item.get("date"), str)]
        return {"from": first.isoformat(), "to": last.isoformat(), "entries": entries[:500]}
    if op == "marks-list":
        require_scope(session, "marks:read")
        view = payload.get("view", "inbox")
        if view not in MARK_VIEWS:
            raise ValueError("Invalid Marks view")
        arguments = {"view": view, "limit": MARKS_PAGE}
        query = payload.get("query", "")
        if not isinstance(query, str) or len(query.strip()) > 200:
            raise McpFailure("Search is limited to 200 characters")
        if query.strip():
            arguments["query"] = query.strip()
        collection = payload.get("collection") or ""
        if collection:
            if not isinstance(collection, str) or len(collection) > 128:
                raise ValueError("Invalid Marks collection")
            arguments["collection_id"] = collection
        tag = payload.get("tag") or ""
        if tag:
            if not isinstance(tag, str) or not tag.strip() or len(tag) > 100:
                raise ValueError("Invalid Marks tag")
            arguments["tag"] = tag.strip()
        offset = payload.get("offset", 0)
        if type(offset) is not int or not 0 <= offset <= 99999:
            raise ValueError("Invalid Marks page")
        if offset:
            arguments["offset"] = offset
        data = call(token, "list_marks", arguments)
        if not isinstance(data.get("items"), list) or type(data.get("count")) is not int:
            raise ValueError("Invalid Marks response")
        items = [{key: item.get(key) for key in MARK_FIELDS} for item in data["items"]
                 if isinstance(item, dict) and isinstance(item.get("id"), str) and isinstance(item.get("url"), str)]
        collections = [{"id": item["id"], "name": item["name"],
                        "parentId": item.get("parentId") if isinstance(item.get("parentId"), str) else None}
                       for item in data.get("collections") or []
                       if isinstance(item, dict) and isinstance(item.get("id"), str) and isinstance(item.get("name"), str)][:500]
        tags = [{"tag": item["tag"], "count": item["count"]} for item in data.get("tags") or []
                if isinstance(item, dict) and isinstance(item.get("tag"), str) and type(item.get("count")) is int][:200]
        return {"view": view, "collection": collection, "tag": tag.strip(), "query": query.strip(), "offset": offset,
                "count": data["count"], "items": items, "collections": collections, "tags": tags}
    if op == "marks-save":
        require_scope(session, "marks:write")
        url = payload.get("url", "").strip() if isinstance(payload.get("url"), str) else ""
        parts = urllib.parse.urlsplit(url)
        if parts.scheme not in {"http", "https"} or not parts.netloc or len(url) > 2048:
            raise McpFailure("Enter a web address that starts with http:// or https://")
        arguments = {"url": url, "operation_id": operation_key(payload)}
        title = payload.get("title", "")
        if isinstance(title, str) and title.strip():
            arguments["title"] = title.strip()[:500]
        if payload.get("collection"):
            arguments["collection_id"] = str(payload["collection"])[:128]
        data = call(token, "save_mark", arguments)
        if data.get("operation_id") != payload["operationId"] or not data.get("id"):
            raise McpFailure("Marks did not confirm the bookmark")
        return data
    if op == "marks-update":
        require_scope(session, "marks:write")
        changes = {key: payload[key] for key in ("inbox", "read", "read_later", "favorite", "archived") if key in payload}
        if not all(type(value) is bool for value in changes.values()) or not isinstance(payload.get("id"), str):
            raise ValueError("Invalid Marks update")
        if "title" in payload:
            if not isinstance(payload["title"], str) or len(payload["title"]) > 1000:
                raise McpFailure("Titles are limited to 1,000 characters")
            changes["title"] = payload["title"].strip()
        if "note" in payload:
            if not isinstance(payload["note"], str) or len(payload["note"]) > 100000:
                raise McpFailure("Notes are limited to 100,000 characters")
            changes["note"] = payload["note"]
        if "tags" in payload:
            tags = payload["tags"]
            if not isinstance(tags, list) or not all(isinstance(tag, str) for tag in tags):
                raise ValueError("Invalid Marks tags")
            tags = list(dict.fromkeys(tag.strip().lstrip("#").strip() for tag in tags if tag.strip().lstrip("#").strip()))
            if len(tags) > 30 or any(len(tag) > 100 for tag in tags):
                raise McpFailure("Use up to 30 tags of up to 100 characters")
            changes["tags"] = tags
        if "collection" in payload:
            collection = payload["collection"]
            if collection not in (None, "") and (not isinstance(collection, str) or len(collection) > 128):
                raise ValueError("Invalid Marks collection")
            changes["collection_id"] = collection or None
        if not changes:
            raise ValueError("Invalid Marks update")
        data = call(token, "update_mark", {"id": payload["id"][:128], **changes, "operation_id": operation_key(payload)})
        if data.get("operation_id") != payload["operationId"] or data.get("id") != payload["id"][:128]:
            raise McpFailure("Marks did not confirm the change")
        return data
    if op in {"daily-get", "daily-put"}:
        day = date.fromisoformat(payload["date"]).isoformat()
        if op == "daily-get":
            require_scope(session, "marks:read")
            data = call(token, "get_daily_note", {"date": day})
            if data.get("date") != day or not isinstance(data.get("body"), str):
                raise ValueError("Invalid daily note response")
            return {"date": day, "id": data.get("id"), "body": data["body"], "updatedAt": data.get("updatedAt")}
        require_scope(session, "marks:write")
        body = payload.get("body")
        if not isinstance(body, str) or len(body) > 100000:
            raise McpFailure("Daily note is limited to 100,000 characters")
        expected = payload.get("expectedUpdatedAt")
        if expected is not None and type(expected) not in (int, float, str):
            raise ValueError("Invalid daily note revision")
        data = call(token, "save_daily_note", {"date": day, "body": body, "expected_updated_at": expected,
                                               "operation_id": operation_key(payload)})
        if data.get("status") == "conflict":
            return {"status": "conflict", "date": day, "body": data.get("body") if isinstance(data.get("body"), str) else "",
                    "updatedAt": data.get("updatedAt")}
        if data.get("status") != "saved" or data.get("operation_id") != payload["operationId"]:
            raise McpFailure("Marks did not confirm the daily note")
        return {"status": "saved", "date": day, "id": data.get("id"), "updatedAt": data.get("updatedAt")}
    raise ValueError("Unsupported operation")


def main():
    try:
        data = operation(sys.argv[1], json.loads(sys.stdin.buffer.read(1_000_000) or "{}"))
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
