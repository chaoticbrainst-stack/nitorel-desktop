import io
import json
import os
import tempfile
import unittest
from datetime import timedelta
from pathlib import Path
from unittest.mock import patch
from zoneinfo import ZoneInfo

from providers import calendar_provider as calendar, hermes, tasks, workspace
from providers.common import ProviderError


class TaskProviderTests(unittest.TestCase):
    def test_todoist_passes_cursor_and_normalizes_due(self):
        client = tasks.Todoist("fixture")
        rows = [{"id": "id1", "content": "Note", "priority": 4, "parent_id": "parent",
                 "due": {"date": "2026-11-29", "is_recurring": True}}]
        with patch.object(client, "request", side_effect=[{"results": rows, "next_cursor": "p+2"}, {"results": []}]) as request:
            items = [client.normalize(value) for value in client.pages("/tasks")]
        self.assertEqual(request.call_args.args[0], "/tasks?limit=100&cursor=p%2B2")
        self.assertEqual(items[0]["priority"], 5)
        self.assertEqual(items[0]["parentId"], "parent")
        self.assertTrue(items[0]["allDay"])
        self.assertTrue(items[0]["recurring"])

    def test_todoist_uses_single_selected_provider_and_idempotency(self):
        client = tasks.Todoist("fixture")
        key = "02b195ad-5cf9-4a5b-916c-4e47037e5df0"
        received = []
        def fixture(url, method, data, headers):
            from urllib.parse import parse_qs
            item = json.loads(parse_qs(data.decode())["commands"][0])[0]
            received.append(item)
            return json.dumps({"sync_status": {key: "ok"}, "temp_id_mapping": {item["temp_id"]: "id"}}).encode(), {}
        with patch.object(tasks, "request", side_effect=fixture):
            payload = {"title": "Note", "projectId": "p1", "parentId": "t1", "recurrence": "every Monday", "requestId": key}
            self.assertEqual(client.execute("create", payload)["id"], "id")
            self.assertEqual(client.execute("create", payload)["id"], "id")
        self.assertEqual(received[0], received[1])
        self.assertEqual(received[0]["uuid"], key)
        self.assertEqual(received[0]["args"]["parent_id"], "t1")
        self.assertEqual(received[0]["args"]["due"], {"string": "every Monday"})


class CalendarTests(unittest.TestCase):
    def test_inclusive_visible_range_becomes_exclusive_local_range(self):
        istanbul = ZoneInfo("Europe/Istanbul")
        first, last = calendar.bounds("2026-11-29", "2026-11-30", istanbul)
        self.assertEqual(first.isoformat(), "2026-11-29T00:00:00+03:00")
        self.assertEqual(last.isoformat(), "2026-12-01T00:00:00+03:00")

    def test_daylight_saving_keeps_local_midnight(self):
        berlin = ZoneInfo("Europe/Berlin")
        first, last = calendar.bounds("2026-03-29", "2026-03-29", berlin)
        self.assertEqual(first.utcoffset(), timedelta(hours=1))
        self.assertEqual(last.utcoffset(), timedelta(hours=2))

    def test_icloud_only_sends_credentials_to_known_apple_hosts(self):
        base = "https://caldav.icloud.com/"
        self.assertEqual(calendar.apple_url(base, "https://p123-caldav.icloud.com/cal/item.ics"),
                         "https://p123-caldav.icloud.com/cal/item.ics")
        for url in ["http://caldav.icloud.com/", "https://caldav.icloud.com.evil.test/",
                    "https://user@caldav.icloud.com/", "https://caldav.icloud.com:8843/"]:
            with self.assertRaises(ProviderError):
                calendar.apple_url(base, url)

    def test_google_conditional_update_uses_calendar_scope_and_no_notifications(self):
        api = calendar.GoogleCalendar(json.dumps({"access_token": "fixture", "expires": 99999999999}))
        with patch.object(api, "api", return_value={"id": "event1"}) as request:
            api.mutate("update", {"calendar": "user@example.test", "id": "event1", "etag": '"v2"',
                                  "title": "All day", "start": "2026-11-29", "end": "2026-11-30",
                                  "allDay": True}, ZoneInfo("Europe/Istanbul"))
        path, method, body, etag = request.call_args.args
        self.assertEqual(method, "PATCH")
        self.assertEqual(etag, '"v2"')
        self.assertEqual(body["end"], {"date": "2026-11-30"})
        self.assertIn("sendUpdates=none", path)


class HermesTests(unittest.TestCase):
    def test_stream_forwards_text_and_tool_names_without_raw_tool_arguments(self):
        stream = io.BytesIO(b'event: tool.started\ndata: {"tool_name":"read","args":{"secret":"hidden"}}\n\n'
                            b'event: assistant.delta\ndata: {"delta":"hello"}\n\n'
                            b'event: run.completed\ndata: {}\n\n')
        with patch.object(hermes, "response", return_value=stream), patch.object(hermes, "emit") as emit:
            hermes.stream({}, "/fixture", "input")
        self.assertEqual(emit.call_args_list[0].args[0], {"event": "tool.started", "tool_name": "read"})
        self.assertEqual(emit.call_args_list[1].args[0]["delta"], "hello")

    def test_disconnected_stream_does_not_claim_completion(self):
        with patch.object(hermes, "response", return_value=io.BytesIO(b': keepalive\n\n')):
            with self.assertRaises(ProviderError):
                hermes.stream({}, "/fixture", "input")


class WorkspaceTests(unittest.TestCase):
    def test_workspace_preference_round_trip_and_existing_autostart_preserved(self):
        with tempfile.TemporaryDirectory() as root, patch.dict(os.environ, {"XDG_CONFIG_HOME": root}):
            self.assertEqual(workspace.execute("get", {})["workspace"], 9)
            workspace.execute("set", {"workspace": 11, "autostart": False})
            self.assertEqual(workspace.execute("get", {})["workspace"], 11)
            entry = Path(root) / "autostart/com.nitorel.desktop.desktop"
            entry.parent.mkdir()
            entry.write_text("unmanaged", encoding="utf-8")
            with self.assertRaises(ValueError):
                workspace.execute("set", {"workspace": 9, "autostart": False})
            self.assertEqual(entry.read_text(), "unmanaged")
