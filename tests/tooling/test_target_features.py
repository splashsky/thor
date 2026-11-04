"""Tests for parsing reference target-feature discovery output."""

from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import generate_target_features as generator
from common import ToolError


class TargetFeatureDiscoveryTests(unittest.TestCase):
    def test_discovers_architectures_and_selects_windows_amd64(self):
        output = ("All supported targets:\n\tdarwin_amd64\n\tlinux_i386\n"
                  "\tfreestanding_amd64_sysv\n\tfreestanding_wasm64p32\n\twindows_amd64\n")
        self.assertEqual(generator.targets(output), {
            "amd64": "windows_amd64",
            "i386": "linux_i386",
            "wasm64p32": "freestanding_wasm64p32",
        })

    def test_parses_implied_features_and_rejects_malformed_lists(self):
        output = ("Possible -target-features for target amd64 are:\n\n"
                  "\tavx512f\n\tsse2 (implied by current microarch x86-64-v2)\n")
        self.assertEqual(generator.feature_list(output, "amd64"),
                         ({"avx512f", "sse2"}, {"x86-64-v2": {"sse2"}}))
        for bad in (output + "\tsse2\n", output + "\tunexpected description\n",
                    output.replace("amd64 are:", "arm64 are:"), output.split("\n\n")[0]):
            with self.subTest(bad=bad), self.assertRaises(ToolError):
                generator.feature_list(bad, "amd64")

    def test_rejects_incomplete_target_discovery(self):
        for output in ("", "All supported targets:\n\tlinux_amd64\n",
                       "All supported targets:\n\twindows_amd64\ninvalid\n"):
            with self.subTest(output=output), self.assertRaises(ToolError):
                generator.targets(output)

    def test_generation_collects_all_architectures_and_default_only(self):
        def reference(_path, _config, *args, expected):
            if args == ("version",):
                return "reference version sample\n"
            if args[-1] == "-target:?":
                return ("All supported targets:\n\tlinux_arm64\n\tjs_wasm32\n"
                        "\tfreestanding_amd64_win64\n\twindows_amd64\n")
            if args[-1] == "-microarch:?":
                return "Possible -microarch values for target amd64 are:\n\n\tbaseline (default)\n"
            if args[-2] in ("-target:windows_amd64", "-target:freestanding_amd64_win64"):
                return ("Possible -target-features for target amd64 are:\n\n"
                        "\tsse2 (implied by current microarch baseline)\n\tavx\n")
            if args[-2] == "-target:linux_arm64":
                return ("Possible -target-features for target arm64 are:\n\n"
                        "\tneon (implied by current microarch baseline)\n")
            if args[-2] == "-target:js_wasm32":
                return ("Possible -target-features for target wasm32 are:\n\n"
                        "\tbulk-memory (implied by current microarch baseline)\n")
            self.fail(f"Unexpected reference command: {args!r}")

        with patch.object(generator, "run", side_effect=reference), \
             patch.object(generator, "digest", return_value="a" * 64):
            result = generator.generate(Path("reference"), {"reference": {"version_arguments": ["version"]}})
        self.assertIn('GLOBAL_TARGET_FEATURES :: "avx,bulk-memory,neon,sse2"', result)
        self.assertIn('WINDOWS_AMD64_TARGET_FEATURES :: "avx,sse2"', result)
        self.assertIn('WINDOWS_AMD64_DEFAULT_FEATURES :: "sse2"', result)
        self.assertIn('LINUX_ARM64_DEFAULT_FEATURES :: "neon"', result)
        self.assertIn('JS_WASM32_DEFAULT_FEATURES :: "bulk-memory"', result)
        self.assertIn("// Reference version output: <reference> version sample", result)
        self.assertIn("// Reference binary SHA-256: " + "a" * 64, result)
        self.assertIn('TARGET_FEATURE_REFERENCE_SHA256 :: "' + "a" * 64 + '"', result)

    def test_main_uses_configured_source_suffix(self):
        config = {"source_suffix": ".fixture"}
        with patch.object(generator, "load_config", return_value=config), \
             patch.object(generator, "reference_executable", return_value=Path("reference")), \
             patch.object(generator, "real_executable", side_effect=lambda path: path), \
             patch.object(generator, "generate", return_value="generated"), \
             patch.object(Path, "write_bytes", autospec=True) as write, \
             patch.object(sys, "argv", ["generate_target_features.py"]), \
             patch("builtins.print"):
            self.assertEqual(generator.main(), 0)
        expected = generator.ROOT / "src" / "target" / "feature_data.fixture"
        write.assert_called_once_with(expected, b"generated")


if __name__ == "__main__":
    unittest.main()
