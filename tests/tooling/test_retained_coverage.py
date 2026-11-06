"""Tests for fail-closed retained coverage classification."""

import base64
from argparse import Namespace
import contextlib
import io
import os
from pathlib import Path
import struct
import subprocess
import sys
import unittest
from unittest.mock import mock_open, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import retained_coverage
from common import ToolError


class RetainedCoverageTests(unittest.TestCase):
    def test_body_census_accepts_completed_program_without_stops(self):
        args = Namespace(output=retained_coverage.ROOT / "build" / "test-body-census",
                         library_root=Path("root"), body_census=Path("source"),
                         target_os="windows", target_arch="amd64", census_timeout=1, intrinsics_profile="11")
        config = {"source_suffix": ".odin", "environment": {}, "reference": {}}
        fingerprint = {"sha256": "digest", "version": {"stdout_base64": ""}}
        completed = subprocess.CompletedProcess(["probe"], 0, b"", b"")
        output = io.StringIO()
        with patch.object(Path, "mkdir"), patch.object(Path, "unlink"), \
             patch.object(Path, "is_file", return_value=True), patch.object(Path, "read_bytes", return_value=b""), \
             patch.object(retained_coverage, "fingerprint", return_value=fingerprint), \
             patch.object(retained_coverage, "digest", return_value="digest"), \
             patch.object(retained_coverage, "syntax_kinds", return_value=[]), \
             patch.object(retained_coverage, "measured_probe", return_value=completed), \
             patch.object(retained_coverage, "decode_result", return_value={"status": "covered"}), \
             patch.object(retained_coverage, "decode_body_census", return_value=[]), \
             contextlib.redirect_stdout(output):
            status = retained_coverage.body_census(args, config, Path("probe"), Path("reference"))
        self.assertEqual(status, 0)
        self.assertIn("Body stops: 0", output.getvalue())

    def test_body_census_decodes_and_groups_records(self):
        record = struct.Struct("<BBHQQIIBQQIIIBIII")
        data = b"THBC2" + struct.pack("<I", 2)
        data += record.pack(0, 7, 0, 5, 6, 1, 0, 0, 2, 3, 0, 6, 3, 1, 9, 7, 42) + b"a.odinfootest.odincheck_a"
        data += record.pack(1, 7, 0, 9, 10, 1, 0, 0, 4, 5, 1, 6, 3, 1, 0, 0, 0) + b"a.odinbar"
        entries = retained_coverage.decode_body_census(data, ["Identifier_Expression"])
        self.assertEqual(entries[0]["procedure"], "foo")
        self.assertEqual(entries[0]["owner"], "stmt_or_expr")
        self.assertEqual(entries[0]["origin_procedure"], "check_a")
        self.assertEqual(entries[0]["origin_line"], 42)
        self.assertEqual(entries[1]["status"], "diagnostic")
        grouped = retained_coverage.format_body_census(entries)
        self.assertIn("Identifier_Expression: 1", grouped)
        self.assertIn("a.odin:2:3", grouped)
        self.assertIn("check_a:42", grouped)
        for invalid in (data[:-1], data + b"x", b"wrong" + data[5:]):
            with self.assertRaises(ToolError):
                retained_coverage.decode_body_census(invalid, ["Identifier_Expression"])

    def test_body_census_limits_group_examples(self):
        records = [{"status": "uncovered", "construct": "Call_Expression", "owner": "stmt_or_expr",
                    "origin_file": "checker.odin", "origin_procedure": "check_call", "origin_line": 17,
                    "source": "a.odin", "line": index, "column": 1, "procedure": f"p{index}",
                    "diagnostic_count": 0} for index in range(1, 7)]
        grouped = retained_coverage.format_body_census(records)
        self.assertIn("check_call:17 (checker.odin): 6", grouped)
        self.assertIn("Call_Expression: 6", grouped)
        self.assertIn("a.odin:5:1", grouped)
        self.assertNotIn("a.odin:6:1", grouped)

    def test_intrinsics_attestation_is_explicit(self):
        case = {"id": "test-intrinsics-profile", "path": "cases/example", "mode": "check", "flags": []}
        config = {"environment": {}, "source_suffix": ".odin", "timeouts": {"compile_seconds": 1}}
        environments = []

        def timeout(*args, **kwargs):
            environments.append(kwargs["env"])
            raise retained_coverage.subprocess.TimeoutExpired(args[0], 1)

        with patch.dict(os.environ, {"THOR_M3_INTRINSICS_PROFILE": "11", "THOR_M3_BODY_CENSUS": "unexpected"}), \
             patch.object(retained_coverage, "measured_probe", side_effect=timeout):
            for profile in (None, "01"):
                retained_coverage.evaluate(
                    case, probe=Path("probe"), reference=Path("reference"), root=Path("root"),
                    output=retained_coverage.ROOT / "build", config=config, kinds=["File"],
                    target_os="windows", target_arch="amd64", intrinsics_profile=profile)
        self.assertNotIn("THOR_M3_INTRINSICS_PROFILE", environments[0])
        self.assertEqual(environments[1]["THOR_M3_INTRINSICS_PROFILE"], "01")
        self.assertTrue(all("THOR_M3_BODY_CENSUS" not in environment for environment in environments))

    def test_error_position_style_selection_and_fail_closed_options(self):
        select = retained_coverage.selected_error_pos_style
        self.assertEqual(select([], {}), "default")
        for value in ("unix", "gcc", "clang", "llvm", "  unix \t"):
            self.assertEqual(select([], {"ODIN_ERROR_POS_STYLE": value}), "unix")
        for value in ("", "default", "odin"):
            self.assertEqual(select([], {"ODIN_ERROR_POS_STYLE": value}), "default")
        self.assertEqual(select(["-error-pos-style:UnIx"], {}), "unix")
        self.assertEqual(select(["--error-pos-style:ODIN"], {"ODIN_ERROR_POS_STYLE": "unix"}), "default")
        self.assertIsNone(select(["-error-pos-style:unix"], {"ODIN_ERROR_POS_STYLE": "UNIX"}))
        self.assertIsNone(select([], {"ODIN_ERROR_POS_STYLE": "ünix"}))
        _, _, _, unsupported = retained_coverage.checking_options(["-error-pos-style:UnIx"])
        self.assertEqual(unsupported, [])
        _, _, _, unsupported = retained_coverage.checking_options(
            ["-error-pos-style:unix", "-error-pos-style:default", "-error-pos-style:gcc"])
        self.assertEqual(unsupported, ["-error-pos-style:default", "-error-pos-style:gcc"])

    def test_argument_probe_accepts_only_explicit_rejections(self):
        class Completed:
            returncode = 0
            stderr = b""
            stdout = b"1Previous flag set: 'vet'\n"

        with patch.object(retained_coverage, "measured_probe", return_value=Completed()):
            result = retained_coverage.argument_rejection(Path("probe"), ["-vet", "--vet"], {}, 1)
            self.assertEqual(result["stderr"], b"Previous flag set: 'vet'\n")
            Completed.stdout = b"0"
            self.assertIsNone(retained_coverage.argument_rejection(Path("probe"), ["-bedrock"], {}, 1))
            Completed.stdout = b"2thread warning\n"
            self.assertEqual(retained_coverage.argument_rejection(Path("probe"), ["-thread-count:0"], {}, 1),
                             {"status": "warning", "stderr": b"thread warning\n"})
            Completed.stdout = b"2"
            with self.assertRaises(ToolError):
                retained_coverage.argument_rejection(Path("probe"), ["-thread-count:0"], {}, 1)
            Completed.stdout = b"1"
            with self.assertRaises(ToolError):
                retained_coverage.argument_rejection(Path("probe"), ["-vet"], {}, 1)
        self.assertIsNone(retained_coverage.argument_rejection(Path("probe"), ["bad\nflag"], {}, 1))

    def test_probe_memory_includes_completed_and_timed_out_processes(self):
        memory = retained_coverage.new_probe_memory()
        args = [sys.executable, "-c", "a=bytearray(32 * 1024 * 1024); print(len(a))"]
        result = retained_coverage.measured_probe(
            args, cwd=retained_coverage.ROOT, env=os.environ.copy(), timeout=10, memory=memory)
        self.assertEqual((result.returncode, result.stdout.strip()), (0, b"33554432"))
        with self.assertRaises(subprocess.TimeoutExpired):
            retained_coverage.measured_probe(
                [sys.executable, "-c", "a=bytearray(48 * 1024 * 1024); import time; time.sleep(10)"],
                cwd=retained_coverage.ROOT, env=os.environ.copy(), timeout=1, memory=memory)
        self.assertEqual(memory["runs"], 2)
        self.assertGreater(memory["elapsed_seconds"], 0)
        if os.name == "nt":
            self.assertGreater(memory["peak_working_set_bytes"], 48 * 1024 * 1024)
            self.assertGreater(memory["peak_commit_bytes"], 48 * 1024 * 1024)
            self.assertEqual(memory["measurement_errors"], [])
        else:
            self.assertIsNone(memory["peak_working_set_bytes"])
            self.assertIsNone(memory["peak_commit_bytes"])
            self.assertTrue(memory["measurement_errors"])

    def test_timed_out_case_keeps_its_probe_memory(self):
        case = {"id": "test", "path": "cases/review_thread_flags", "mode": "check", "flags": []}

        def timeout(args, *, cwd, env, timeout, memory):
            memory.update(runs=1, peak_working_set_bytes=123, peak_commit_bytes=456)
            raise subprocess.TimeoutExpired(args, timeout)

        with patch.object(retained_coverage, "measured_probe", side_effect=timeout):
            result = retained_coverage.evaluate(
                case, probe=Path("probe"), reference=Path("reference"), root=Path("root"),
                output=retained_coverage.ROOT / "build",
                config={"environment": {}, "source_suffix": ".odin", "timeouts": {"compile_seconds": 1}},
                kinds=["File"], target_os="windows", target_arch="amd64")
        self.assertEqual((result["construct"], result["tool_failure"]), ("Probe_Failure", True))
        self.assertEqual(result["probe_memory"]["graph"]["peak_commit_bytes"], 456)
        self.assertEqual(result["probe_memory"]["arguments"]["runs"], 0)

    def test_partial_memory_query_failure_preserves_probe_result(self):
        memory = retained_coverage.new_probe_memory()
        args = [sys.executable, "-c", "import sys; print('evidence'); sys.exit(7)"]
        with patch.object(retained_coverage, "probe_peak_memory",
                          side_effect=[(123, 456, None), (None, None, "query failed")]):
            first = retained_coverage.measured_probe(
                args, cwd=retained_coverage.ROOT, env=os.environ.copy(), timeout=10, memory=memory)
            second = retained_coverage.measured_probe(
                args, cwd=retained_coverage.ROOT, env=os.environ.copy(), timeout=10, memory=memory)
        self.assertEqual((first.returncode, first.stdout.strip()), (7, b"evidence"))
        self.assertEqual((second.returncode, second.stdout.strip()), (7, b"evidence"))
        self.assertEqual(memory["runs"], 2)
        self.assertEqual(memory["peak_working_set_bytes"], 123)
        self.assertEqual(memory["peak_commit_bytes"], 456)
        self.assertEqual(memory["measurement_errors"], ["query failed"])

    @unittest.skipUnless(os.name == "nt", "Windows process-memory API")
    def test_windows_memory_query_error_is_observational(self):
        memory = retained_coverage.new_probe_memory()
        with patch.object(retained_coverage, "_process_memory_info", side_effect=OSError("test failure")):
            result = retained_coverage.measured_probe(
                [sys.executable, "-c", "print('evidence')"], cwd=retained_coverage.ROOT,
                env=os.environ.copy(), timeout=10, memory=memory)
        self.assertEqual((result.returncode, result.stdout.strip()), (0, b"evidence"))
        self.assertEqual(memory["runs"], 1)
        self.assertIsNone(memory["peak_commit_bytes"])
        self.assertIn("test failure", memory["measurement_errors"][0])

    def test_checking_options_preserve_limits_and_fail_closed(self):
        bits, limit, _, unsupported = retained_coverage.checking_options(
            ["-json-errors", "-no-entry-point", "-vet", "-warnings-as-errors", "-max-error-count:2"])
        self.assertEqual((bits[:4], limit, unsupported), ("1011", "2", []))
        for flag, expected in (("-max-error-count:0x10", "16"), ("-max-error-count:1e1", "10")):
            _, limit, _, unsupported = retained_coverage.checking_options([flag])
            self.assertEqual((limit, unsupported), (expected, []))
        for flag in ("-max-error-count:0x0", "-max-error-count:1e999",
                     "-max-error-count:0x80000000", "-max-error-count:1e",
                     "-max-error-count:" + "1" * 5000):
            _, _, _, unsupported = retained_coverage.checking_options([flag])
            self.assertEqual(unsupported, [flag])
        bits, _, _, unsupported = retained_coverage.checking_options(
            ["--no-entry-point", "-vet-unused", "--vet-style", "-vet-cast"])
        self.assertEqual(unsupported, [])
        self.assertEqual(bits[0], "1")
        for name in ("unused-variables", "unused-imports", "style", "cast"):
            self.assertEqual(bits[4 + retained_coverage.VET_FLAGS.index(name)], "1")
        self.assertEqual(bits[4 + retained_coverage.VET_FLAGS.index("shadowing")], "0")
        _, _, _, unsupported = retained_coverage.checking_options(["-target:linux_amd64"])
        self.assertEqual(unsupported, ["-target:linux_amd64"])
        _, _, _, unsupported = retained_coverage.checking_options(["-target:windows_amd64"], "windows", "amd64")
        self.assertEqual(unsupported, [])
        _, _, _, unsupported = retained_coverage.checking_options(
            ["-target:windows_amd64", "-target:linux_amd64"], "windows", "amd64")
        self.assertEqual(unsupported, ["-target:linux_amd64"])
        _, _, _, unsupported = retained_coverage.checking_options(["-vet-style", "--vet-style"])
        self.assertEqual(unsupported, ["--vet-style"])
        _, _, _, unsupported = retained_coverage.checking_options(["-thread-count:0"])
        self.assertEqual(unsupported, ["-thread-count:0"])
        _, _, _, unsupported = retained_coverage.checking_options(["--internal-ignore-panic"])
        self.assertEqual(unsupported, [])
        _, _, _, unsupported = retained_coverage.checking_options(
            ["-internal-ignore-panic", "--internal-ignore-panic"])
        self.assertEqual(unsupported, ["--internal-ignore-panic"])
        _, _, _, unsupported = retained_coverage.checking_options(["-thread-count:0"], thread_warning_proven=True)
        self.assertEqual(unsupported, [])
        _, _, _, unsupported = retained_coverage.checking_options(
            ["-thread-count:0", "-bedrock"], thread_warning_proven=True)
        self.assertEqual(unsupported, [])
        _, _, _, unsupported = retained_coverage.checking_options(["-vet-unused-procedures"])
        self.assertEqual(unsupported, ["-vet-unused-procedures"])
        bits, _, _, unsupported = retained_coverage.checking_options(["-no-rtti", "-integer-division-by-zero:ZERO"])
        self.assertEqual((bits[17:22], unsupported), ("10100", []))
        bits, _, _, unsupported = retained_coverage.checking_options(["-no-rtti"], "windows", "amd64")
        self.assertEqual((bits[17], unsupported), ("0", ["-no-rtti"]))
        _, _, _, unsupported = retained_coverage.checking_options(
            ["-integer-division-by-zero:trap", "-integer-division-by-zero:zero"])
        self.assertEqual(unsupported, ["-integer-division-by-zero:zero"])
        bits, _, _, unsupported = retained_coverage.checking_options(["-source-code-locations:filename"])
        self.assertEqual((bits[22:25], unsupported), ("010", []))
        _, _, _, unsupported = retained_coverage.checking_options(
            ["-source-code-locations:none", "-source-code-locations:normal"])
        self.assertEqual(unsupported, ["-source-code-locations:normal"])

    def test_explicit_target_and_policy_are_forwarded_without_host_inference(self):
        select = retained_coverage.selected_target
        self.assertEqual(select([], "windows", "amd64"), "windows_amd64")
        for name in retained_coverage.RETAINED_TARGETS:
            flags = [f"-target:{name}"]
            self.assertEqual(select(flags, "windows", "amd64"), name)
            self.assertEqual(retained_coverage.checking_options(flags, "windows", "amd64")[3], [])
        self.assertIsNone(select(["-target:freestanding_amd64"], "windows", "amd64"))
        self.assertIsNone(select(["-target:linux_arm64", "--target:js_wasm32"], "windows", "amd64"))
        self.assertEqual(retained_coverage.checking_options(
            ["-target:linux_arm64", "--target:js_wasm32"], "windows", "amd64")[3],
            ["--target:js_wasm32"])
        bits, _, _, unsupported = retained_coverage.checking_options(
            ["-no-rtti", "-target:freestanding_amd64_win64", "-default-to-nil-allocator"],
            "windows", "amd64")
        self.assertEqual((bits[17], bits[-5:-3], unsupported), ("1", "10", []))
        _, _, _, unsupported = retained_coverage.checking_options(
            ["-target:linux_arm64", "-no-rtti"], "windows", "amd64")
        self.assertEqual(unsupported, ["-no-rtti"])

        case = {"id": "test", "path": "cases/review_thread_flags", "mode": "check",
                "flags": ["-no-rtti", "-target:freestanding_amd64_win64", "-default-to-nil-allocator"]}

        def capture_environment(args, *, cwd, env, timeout, memory):
            self.assertEqual((env["THOR_M3_TARGET"], env["THOR_M3_OS"], env["THOR_M3_ARCH"]),
                             ("freestanding_amd64_win64", "freestanding", "amd64"))
            self.assertEqual((env["THOR_M3_OPTIONS"][17], env["THOR_M3_OPTIONS"][-5:-3]), ("1", "10"))
            raise subprocess.TimeoutExpired(args, timeout)

        with patch.object(retained_coverage, "measured_probe", side_effect=capture_environment):
            result = retained_coverage.evaluate(
                case, probe=Path("probe"), reference=Path("reference"), root=Path("root"),
                output=retained_coverage.ROOT / "build",
                config={"environment": {}, "source_suffix": ".odin", "timeouts": {"compile_seconds": 1}},
                kinds=["File"], target_os="windows", target_arch="amd64")
        self.assertEqual(result["construct"], "Probe_Failure")

    def test_selected_universe_policy_options_are_forwarded(self):
        flags = ["-debug", "--disable-assert", "-no-bounds-check", "-no-type-assert",
                 "-foreign-error-procedures", "-default-to-nil-allocator"]
        bits, _, _, unsupported = retained_coverage.checking_options(flags)
        self.assertEqual((bits[-10:-3], unsupported), ("1111110", []))
        bits, _, _, unsupported = retained_coverage.checking_options(["-default-to-panic-allocator"])
        self.assertEqual((bits[-10:-3], unsupported), ("0000001", []))
        _, _, _, unsupported = retained_coverage.checking_options(
            ["-default-to-nil-allocator", "-default-to-panic-allocator", "--debug", "-debug"])
        self.assertEqual(unsupported, ["-default-to-panic-allocator", "-debug"])

    def test_bedrock_and_independent_check_policies_are_forwarded(self):
        bits, _, _, unsupported = retained_coverage.checking_options(
            ["-bedrock", "-no-rtti", "-disable-init-fini"], "windows", "amd64")
        self.assertEqual(unsupported, [])
        self.assertEqual(bits[4 + len(retained_coverage.VET_FLAGS)], "1")
        self.assertEqual(bits[-3:], "101")
        bits, _, _, unsupported = retained_coverage.checking_options(
            ["-disable-non-constant-globals"], "windows", "amd64")
        self.assertEqual((bits[-3:], unsupported), ("010", []))

    def test_target_features_require_build_mode_and_one_flag(self):
        flags = ["-target-features:-SSE2,+AVX"]
        _, _, _, unsupported = retained_coverage.checking_options(flags, mode="run")
        self.assertEqual(unsupported, [])
        _, _, _, unsupported = retained_coverage.checking_options(flags, mode="check")
        self.assertEqual(unsupported, flags)
        _, _, _, unsupported = retained_coverage.checking_options(
            flags + ["--target-features:sse2"], mode="run")
        self.assertEqual(unsupported, ["--target-features:sse2"])
        _, _, _, unsupported = retained_coverage.checking_options(["-target-features:?"], mode="run")
        self.assertEqual(unsupported, ["-target-features:?"])

    def test_microarchitecture_requires_verified_feature_listing(self):
        flags = ["-microarch:haswell"]
        self.assertEqual(retained_coverage.checking_options(flags, mode="run")[3], [])
        self.assertEqual(retained_coverage.checking_options(flags, mode="check")[3], flags)
        self.assertEqual(retained_coverage.checking_options(["-microarch:native"], mode="run")[3], [])
        listing = ("Possible -target-features for target amd64 are:\n\n"
                   "\tavx2 (implied by current microarch haswell)\n"
                   "\tneon\n\tsse2 (implied by current microarch haswell)\n")
        self.assertEqual(retained_coverage.microarchitecture_defaults(listing, "amd64", "haswell"), "avx2,sse2")
        self.assertIsNone(retained_coverage.microarchitecture_defaults(listing, "amd64", "other"))
        self.assertIsNone(retained_coverage.microarchitecture_defaults("invalid", "amd64", "haswell"))
        native = "[DEBUG] Default microarch features: +sse2,-avx2,+avx,-avx,+avx2\n"
        self.assertEqual(retained_coverage.native_microarchitecture_defaults(native), "avx2,sse2")
        self.assertIsNone(retained_coverage.native_microarchitecture_defaults("[DEBUG] Default microarch features: avx2\n"))

        case = {"id": "test-microarch", "path": "cases/example", "mode": "run", "flags": flags}
        config = {"environment": {}, "source_suffix": ".odin", "timeouts": {"compile_seconds": 1}}
        environments = []

        def timeout(*args, **kwargs):
            environments.append(kwargs["env"])
            raise retained_coverage.subprocess.TimeoutExpired(args[0], 1)

        with patch.dict(os.environ, {"THOR_M3_BASE_FEATURES": "untrusted"}), \
             patch.object(retained_coverage, "reference_microarchitecture_defaults", return_value="avx2,sse2"), \
             patch.object(retained_coverage, "measured_probe", side_effect=timeout):
            retained_coverage.evaluate(
                case, probe=Path("probe"), reference=Path("reference"), root=Path("root"),
                output=retained_coverage.ROOT / "build", config=config, kinds=["File"],
                target_os="windows", target_arch="amd64", reference_sha256="digest")
        self.assertEqual(environments[0]["THOR_M3_BASE_FEATURES"], "1avx2,sse2")
        with patch.object(retained_coverage, "reference_microarchitecture_defaults", side_effect=OSError("cannot write")):
            result = retained_coverage.evaluate(
                case, probe=Path("probe"), reference=Path("reference"), root=Path("root"),
                output=retained_coverage.ROOT / "build", config=config, kinds=["File"],
                target_os="windows", target_arch="amd64", reference_sha256="digest")
        self.assertEqual((result["construct"], result["tool_failure"]), ("Reference_Failure", True))

    def test_string_options_preserve_values_and_reject_unproven_flags(self):
        _, _, data, unsupported = retained_coverage.checking_options(
            ["-define:X=a=b", "-custom-attribute:first,second", "--define:Y=é"])
        self.assertEqual(unsupported, [])
        self.assertEqual(data, b"D\x01\x00\x00\x00X\x03\x00\x00\x00a=b"
                               b"A\x05\x00\x00\x00firstA\x06\x00\x00\x00second"
                               b"D\x01\x00\x00\x00Y\x02\x00\x00\x00\xc3\xa9")
        _, _, _, unsupported = retained_coverage.checking_options(
            ["-define:X=one", "-define:X=two", "-define:1=bad", "-custom-attribute:1bad"])
        self.assertEqual(unsupported, ["-define:X=two", "-define:1=bad", "-custom-attribute:1bad"])

    def test_vet_package_filter_is_transported_and_procedures_require_it(self):
        flags = ["-vet-unused-procedures", '-vet-packages:"p, other"']
        bits, _, data, unsupported = retained_coverage.checking_options(flags)
        self.assertEqual(unsupported, [])
        self.assertEqual(bits[4 + retained_coverage.VET_FLAGS.index("unused-procedures")], "1")
        self.assertEqual(data, b"V\x01\x00\x00\x00pV\x05\x00\x00\x00other")
        _, _, _, unsupported = retained_coverage.checking_options(
            ["-vet-packages:p", "-vet-packages:q"])
        self.assertEqual(unsupported, ["-vet-packages:q"])
        _, _, _, unsupported = retained_coverage.checking_options(
            ["-vet-unused-procedures", "-vet-packages:1bad"])
        self.assertCountEqual(unsupported, ["-vet-unused-procedures", "-vet-packages:1bad"])

    def test_collection_paths_resolve_from_the_case_directory(self):
        source = retained_coverage.ROOT / "tests" / "corpus" / "cases" / "m1_custom_collection"
        flag = "-collection:mine=./local"
        _, _, data, unsupported = retained_coverage.checking_options([flag], source=source)
        expected = f"-collection:mine={(source / 'local').resolve()}".encode("utf-8")
        self.assertEqual((data, unsupported), (b"C" + struct.pack("<I", len(expected)) + expected, []))
        flags = [flag, "-collection:mine=./local", "-collection:_=./local",
                 "-collection:missing=./does-not-exist", "-collection:base=./local",
                 "-collection:bad=\x00"]
        _, _, _, unsupported = retained_coverage.checking_options(flags, source=source)
        self.assertEqual(unsupported, flags[1:])

    def test_collection_rejections_require_proven_paths(self):
        source = retained_coverage.ROOT / "tests" / "corpus" / "cases" / "review_thread_flags"
        result = retained_coverage.collection_rejection(["-collection:foo=.", "-collection:foo=."], source)
        self.assertEqual(result["stderr"], b"Library collection 'foo' already exists with path '.'\n")
        repeated = retained_coverage.collection_rejection(["-collection:foo=."] * 3, source)
        self.assertEqual(repeated["stderr"], result["stderr"] + b"Previous flag set: 'collection'\n")
        result = retained_coverage.collection_rejection(["-collection:foo=does_not_exist"], source)
        expected = f"Library collection 'foo' path must be a directory, got '{(source / 'does_not_exist').as_posix()}'\n"
        self.assertEqual(result["stderr"], expected.encode())
        self.assertIsNone(retained_coverage.collection_rejection(["-collection:base=."], source))
        self.assertIsNone(retained_coverage.collection_rejection(["-collection:system=."], source))
        self.assertIsNone(retained_coverage.collection_rejection([r"-collection:foo=..\..\..\.."], source))
        with patch.object(Path, "stat", side_effect=PermissionError()):
            self.assertIsNone(retained_coverage.collection_rejection(["-collection:foo=."], source))

    def test_windows_no_rtti_rejection_requires_proven_target_and_root(self):
        reject = retained_coverage.windows_no_rtti_rejection
        root = retained_coverage.ROOT
        result = reject(["--no-rtti"], "windows", "amd64", root, {}, b"warning\n")
        self.assertEqual(result["stderr"], b"warning\n-no-rtti is only allowed on freestanding targets or '-bedrock'\n")
        self.assertEqual(result["exit_code"], 1)
        self.assertIsNone(reject(["-no-rtti", "-bedrock"], "windows", "amd64", root, {}, b""))
        self.assertIsNone(reject(["---no-rtti"], "windows", "amd64", root, {}, b""))
        self.assertIsNone(reject(["-no-rtti"], "freestanding", "amd64", root, {}, b""))
        self.assertIsNone(reject(["-no-rtti"], "windows", "amd64", root, {"ODIN_ROOT": "."}, b""))
        self.assertIsNone(reject(["-no-rtti"], "windows", "amd64", root, {"ODIN_ROOT": str(root) + "\\"}, b""))
        self.assertIsNone(reject(["-no-rtti"], "windows", "amd64", root, {"ODIN_ROOT": str(root / "missing")}, b""))

    def test_uncovered_record_preserves_kind_and_location(self):
        invalid_configuration = retained_coverage.HEADER.pack(4, 0, 0, 0, 0, 0, 0, 0)
        result = retained_coverage.decode_result(invalid_configuration, ["File", "Region"])
        self.assertEqual((result["status"], result["construct"], result["tool_failure"]),
                         ("uncovered", "Checking_Options", False))
        with self.assertRaises(ToolError):
            retained_coverage.decode_result(invalid_configuration + b"x", ["File", "Region"])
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
        call = struct.pack("<BBHQQIIB", 0, 5, 1, 4, 9, 2, 0, 0) + b"source.odin"
        result = retained_coverage.decode_result(call, ["File", "Call_Expression"])
        self.assertEqual(result["owner"], "decl_or_expr")
        field = struct.pack("<BBHQQIIB", 0, 5, 1, 4, 9, 2, 0, 0) + b"source.odin"
        result = retained_coverage.decode_result(field, ["File", "Field_Declaration"])
        self.assertEqual(result["owner"], "core_or_decl")
        result = retained_coverage.decode_result(field, ["File", "Foreign_Block_Declaration"])
        self.assertEqual(result["owner"], "decl")
        failure = struct.pack("<BBHQQIIB", 2, 0, 0, 0, 0, 0, 0, 0)
        result = retained_coverage.decode_result(failure, ["File", "Region"])
        self.assertEqual((result["status"], result["construct"], result["tool_failure"]),
                         ("uncovered", "Graph_Failure", True))

    def test_obligation_record_preserves_kind_site_and_origin(self):
        source, kind, file, procedure = b"main.odin", b"Stack_Size", b"checker.odin", b"check_local"
        data = retained_coverage.HEADER.pack(5, 9, 0, 7, 8, 1, 0, 0)
        data += struct.pack("<IIIII", len(source), len(kind), len(file), len(procedure), 42)
        data += source + kind + file + procedure
        result = retained_coverage.decode_result(data, ["Name"])
        self.assertEqual((result["status"], result["construct"], result["source"]),
                         ("uncovered", "Stack_Size", "main.odin"))
        self.assertEqual((result["origin_file"], result["origin_procedure"], result["origin_line"]),
                         ("checker.odin", "check_local", 42))
        with self.assertRaises(ToolError):
            retained_coverage.decode_result(data[:-1], ["Name"])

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

    def test_checked_success_compares_warning_streams_and_status(self):
        payload = retained_coverage.HEADER.pack(3, 0, 0, 0, 0, 0, 0, 0)
        payload += struct.pack("<iI", 0, 3) + b"outwarning"
        candidate = retained_coverage.decode_result(payload, ["File"])
        reference = {"error": None, "exit_code": 0, "stdout_base64": base64.b64encode(b"out").decode("ascii"),
                     "stderr_base64": base64.b64encode(b"warning").decode("ascii")}
        compare = retained_coverage.compare_diagnostics
        self.assertEqual(compare(candidate, reference, Path("source"), Path("output")), [])
        reference["exit_code"] = 1
        reference["stdout_base64"] = base64.b64encode(b"other").decode("ascii")
        reference["stderr_base64"] = ""
        self.assertEqual(compare(candidate, reference, Path("source"), Path("output")),
                         ["exit status differs", "stdout differs", "stderr differs"])

    def test_census_fails_and_lists_mismatches(self):
        config = {"source_suffix": ".odin", "environment": {}, "reference": {}}
        cases = [{"id": "bad"}, {"id": "ok"}]
        records = {"bad": {"id": "bad", "status": "covered_mismatch", "differences": ["stderr differs"]},
                   "ok": {"id": "ok", "status": "covered_match", "differences": []}}
        args = ["retained_coverage.py", "--probe", "probe", "--library-root", "root",
                "--target-os", "windows", "--target-arch", "amd64",
                "--output", str(retained_coverage.ROOT / "build" / "test-census")]
        output = io.StringIO()
        with patch.object(sys, "argv", args), \
             patch.object(retained_coverage, "load_config", return_value=config), \
             patch.object(retained_coverage, "load_cases", return_value=cases), \
             patch.object(retained_coverage, "executable", return_value=Path("probe")), \
             patch.object(retained_coverage, "reference_executable", return_value=Path("reference")), \
             patch.object(retained_coverage, "syntax_kinds", return_value=[]), \
             patch.object(retained_coverage, "digest", return_value="digest"), \
             patch.object(retained_coverage, "fingerprint", return_value={"sha256": "digest"}), \
             patch.object(retained_coverage, "write_json"), \
             patch.object(retained_coverage, "evaluate", side_effect=lambda case, **_: records[case["id"]]), \
             patch.object(Path, "mkdir"), patch.object(Path, "open", mock_open()), \
             contextlib.redirect_stdout(output):
            status = retained_coverage.main()
        self.assertEqual(status, 1)
        summary = output.getvalue().split("\n", 2)[-1]
        self.assertIn('"covered_mismatches"', summary)
        self.assertIn('"bad"', summary)
        self.assertIn('"stderr differs"', summary)

    def test_completed_acceptance_cannot_hide_reference_rejection(self):
        case = {"id": "test", "path": "cases/example", "mode": "check", "flags": [], "compile_exit": 0}
        config = {"environment": {}, "source_suffix": ".odin", "timeouts": {"compile_seconds": 1},
                  "reference": {"check_arguments": ["check", "{source}", "{flags}"]}}
        completed = subprocess.CompletedProcess(["probe"], 0, b"", b"")
        candidate = {"status": "covered", "exit_code": 0, "stdout": b"", "stderr": b""}
        reference = {"error": None, "exit_code": 1, "stdout_base64": "",
                     "stderr_base64": base64.b64encode(b"rejected").decode("ascii")}
        with patch.object(retained_coverage, "measured_probe", return_value=completed), \
             patch.object(retained_coverage, "decode_result", return_value=candidate), \
             patch.object(retained_coverage, "capture", return_value=reference), \
             patch.object(retained_coverage, "write_json"), \
             patch.object(Path, "is_file", return_value=True), \
             patch.object(Path, "read_bytes", return_value=b""):
            for expected_exit in (0, 1):
                with self.subTest(expected_exit=expected_exit):
                    case["compile_exit"] = expected_exit
                    result = retained_coverage.evaluate(
                        case, probe=Path("probe"), reference=Path("reference"), root=Path("root"),
                        output=retained_coverage.ROOT / "build", config=config, kinds=["File"],
                        target_os="windows", target_arch="amd64")
                    self.assertEqual(result["status"], "covered_mismatch")
                    self.assertIn("exit status differs", result["differences"])
                    self.assertEqual(bool(result.get("tool_failure")), expected_exit == 0)
                    if expected_exit == 0:
                        self.assertIn("expected 0", result["detail"])

    def test_warning_mixed_with_argument_error_stays_uncovered(self):
        case = {"id": "test", "path": "cases/review_thread_flags", "mode": "check",
                "flags": ["-thread-count:0", "-vet", "--vet"]}
        results = [{"status": "covered", "exit_code": 1, "stdout": b"", "stderr": b"duplicate"},
                   {"status": "warning", "stderr": b"warning"}]
        with patch.object(retained_coverage, "argument_rejection", side_effect=results):
            result = retained_coverage.evaluate(
                case, probe=Path("probe"), reference=Path("reference"), root=Path("root"),
                output=retained_coverage.ROOT / "build", config={"environment": {}, "timeouts": {"compile_seconds": 1}},
                kinds=["File"], target_os="windows", target_arch="amd64", arguments_probe=Path("arguments"))
        self.assertEqual((result["status"], result["construct"], result["tool_failure"]),
                         ("uncovered", "Checking_Options", False))
