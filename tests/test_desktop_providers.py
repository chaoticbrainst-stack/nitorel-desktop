import io
import json
import os
import tempfile
import unittest
from datetime import timedelta
from pathlib import Path
from unittest.mock import patch
from zoneinfo import ZoneInfo

from providers import calendar_provider as calendar, tasks, workspace
from providers.common import ProviderError


class TaskProviderTests(unittest.TestCase):
    def test_only_ticktick_is_a_task_provider(self):
        for provider in ("todoist", "", "other"):
            with self.assertRaises(ProviderError):
                tasks.execute(provider, "list", {})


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
