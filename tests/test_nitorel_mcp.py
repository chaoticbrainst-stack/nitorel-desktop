import unittest
from unittest.mock import patch

from providers import nitorel_mcp


class NitorelContracts(unittest.TestCase):
    @patch.object(nitorel_mcp, "rpc")
    def test_mutations_require_both_scope_and_advertised_tool(self, rpc):
        rpc.return_value = {"tools": [{"name": "list_habits"}, {"name": "check_in_habit"},
                                      {"name": "get_dump_inbox"}, {"name": "capture_dump_note"}]}
        result = nitorel_mcp.account_details({"scope": "habit:write dump:read"}, "fixture", {})["capabilities"]
        self.assertTrue(result["habitRead"])
        self.assertTrue(result["habitWrite"])
        self.assertTrue(result["dumpRead"])
        self.assertFalse(result["dumpWrite"])
        no_read = nitorel_mcp.account_details({"scope": "habit:write dump:write"}, "fixture", {})["capabilities"]
        self.assertFalse(no_read["dumpRead"])
        self.assertTrue(no_read["dumpWrite"])
        no_scope = nitorel_mcp.account_details({"scope": ""}, "fixture", {})["capabilities"]
        self.assertTrue(no_scope["dumpOffered"])
        self.assertFalse(no_scope["dumpRead"] or no_scope["dumpWrite"])
        rpc.return_value = {"tools": []}
        self.assertFalse(nitorel_mcp.account_details({"scope": ""}, "fixture", {})["capabilities"]["dumpOffered"])
        self.assertFalse(nitorel_mcp.account_details({"scope": "dump:read dump:write"}, "fixture", {})["capabilities"]["dumpWrite"])

    @patch.object(nitorel_mcp, "active_session", return_value={"access_token": "fixture", "scope": "habit:write"})
    @patch.object(nitorel_mcp, "call")
    def test_habit_write_rejects_mismatched_receipt(self, call, session):
        call.side_effect = [{"date": "2026-11-29", "habits": [{"id": "h1", "progress": 0, "target": 1, "duration": False}]}, {"operation_id": "op-unrelated"}]
        with self.assertRaises(nitorel_mcp.McpFailure):
            nitorel_mcp.operation("habit-check-in", {"date": "2026-11-29", "habitId": "h1",
                                                    "value": 1, "operationId": "same-retry-operation"})
        self.assertEqual(call.call_args.args[2]["operation_id"], "same-retry-operation")

    @patch.object(nitorel_mcp, "active_session", return_value={"access_token": "fixture", "scope": "habit:write"})
    @patch.object(nitorel_mcp, "call")
    def test_habit_completion_uses_current_progress_and_provider_cas(self, call, session):
        call.side_effect = [{"date": "2026-11-29", "habits": [{"id": "h1", "progress": 1, "target": 3, "duration": False}]},
                            {"operation_id": "same-retry-operation"}]
        nitorel_mcp.operation("habit-check-in", {"date": "2026-11-29", "habitId": "h1", "value": 3,
                                                  "operationId": "same-retry-operation"})
        self.assertEqual(call.call_args.args[1], "check_in_habit")
        self.assertEqual(call.call_args.args[2], {"date": "2026-11-29", "habit_id": "h1", "action": "complete",
                                                  "expected_progress": 1, "operation_id": "same-retry-operation"})

    @patch.object(nitorel_mcp, "active_session", return_value={"access_token": "fixture", "scope": "habit:write"})
    @patch.object(nitorel_mcp, "call")
    def test_habit_undo_is_a_single_idempotent_provider_operation(self, call, session):
        call.side_effect = [{"date": "2026-11-29", "habits": [{"id": "h1", "progress": 2, "target": 3, "duration": False}]},
                            {"operation_id": "same-retry-operation"}]
        nitorel_mcp.operation("habit-check-in", {"date": "2026-11-29", "habitId": "h1", "value": 1,
                                                  "operationId": "same-retry-operation"})
        self.assertEqual(call.call_args.args[2]["action"], "undo")
        self.assertEqual(call.call_args.args[2]["expected_progress"], 2)

    @patch.object(nitorel_mcp, "active_session", return_value={"access_token": "fixture", "scope": ""})
    @patch.object(nitorel_mcp, "call")
    def test_dump_rejects_unauthorized_write_before_transport(self, call, session):
        with self.assertRaises(nitorel_mcp.McpFailure):
            nitorel_mcp.operation("dump-capture", {"text": "fixture"})
        call.assert_not_called()

    @patch.object(nitorel_mcp, "active_session", return_value={"access_token": "fixture", "scope": ""})
    @patch.object(nitorel_mcp, "call")
    def test_dump_read_requires_explicit_scope(self, call, session):
        with self.assertRaises(nitorel_mcp.McpFailure):
            nitorel_mcp.operation("dump-list", {})
        call.assert_not_called()


