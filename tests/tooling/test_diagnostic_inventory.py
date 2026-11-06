"""Tests for reference checker diagnostic inventory."""

from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import diagnostic_inventory
from common import ToolError


class DiagnosticInventoryTests(unittest.TestCase):
    def test_scans_calls_and_flags_without_comment_or_literal_matches(self):
        source = (
            'error(node, "warning(fake)"); // error(fake)\n'
            'auto s = R"tag(error(fake) /* warning(fake) */)tag";\n'
            "/* error_line(fake) */ warning(node, 'x');\n"
            "if (flags & VetFlag_Cast) check_vet_flags(ctx); vet(); style();\n"
            "error_line(\"context\");\n"
        )
        sites = diagnostic_inventory.scan_text(source, "check.cpp")
        self.assertEqual([(site["line"], site["kind"], site["name"]) for site in sites], [
            (1, "error", "error"),
            (3, "warning", "warning"),
            (4, "vet_flag", "VetFlag_Cast"),
            (4, "vet_style", "check_vet_flags"),
            (4, "vet_style", "vet"),
            (4, "vet_style", "style"),
            (5, "error_line", "error_line"),
        ])
        self.assertEqual(sites[0]["column"], 1)

    def test_rejects_unterminated_comment_and_raw_string(self):
        for source in ("/* error(", 'R"tag(error(x)'):
            with self.subTest(source=source), self.assertRaises(ToolError):
                diagnostic_inventory.scan_text(source, "check.cpp")

    def test_line_comment_continuation_preserves_crlf_locations(self):
        source = "// ignored \\\r\nwarning(fake);\r\nerror(real);\r\n"
        sites = diagnostic_inventory.scan_text(source, "check.cpp")
        self.assertEqual([(site["line"], site["kind"]) for site in sites], [(3, "error")])


if __name__ == "__main__":
    unittest.main()
