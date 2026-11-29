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
        rpc.return_value = {"tools": []}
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