class DumpLists(unittest.TestCase):
    session = {"access_token": "fixture", "scope": "dump:read dump:write"}

    @patch.object(nitorel_mcp, "call")
    def test_inbox_read_omits_list_and_normalizes_names(self, call):
        call.return_value = {"count": 2, "items": [{"id": "n1", "text": "first", "createdAt": 1, "done": False}, "broken"],
                             "lists": ["Work", " work ", "", 7, "Reading"], "tags": ["idea"]}
        with patch.object(nitorel_mcp, "active_session", return_value=self.session):
            data = nitorel_mcp.operation("dump-list", {})
        self.assertEqual(call.call_args.args[1:], ("get_dump_inbox", {"limit": nitorel_mcp.DUMP_PAGE}))
        self.assertEqual(data, {"list": "", "count": 2, "items": [{"id": "n1", "text": "first", "createdAt": 1}],
                                "lists": ["Work", "Reading"], "tags": ["idea"]})

    @patch.object(nitorel_mcp, "call")
    def test_list_read_forwards_selected_list(self, call):
        call.return_value = {"count": 0, "items": []}
        with patch.object(nitorel_mcp, "active_session", return_value=self.session):
            data = nitorel_mcp.operation("dump-list", {"list": " Work "})
        self.assertEqual(call.call_args.args[2], {"limit": nitorel_mcp.DUMP_PAGE, "list": "Work"})
        self.assertEqual((data["list"], data["lists"], data["tags"]), ("Work", [], []))

    @patch.object(nitorel_mcp, "call")
    def test_list_name_is_bounded_before_transport(self, call):
        with patch.object(nitorel_mcp, "active_session", return_value=self.session):
            with self.assertRaises(nitorel_mcp.McpFailure):
                nitorel_mcp.operation("dump-list", {"list": "x" * 81})
        call.assert_not_called()

    @patch.object(nitorel_mcp, "call")
    def test_capture_sends_list_and_clean_tags_and_echoes_target(self, call):
        call.return_value = {"id": "n1", "operation_id": "operation-0123456789"}
        with patch.object(nitorel_mcp, "active_session", return_value=self.session):
            data = nitorel_mcp.operation("dump-capture", {"text": " idea ", "list": "Work", "tags": ["#a", " a", "", "b"],
                                                          "operationId": "operation-0123456789"})
        self.assertEqual(call.call_args.args[2], {"text": "idea", "list": "Work", "tags": ["a", "b"],
                                                  "operation_id": "operation-0123456789"})
        self.assertEqual(data["list"], "Work")


