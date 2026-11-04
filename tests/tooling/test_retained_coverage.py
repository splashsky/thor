"""Tests for fail-closed retained coverage classification."""

import base64
from pathlib import Path
import struct
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import retained_coverage
from common import ToolError


class RetainedCoverageTests(unittest.TestCase):
    def test_uncovered_record_preserves_kind_and_location(self):
        data = struct.pack("<BBHQQI", 0, 0, 1, 4, 9, 2) + b"source.odin"
        result = retained_coverage.decode_result(data, ["File", "Region"])
        self.assertEqual(result["status"], "uncovered")
        self.assertEqual((result["construct"], result["source"], result["start"], result["end"]),
                         ("Region", "source.odin", 4, 9))
        with self.assertRaises(ToolError):
            retained_coverage.decode_result(data[:10], ["File", "Region"])

    def test_checked_output_requires_exact_diagnostics_and_real_reference_result(self):
        payload = struct.pack("<BBHQQI", 3, 0, 0, 0, 0, 0) + struct.pack("<iI", 1, 0) + b"diagnostic"
        candidate = retained_coverage.decode_result(payload, ["File"])
        reference = {"error": None, "exit_code": 1, "stdout_base64": "",
                     "stderr_base64": base64.b64encode(b"diagnostic").decode("ascii")}
        self.assertEqual(retained_coverage.compare_diagnostics(candidate, reference, Path("source"), Path("output")), [])
        reference["stderr_base64"] = base64.b64encode(b"different").decode("ascii")
        self.assertEqual(retained_coverage.compare_diagnostics(candidate, reference, Path("source"), Path("output")),
                         ["stderr differs"])
        reference["error"] = "timeout"
        with self.assertRaises(ToolError):
            retained_coverage.compare_diagnostics(candidate, reference, Path("source"), Path("output"))
