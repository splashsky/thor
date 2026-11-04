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
    def test_checking_options_preserve_limits_and_fail_closed(self):
        bits, limit, unsupported = retained_coverage.checking_options(
            ["-json-errors", "-no-entry-point", "-vet", "-warnings-as-errors", "-max-error-count:2"])
        self.assertEqual((bits[:4], limit, unsupported), ("1011", "2", []))
        bits, _, unsupported = retained_coverage.checking_options(
            ["--no-entry-point", "-vet-unused", "--vet-style", "-vet-cast"])
        self.assertEqual(unsupported, [])
        self.assertEqual(bits[0], "1")
        for name in ("unused-variables", "unused-imports", "style", "cast"):
            self.assertEqual(bits[4 + retained_coverage.VET_FLAGS.index(name)], "1")
        self.assertEqual(bits[4 + retained_coverage.VET_FLAGS.index("shadowing")], "0")
        _, _, unsupported = retained_coverage.checking_options(["-target:linux_amd64"])
        self.assertEqual(unsupported, ["-target:linux_amd64"])
        _, _, unsupported = retained_coverage.checking_options(["-vet-style", "--vet-style"])
        self.assertEqual(unsupported, ["--vet-style"])
        _, _, unsupported = retained_coverage.checking_options(["-vet-unused-procedures"])
        self.assertEqual(unsupported, ["-vet-unused-procedures"])
        bits, _, unsupported = retained_coverage.checking_options(["-no-rtti", "-integer-division-by-zero:ZERO"])
        self.assertEqual((bits[-5:], unsupported), ("10100", []))
        _, _, unsupported = retained_coverage.checking_options(
            ["-integer-division-by-zero:trap", "-integer-division-by-zero:zero"])
        self.assertEqual(unsupported, ["-integer-division-by-zero:zero"])

    def test_uncovered_record_preserves_kind_and_location(self):
        data = struct.pack("<BBHQQIIB", 0, 0, 1, 4, 9, 2, 0, 0) + b"source.odin"
        result = retained_coverage.decode_result(data, ["File", "Region"])
        self.assertEqual(result["status"], "uncovered")
        self.assertEqual((result["construct"], result["source"], result["start"], result["end"]),
                         ("Region", "source.odin", 4, 9))
        self.assertEqual(result["owner"], "decl")
        with self.assertRaises(ToolError):
            retained_coverage.decode_result(data[:10], ["File", "Region"])
        builtin = struct.pack("<BBHQQIIB", 0, 0, 1, 4, 9, 2, 17, 1) + b"source.odin"
        result = retained_coverage.decode_result(builtin, ["File", "Region"])
        self.assertEqual((result["construct"], result["owner"]), ("Builtin#17", "builtins"))

    def test_checked_output_requires_exact_diagnostics_and_real_reference_result(self):
        payload = struct.pack("<BBHQQIIB", 3, 0, 0, 0, 0, 0, 0, 0) + struct.pack("<iI", 1, 0) + b"diagnostic"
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