class MarksDailyPlanner(unittest.TestCase):
    session = {"access_token": "fixture", "scope": "marks:read marks:write"}
    op = "operation-0123456789"

    def run_op(self, call, op, payload, session=None):
        with patch.object(nitorel_mcp, "active_session", return_value=session or self.session):
            return nitorel_mcp.operation(op, payload)

    @patch.object(nitorel_mcp, "rpc")
    def test_capabilities_need_tool_and_scope(self, rpc):
        rpc.return_value = {"tools": [{"name": name} for name in ("list_marks", "save_mark", "update_mark", "get_daily_note",
                                                                   "save_daily_note", "list_planner_entries")]}
        caps = nitorel_mcp.account_details({"scope": "marks:read"}, "fixture", {})["capabilities"]
        self.assertTrue(caps["marksRead"] and caps["dailyRead"] and caps["plannerRead"])
        self.assertFalse(caps["marksWrite"] or caps["dailyWrite"])

    @patch.object(nitorel_mcp, "call")
    def test_marks_list_forwards_view_search_and_filters_fields(self, call):
        call.return_value = {"view": "inbox", "count": 1, "items": [{"id": "m1", "url": "https://a.example", "title": "A",
                                                                       "secret": "x"}, {"id": 3}],
                             "collections": [{"id": "c1", "name": "Okuma"}, {"bad": 1}]}
        data = self.run_op(call, "marks-list", {"view": "inbox", "query": " pdf ", "collection": "c1"})
        self.assertEqual(call.call_args.args[1:], ("list_marks", {"view": "inbox", "limit": nitorel_mcp.MARKS_PAGE,
                                                                  "query": "pdf", "collection_id": "c1"}))
        self.assertEqual([item["id"] for item in data["items"]], ["m1"])
        self.assertNotIn("secret", data["items"][0])
        self.assertEqual(data["collections"], [{"id": "c1", "name": "Okuma", "parentId": None}])

    @patch.object(nitorel_mcp, "rpc")
    def test_library_capabilities_follow_the_advertised_schemas(self, rpc):
        old = [{"name": "list_marks", "inputSchema": {"properties": {"view": {"enum": ["inbox", "all"]}}}},
               {"name": "update_mark", "inputSchema": {"properties": {"id": {}, "read": {}}}}, {"name": "save_mark"}]
        rpc.return_value = {"tools": old}
        caps = nitorel_mcp.account_details({"scope": "marks:read marks:write"}, "fixture", {})["capabilities"]
        self.assertFalse(caps["marksLibrary"] or caps["marksEdit"])
        new = [{"name": "list_marks", "inputSchema": {"properties": {"view": {"enum": ["inbox", "read", "archive", "all"]},
                                                                     "tag": {}, "offset": {}}}},
               {"name": "update_mark", "inputSchema": {"properties": {"title": {}, "note": {}, "tags": {}, "collection_id": {}}}},
               {"name": "save_mark"}]
        rpc.return_value = {"tools": new}
        caps = nitorel_mcp.account_details({"scope": "marks:read marks:write"}, "fixture", {})["capabilities"]
        self.assertTrue(caps["marksLibrary"] and caps["marksEdit"])
        caps = nitorel_mcp.account_details({"scope": "marks:read"}, "fixture", {})["capabilities"]
        self.assertTrue(caps["marksLibrary"])
        self.assertFalse(caps["marksEdit"])

    @patch.object(nitorel_mcp, "call")
    def test_marks_library_list_and_content_edits(self, call):
        call.return_value = {"view": "archive", "count": 0, "items": [], "collections": [{"id": "c2", "name": "Alt", "parentId": "c1"}],
                             "tags": [{"tag": "pkm", "count": 3}, {"tag": 5}]}
        data = self.run_op(call, "marks-list", {"view": "archive", "tag": " pkm ", "offset": 50})
        self.assertEqual(call.call_args.args[2], {"view": "archive", "limit": nitorel_mcp.MARKS_PAGE, "tag": "pkm", "offset": 50})
        self.assertEqual((data["tag"], data["offset"], data["tags"]), ("pkm", 50, [{"tag": "pkm", "count": 3}]))
        self.assertEqual(data["collections"][0]["parentId"], "c1")
        with self.assertRaises(ValueError):
            self.run_op(call, "marks-list", {"offset": -1})
        call.return_value = {"id": "m1", "operation_id": self.op}
        self.run_op(call, "marks-update", {"id": "m1", "title": " T ", "note": "N", "tags": ["#pkm", " pkm", "", "okuma"],
                                           "collection": "", "operationId": self.op})
        self.assertEqual(call.call_args.args[2], {"id": "m1", "title": "T", "note": "N", "tags": ["pkm", "okuma"],
                                                  "collection_id": None, "operation_id": self.op})
        with self.assertRaises(nitorel_mcp.McpFailure):
            self.run_op(call, "marks-update", {"id": "m1", "tags": ["t%d" % i for i in range(31)], "operationId": self.op})
        with self.assertRaises(ValueError):
            self.run_op(call, "marks-update", {"id": "m1", "operationId": self.op})

    @patch.object(nitorel_mcp, "call")
    def test_marks_requires_scope_and_valid_input_before_transport(self, call):
        with self.assertRaises(nitorel_mcp.McpFailure):
            self.run_op(call, "marks-list", {}, {"access_token": "fixture", "scope": ""})
        with self.assertRaises(ValueError):
            self.run_op(call, "marks-list", {"view": "trash"})
        with self.assertRaises(nitorel_mcp.McpFailure):
            self.run_op(call, "marks-save", {"url": "javascript:alert(1)", "operationId": self.op})
        call.assert_not_called()

    @patch.object(nitorel_mcp, "call")
    def test_marks_save_and_update_check_receipts(self, call):
        call.return_value = {"id": "m1", "operation_id": self.op}
        self.run_op(call, "marks-save", {"url": "https://a.example/x", "title": " A ", "operationId": self.op})
        self.assertEqual(call.call_args.args[2], {"url": "https://a.example/x", "title": "A", "operation_id": self.op})
        self.run_op(call, "marks-update", {"id": "m1", "inbox": False, "operationId": self.op})
        self.assertEqual(call.call_args.args[2], {"id": "m1", "inbox": False, "operation_id": self.op})
        call.return_value = {"id": "other", "operation_id": self.op}
        with self.assertRaises(nitorel_mcp.McpFailure):
            self.run_op(call, "marks-update", {"id": "m1", "read": True, "operationId": self.op})
        with self.assertRaises(ValueError):
            self.run_op(call, "marks-update", {"id": "m1", "read": "yes", "operationId": self.op})

    @patch.object(nitorel_mcp, "call")
    def test_daily_note_round_trip_and_conflict_keeps_server_copy(self, call):
        call.return_value = {"date": "2026-11-29", "id": "d1", "body": "dün", "updatedAt": 5}
        self.assertEqual(self.run_op(call, "daily-get", {"date": "2026-11-29"})["updatedAt"], 5)
        call.return_value = {"status": "saved", "id": "d1", "date": "2026-11-29", "updatedAt": 6, "operation_id": self.op}
        saved = self.run_op(call, "daily-put", {"date": "2026-11-29", "body": "bugün", "expectedUpdatedAt": 5, "operationId": self.op})
        self.assertEqual(call.call_args.args[1:], ("save_daily_note", {"date": "2026-11-29", "body": "bugün",
                                                                       "expected_updated_at": 5, "operation_id": self.op}))
        self.assertEqual(saved, {"status": "saved", "date": "2026-11-29", "id": "d1", "updatedAt": 6})
        call.return_value = {"status": "conflict", "date": "2026-11-29", "updatedAt": 7, "body": "web"}
        self.assertEqual(self.run_op(call, "daily-put", {"date": "2026-11-29", "body": "x", "expectedUpdatedAt": 6,
                                                         "operationId": self.op})["status"], "conflict")

    @patch.object(nitorel_mcp, "call")
    def test_planner_range_is_bounded_and_entries_normalized(self, call):
        call.return_value = {"entries": [{"id": "e1", "title": "Ödeme", "date": "2026-11-30", "time": None, "completed": False},
                                         {"id": 2}]}
        data = self.run_op(call, "planner-list", {"from": "2026-11-29", "to": "2026-12-05"}, {"access_token": "f", "scope": ""})
        self.assertEqual(data["entries"], [{"id": "e1", "title": "Ödeme", "date": "2026-11-30", "time": None, "completed": False}])
        with self.assertRaises(nitorel_mcp.McpFailure):
            self.run_op(call, "planner-list", {"from": "2026-01-01", "to": "2026-06-01"})


class MarksErrors(unittest.TestCase):
    @patch.object(nitorel_mcp, "http")
    def test_plan_limit_and_permission_errors_are_explained(self, http):
        for upstream, message in (("Marks upstream HTTP 402", "Your Marks plan is full. Nitorel Pro removes the limit."),
                                  ("Marks upstream HTTP 403", "Authorize Nitorel Marks in Settings")):
            http.return_value = {"id": 1, "result": {"isError": True, "content": [{"type": "text", "text": upstream}]}}
            with self.assertRaises(nitorel_mcp.McpFailure) as raised:
                nitorel_mcp.rpc("fixture", "tools/call", {})
            self.assertEqual(str(raised.exception), message)
