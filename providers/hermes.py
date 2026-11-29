"""Local Hermes gateway transport. Agent sessions and permissions stay in Hermes."""
import json
import re
import sys
from urllib.error import HTTPError
from urllib.parse import quote
from urllib.request import ProxyHandler, Request, build_opener

if __package__:
    from .common import NoRedirect, ProviderError, secret
else:
    from common import NoRedirect, ProviderError, secret


def emit(data):
    print(json.dumps(data, ensure_ascii=False), flush=True)


def configuration():
    raw = secret("hermes-gateway", "lookup")
    if not raw:
        raise ProviderError("Connect the Hermes gateway in Settings")
    return json.loads(raw)


def response(config, path, method="GET", payload=None):
    port = int(config["port"])
    if not 1 <= port <= 65535:
        raise ProviderError("Invalid Hermes port")
    request = Request(f"http://127.0.0.1:{port}" + path, method=method,
                      data=None if payload is None else json.dumps(payload).encode(),
                      headers={"Authorization": "Bearer " + config["key"], "Content-Type": "application/json",
                               "Accept": "application/json, text/event-stream"})
    try:
        return build_opener(ProxyHandler({}), NoRedirect()).open(request, timeout=60)
    except HTTPError as exc:
        if exc.code in {401, 403}:
            raise ProviderError("Hermes gateway rejected the API key") from None
        raise ProviderError(f"Hermes gateway returned HTTP {exc.code}") from None


def api(config, path, method="GET", payload=None):
    with response(config, path, method, payload) as body:
        raw = body.read(5_000_001)
        if len(raw) > 5_000_000:
            raise ProviderError("Hermes response is too large")
        return json.loads(raw)


def identifier(value):
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,128}", value):
        raise ProviderError("Invalid Hermes identifier")
    return quote(value, safe="")


def stream(config, path, content):
    names = {"assistant.delta": ("delta",), "assistant.completed": ("content",),
             "tool.started": ("tool_name",), "tool.completed": ("tool_name",), "tool.failed": ("tool_name",),
             "run.started": ("run_id",), "run.completed": (), "run.failed": (), "run.cancelled": (),
             "approval.request": ("run_id", "request_id", "description", "command", "choices")}
    final = False
    with response(config, path, "POST", {"input": content}) as body:
        event, parts = "", []
        for row in iter(lambda: body.readline(262_145), b""):
            if len(row) > 262_144:
                raise ProviderError("Hermes stream event exceeds the supported size")
            line = row.decode().rstrip("\r\n")
            if line.startswith("event:"):
                event = line[6:].strip()
            elif line.startswith("data:"):
                parts.append(line[5:].lstrip())
                if len(parts) > 16:
                    raise ProviderError("Hermes event has an unexpected format")
            elif not line:
                if parts:
                    data = json.loads("\n".join(parts))
                    name = event or data.get("type", "")
                    if name in names:
                        emit({"event": name, **{key: data.get(key, "") for key in names[name]}})
                    if name in {"run.completed", "run.failed", "run.cancelled"}:
                        final = True
                event, parts = "", []
    if not final:
        raise ProviderError("Hermes stream ended before the turn was confirmed")


def execute(operation, payload):
    if operation == "disconnect":
        secret("hermes-gateway", "clear")
        return {}
    if operation == "connect":
        key = payload["key"].strip()
        if not key or len(key) > 1024 or any(char.isspace() for char in key):
            raise ProviderError("Enter the local Hermes gateway API key")
        config = {"port": int(payload["port"]), "key": key}
        items = api(config, "/api/sessions?source=api_server&limit=50")["data"]
        secret("hermes-gateway", "store", json.dumps(config))
        return {"sessions": items}
    config = configuration()
    if operation == "list":
        return {"sessions": api(config, "/api/sessions?source=api_server&limit=50")["data"]}
    if operation == "new":
        return {"session": api(config, "/api/sessions", "POST", {"title": "Nitorel Desktop"})["session"]}
    if operation == "approval":
        request_id = payload["requestId"]
        choice = payload["choice"]
        if choice not in {"once", "deny"} or not isinstance(request_id, str) or not 1 <= len(request_id) <= 256:
            raise ProviderError("Invalid Hermes approval selection")
        result = api(config, "/v1/runs/" + identifier(payload["id"]) + "/approval", "POST",
                     {"choice": choice, "request_id": request_id})
        if not result.get("resolved"):
            raise ProviderError("Hermes did not confirm the approval")
        return {}
    if operation == "stop":
        return api(config, "/v1/runs/" + identifier(payload["id"]) + "/stop", "POST", {})
    path = "/api/sessions/" + identifier(payload["session"])
    if operation == "history":
        data = api(config, path + "/messages?inline_images=false")
        return {"messages": [{"role": item["role"], "content": item["content"]}
                             for item in data["data"]
                             if item.get("role") in {"user", "assistant"} and isinstance(item.get("content"), str)]}
    if operation == "send":
        content = payload["text"]
        if not content.strip() or len(content) > 20_000:
            raise ProviderError("Message must contain 1–20,000 characters")
        stream(config, path + "/chat/stream", content)
        return {}
    raise ProviderError("Unsupported Hermes operation")


if __name__ == "__main__":
    try:
        emit({"ok": True, **execute(sys.argv[1], json.loads(sys.stdin.buffer.read(1_000_000) or "{}"))})
    except ProviderError as exc:
        emit({"ok": False, "error": str(exc)})
        sys.exit(1)
    except (OSError, TypeError, KeyError, ValueError):
        emit({"ok": False, "error": "Hermes gateway is unavailable or returned an invalid response"})
        sys.exit(1)
