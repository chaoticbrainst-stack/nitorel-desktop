import unittest
from unittest.mock import patch

from providers import nitorel_mcp


class NitorelContracts(unittest.TestCase):
    @patch.object(nitorel_mcp, "rpc")
    def test_mutations_require_both_scope_and_advertised_tool(self, rpc):
        rpc.return_value = {"tools": [{"name": "list_habits"}, {"name": "check_in_habit"},
                                      {"name": "get_dump_inbox"}, {"name": "capture_dump_note"}]}
        result = nitorel_mcp.account_details({"scope": "habit:write"}, "fixture", {})["capabilities"]
        self.assertTrue(result["habitRead"])
        self.assertTrue(result["habitWrite"])
        self.assertTrue(result["dumpRead"])
        self.assertFalse(result["dumpWrite"])
        rpc.return_value = {"tools": []}
        self.assertFalse(nitorel_mcp.account_details({"scope": "dump:write"}, "fixture", {})["capabilities"]["dumpWrite"])

    @patch.object(nitorel_mcp, "active_session", return_value={"access_token": "fixture", "scope": "habit:write"})
    @patch.object(nitorel_mcp, "call")
    def test_habit_write_rejects_mismatched_receipt(self, call, session):
        call.return_value = {"operation_id": "op-unrelated"}
        with self.assertRaises(nitorel_mcp.McpFailure):
            nitorel_mcp.operation("habit-check-in", {"date": "2026-11-29", "habitId": "h1",
                                                    "value": 1, "operationId": "same-retry-operation"})
        self.assertEqual(call.call_args.args[2]["operation_id"], "same-retry-operation")

    @patch.object(nitorel_mcp, "active_session", return_value={"access_token": "fixture", "scope": ""})
    @patch.object(nitorel_mcp, "call")
    def test_dump_rejects_unauthorized_write_before_transport(self, call, session):
        with self.assertRaises(nitorel_mcp.McpFailure):
            nitorel_mcp.operation("dump-capture", {"text": "fixture"})
        call.assert_not_called()
