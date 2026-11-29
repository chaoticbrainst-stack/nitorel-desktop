"""TaskProvider process. Each call operates only on the selected provider."""
import json
import subprocess
import sys
from pathlib import Path
from typing import Protocol

if __package__:
    from .common import ProviderError
else:
    from common import ProviderError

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


def execute(provider, operation, payload):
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
