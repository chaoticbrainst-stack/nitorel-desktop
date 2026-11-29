"""TaskProvider process. Each call operates only on the selected provider."""
import json
import re
import subprocess
import sys
import uuid
from pathlib import Path
from typing import Protocol
from urllib.parse import quote, urlencode

if __package__:
    from .common import ProviderError, json_request, request, secret
else:
    from common import ProviderError, json_request, request, secret

TODOIST_API = "https://api.todoist.com/api/v1"
PRIORITIES = {1: 0, 2: 1, 3: 3, 4: 5}
BASE_CAPABILITIES = {"create": True, "update": True, "complete": True, "delete": True}


class TaskProvider(Protocol):
    def execute(self, operation: str, payload: dict) -> dict: ...


class TickTick:
    def execute(self, operation, payload):
        process = subprocess.run(
            [sys.executable, str(Path(__file__).with_name("ticktick.py")), operation, "--stdin"],
            input=json.dumps(payload), text=True, capture_output=True, timeout=65,
        )
        data = json.loads(process.stdout)
        if process.returncode or not data.get("ok"):
            raise ProviderError(data.get("error", "TickTick request failed"))
        return {**data, "capabilities": {**BASE_CAPABILITIES, **data.get("capabilities", {})}}


class Todoist:
    def __init__(self, token=None):
        self.token = token or secret("todoist", "lookup")
        if not self.token:
            raise ProviderError("Connect Todoist using your API token")

    def request(self, path, method="GET", payload=None):
        return json_request(TODOIST_API + path, method, payload, {"Authorization": f"Bearer {self.token}"})

    def add(self, data, request_id):
        key = str(uuid.UUID(request_id))
        temp_id = str(uuid.uuid5(uuid.NAMESPACE_URL, "nitorel-desktop/todoist/" + key))
        item = {"type": "item_add", "uuid": key, "temp_id": temp_id, "args": data}
        body, _ = request(TODOIST_API + "/sync", "POST", urlencode({"commands": json.dumps([item])}).encode(),
                          {"Authorization": f"Bearer {self.token}", "Content-Type": "application/x-www-form-urlencoded"})
        result = json.loads(body)
        if result.get("sync_status", {}).get(key) != "ok":
            raise ProviderError("Todoist did not accept the new task")
        task_id = result.get("temp_id_mapping", {}).get(temp_id)
        if not isinstance(task_id, str) or not task_id:
            raise ProviderError("Todoist did not confirm a task ID; refresh before retrying")
        return task_id

    def pages(self, path):
        cursor = None
        seen = set()
        for _ in range(75):
            query = {"limit": 100}
            if cursor:
                query["cursor"] = cursor
            page = self.request(path + "?" + urlencode(query))
            yield from page["results"]
            cursor = page.get("next_cursor")
            if not cursor:
                return
            if cursor in seen:
                break
            seen.add(cursor)
        raise ProviderError("Todoist pagination limit reached")

    @staticmethod
    def normalize(task):
        due = task.get("due") or {}
        value = due.get("datetime") or due.get("date") or ""
        return {
            "id": task["id"], "title": task["content"], "description": task.get("description", ""),
            "projectId": task.get("project_id") or "", "parentId": task.get("parent_id") or "",
            "due": value, "allDay": bool(value and len(value) == 10),
            "recurring": due.get("is_recurring", False), "dueString": due.get("string", ""),
            "priority": PRIORITIES.get(task.get("priority"), 0),
        }

    def execute(self, operation, payload):
        capabilities = {**BASE_CAPABILITIES, "undo": True, "description": True,
                        "subtasks": True, "recurrence": True, "move": True}
        if operation == "list":
            return {
                "items": [self.normalize(item) for item in self.pages("/tasks")],
                "projects": [{"id": item["id"], "name": item["name"]} for item in self.pages("/projects")],
                "capabilities": capabilities,
            }
        if operation not in {*BASE_CAPABILITIES, "reopen", "move"}:
            raise ProviderError("Unsupported task operation")
        path = "/tasks"
        if operation != "create":
            task_id = str(payload.get("id", ""))
            if not re.fullmatch(r"[A-Za-z0-9_-]{1,128}", task_id):
                raise ProviderError("Invalid task identifier")
            path += "/" + quote(task_id, safe="")
        if operation == "move":
            destination = payload["destination"]
            if not isinstance(destination, str) or not destination or destination == payload.get("projectId"):
                raise ProviderError("Choose a different project")
            result = self.request(path + "/move", "POST", {"project_id": destination})
            return {"mutation": operation, "task": self.normalize(result)}
        if operation in {"complete", "reopen", "delete"}:
            method = "DELETE" if operation == "delete" else "POST"
            suffix = {"delete": "", "complete": "/close", "reopen": "/reopen"}[operation]
            self.request(path + suffix, method)
            return {"mutation": operation}
        title = payload.get("title", "").strip()
        if not 1 <= len(title) <= 500:
            raise ProviderError("Task title must contain 1–500 characters")
        data = {"content": title, "description": payload.get("description", ""),
                "priority": {value: key for key, value in PRIORITIES.items()}[payload.get("priority", 0)]}
        if operation == "create":
            for domain, api in (("projectId", "project_id"), ("parentId", "parent_id")):
                if payload.get(domain):
                    data[api] = payload[domain]
            if payload.get("recurrence"):
                data["due"] = {"string": payload["recurrence"]}
            elif payload.get("due"):
                data["due"] = {"date": payload["due"]}
            return {"mutation": operation, "id": self.add(data, payload["requestId"])}
        if payload.get("recurrence"):
            data["due_string"] = payload["recurrence"]
        elif "due" in payload:
            due = payload["due"]
            data["due_date" if not due or len(due) == 10 else "due_datetime"] = due or None
        item = self.request(path, "POST", data)
        return {"mutation": operation, "task": self.normalize(item)}


def execute(provider, operation, payload):
    if provider == "todoist":
        if operation == "connect":
            token = payload["token"].strip()
            if not re.fullmatch(r"[A-Za-z0-9_\-.]{12,512}", token):
                raise ProviderError("Invalid Todoist API token")
            Todoist(token).request("/projects?limit=1")
            secret("todoist", "store", token)
            return {}
        if operation == "disconnect":
            secret("todoist", "clear")
            return {}
        return Todoist().execute(operation, payload)
    if provider == "ticktick":
        return TickTick().execute(operation, payload)
    raise ProviderError("Choose a task provider in Settings")


if __name__ == "__main__":
    try:
        provider, operation = sys.argv[1:3]
        payload = json.loads(sys.stdin.buffer.read(1_100_000) or b"{}")
        print(json.dumps({"ok": True, **execute(provider, operation, payload)}, ensure_ascii=False))
    except ProviderError as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        sys.exit(1)
    except (OSError, ValueError, KeyError, TypeError, subprocess.TimeoutExpired):
        print(json.dumps({"ok": False, "error": "Task provider did not return a usable response"}))
        sys.exit(1)
