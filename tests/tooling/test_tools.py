"""Regressions for trustworthy differential evidence and strict package seams."""

from __future__ import annotations

import base64
import argparse
from contextlib import contextmanager
from copy import deepcopy
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import stat
import sys
import threading
from types import SimpleNamespace
import unittest
from unittest.mock import patch
from uuid import uuid4

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import architecture
import build
import check
import corpus
from common import ROOT, ToolError, capture, command, executable, load_config, real_executable, stream


@contextmanager
def workspace():
    path = ROOT / "build" / "tooling-workspaces" / uuid4().hex
    path.mkdir(parents=True)
    yield str(path)


def process_record(*, code=0, stdout=b"", stderr=b"", error=None):
    return {"exit_code": code, "error": error,
            "stdout_base64": base64.b64encode(stdout).decode("ascii"),
            "stderr_base64": base64.b64encode(stderr).decode("ascii")}


class BoundaryTests(unittest.TestCase):
    def test_nested_comments_and_literals_do_not_hide_real_imports(self):
        text = '/* outer /* import "bad:a" */ end */\nvalue :: "import \\"bad:b\\""\nimport alias "../source"'
        self.assertEqual(architecture.imports(text), ["../source"])

    def test_conditional_imports_are_checked(self):
        self.assertEqual(architecture.imports('when ENABLED { import "../source" }'), ["../source"])

    def test_grouped_imports_fail_closed(self):
        with self.assertRaises(ToolError):
            architecture.imports('import ("../source")')

    def test_escaped_paths_fail_closed(self):
        with self.assertRaises(ToolError):
            architecture.imports('import "..\\source"')

    def test_cycles_and_unknown_components_fail(self):
        for graph in ({"a": ["b"], "b": ["a"]}, {"a": ["missing"]}):
            with self.subTest(graph=graph), self.assertRaises(ToolError):
                architecture.validate_graph(graph)

    def test_undeclared_and_noncanonical_imports_fail(self):
        suffix = load_config()["source_suffix"]
        with workspace() as temp:
            root = Path(temp)
            (root / "config").mkdir()
            (root / "config/architecture.json").write_text(json.dumps({
                "components": {"a": [], "b": []}, "external_imports": {}}), encoding="utf-8")
            for name in ("a", "b"):
                directory = root / "src" / name
                directory.mkdir(parents=True)
                (directory / "CONTRACT.md").write_text("Contract\n", encoding="utf-8")
                (directory / f"file{suffix}").write_text(f"package {name}\n", encoding="utf-8")
            self.assertEqual(architecture.check(root), 2)
            for imported in ("../b", "../b/../b", "core:os", "./../b"):
                (root / "src/a" / f"file{suffix}").write_text(f'package a\nimport "{imported}"', encoding="utf-8")
                with self.subTest(imported=imported), self.assertRaises(ToolError):
                    architecture.check(root)

    def test_test_imports_do_not_apply_to_production_files(self):
        suffix = load_config()["source_suffix"]
        with workspace() as temp:
            root = Path(temp)
            (root / "config").mkdir()
            (root / "config/architecture.json").write_text(json.dumps({
                "components": {"a": []}, "external_imports": {},
                "test_imports": {"a": ["core:testing"]}}), encoding="utf-8")
            directory = root / "src/a"
            directory.mkdir(parents=True)
            (directory / "CONTRACT.md").write_text("Contract\n", encoding="utf-8")
            test_file = directory / f"a_test{suffix}"
            test_file.write_text('package a\nimport "core:testing"', encoding="utf-8")
            self.assertEqual(architecture.check(root), 1)
            test_file.rename(directory / f"a{suffix}")
            with self.assertRaisesRegex(ToolError, "undeclared external"):
                architecture.check(root)


class CorpusLineEndingTests(unittest.TestCase):
    def test_cr_bytes_require_git_binary_attribute(self):
        with workspace() as temp:
            root = Path(temp)
            try:
                cases = root / "tests" / "corpus" / "cases"
                normal, special = cases / "normal" / "main.odin", cases / "special" / "main.odin"
                normal.parent.mkdir(parents=True)
                special.parent.mkdir(parents=True)
                attributes = root / ".gitattributes"
                attributes.write_text("tests/corpus/cases/special/* binary\n", encoding="utf-8", newline="\n")
                normal.write_bytes(b"a\rb")
                special.write_bytes(b"a\r\nb")
                with self.assertRaisesRegex(ToolError, "normal.*contains a CR byte"):
                    check.check_corpus_line_endings(root)
                normal.write_bytes(b"a\nb")
                check.check_corpus_line_endings(root)
                attributes.write_text("", encoding="utf-8", newline="\n")
                with self.assertRaisesRegex(ToolError, "special.*contains a CR byte"):
                    check.check_corpus_line_endings(root)
            finally:
                shutil.rmtree(root)

    def test_git_attribute_failures_do_not_skip_cr_bytes(self):
        with workspace() as temp:
            root = Path(temp)
            try:
                case = root / "tests" / "corpus" / "cases" / "main.odin"
                case.parent.mkdir(parents=True)
                case.write_bytes(b"x\r")
                with patch("check.subprocess.run", side_effect=OSError("missing git")), \
                     self.assertRaisesRegex(ToolError, "Cannot check corpus Git attributes"):
                    check.check_corpus_line_endings(root)
            finally:
                shutil.rmtree(root)


class ProcessTests(unittest.TestCase):
    def test_malformed_toolchain_configuration_is_actionable(self):
        original = load_config()
        for key in ("executable", "root_arguments", "package_check_arguments", "test_arguments", "file_check_arguments"):
            invalid = deepcopy(original)
            del invalid["reference"][key]
            with self.subTest(key=key), patch("common.read_json", return_value=invalid), self.assertRaises(ToolError):
                load_config()
        invalid = deepcopy(original)
        invalid["candidate"]["build_arguments"] = ["build", "{source}", "{flags}"]
        with patch("common.read_json", return_value=invalid), self.assertRaisesRegex(ToolError, "output path"):
            load_config()

        invalid = deepcopy(original)
        invalid["candidate"]["file_check_arguments"] = ["check", "{source}"]
        with patch("common.read_json", return_value=invalid), self.assertRaisesRegex(ToolError, "flags placeholder"):
            load_config()
        invalid = deepcopy(original)
        invalid["candidate_build"]["source_suffix_flag"] = "-define:NAME={other}"
        with patch("common.read_json", return_value=invalid), self.assertRaisesRegex(ToolError, "source_suffix"):
            load_config()
        invalid = deepcopy(original)
        invalid["candidate_build"]["library_root_flag"] = "-define:NAME={other}"
        with patch("common.read_json", return_value=invalid), self.assertRaisesRegex(ToolError, "library_root"):
            load_config()
        invalid = deepcopy(original)
        invalid["candidate_build"]["windows_linker_flags"] = "not-an-array"
        with patch("common.read_json", return_value=invalid), self.assertRaisesRegex(ToolError, "windows_linker_flags"):
            load_config()

    def test_candidate_build_injects_configured_source_suffix(self):
        config = load_config()
        with workspace() as temp:
            output = Path(temp) / "candidate"
            output.write_bytes(b"candidate")
            compiler = Path(temp) / "reference"
            with patch.object(sys, "argv", ["build.py", "--output", str(output)]), \
                 patch("build.load_config", return_value=config), \
                 patch("build.reference_executable", return_value=compiler), \
                 patch("build.capture", side_effect=[process_record(), process_record(stdout=b"library-root"), process_record()]) as run, \
                 patch("build.digest", return_value="measured"), patch("build.write_json") as evidence, \
                 patch("sys.stdout", new_callable=io.StringIO):
                self.assertEqual(build.main(), 0)
            argv = run.call_args_list[2].args[0]
            flag = config["candidate_build"]["source_suffix_flag"].format(source_suffix=config["source_suffix"])
            self.assertIn(flag, argv)
            self.assertIn(config["candidate_build"]["library_root_flag"].format(library_root="library-root"), argv)
            for flag in config["candidate_build"]["windows_linker_flags"] if os.name == "nt" else ():
                self.assertIn(flag, argv)
            self.assertEqual(evidence.call_args.args[1]["compiler_sha256"], "measured")

    def test_built_candidate_reads_configured_single_file_package(self):
        suffix = load_config()["source_suffix"]
        with workspace() as temp:
            directory = Path(temp)
            output = directory / ("candidate.exe" if os.name == "nt" else "candidate")
            package = directory / "package"
            package.mkdir()
            (package / f"main{suffix}").write_text("package main\nmain :: proc() {}\n", encoding="utf-8")
            built = capture([sys.executable, str(ROOT / "tools/build.py"), "--output", str(output)],
                            cwd=ROOT, env=os.environ.copy(), timeout=120)
            self.assertEqual(built["exit_code"], 0, stream(built, "stderr").decode("utf-8", errors="replace"))
            checked = capture([str(output), "check", str(package), "-json-errors"],
                              cwd=ROOT, env=os.environ.copy(), timeout=30)
            self.assertEqual(checked["exit_code"], 0, stream(checked, "stderr").decode("utf-8", errors="replace"))
            self.assertEqual(stream(checked, "stderr"), b"")
            blocks = "package main\nmain :: proc() {\n" + "{\n" * 683 + "}\n" * 683 + "}\n"
            for name, source, expected_exit, expected_message in (
                ("blocks", blocks, 0, b""),
                ("blocks-then-error", blocks + "x :: 0b2\n", 1, b"Syntax Error: Invalid integer literal"),
                ("parentheses", "package main\nmain :: proc() {}\nx :: " + "(" * 100 + "1" + ")" * 100 + "\n", 0, b""),
                ("procedures", "package main\nmain :: proc() {\n" + "f :: proc() {\n" * 100 + "}\n" * 100 + "}\n", 0, b""),
                ("types", "package main\nmain :: proc() {}\nT :: " + "^" * 50 + "int\n", 0, b""),
            ):
                with self.subTest(shape=name):
                    (package / f"main{suffix}").write_text(source, encoding="utf-8", newline="\n")
                    checked = capture([str(output), "check", str(package), "-thread-count:1"],
                                      cwd=ROOT, env=os.environ.copy(), timeout=30)
                    self.assertIsNone(checked["error"])
                    self.assertEqual(checked["exit_code"], expected_exit, stream(checked, "stderr").decode("utf-8", errors="replace"))
                    if expected_exit == 0:
                        self.assertEqual(stream(checked, "stderr"), b"")
                    else:
                        self.assertIn(expected_message, stream(checked, "stderr"))

    def test_candidate_build_refuses_to_overwrite_compiler(self):
        with workspace() as temp:
            compiler = Path(temp) / "compiler"
            compiler.write_bytes(b"original")
            with patch.object(sys, "argv", ["build.py", "--output", str(compiler)]), \
                 patch("build.reference_executable", return_value=compiler), \
                 patch("build.capture") as run, patch("sys.stderr", new_callable=io.StringIO):
                self.assertEqual(build.main(), 1)
            self.assertEqual(compiler.read_bytes(), b"original")
            run.assert_not_called()

    def test_raw_bytes_stdin_and_nonzero_exit_are_preserved(self):
        code = "import sys; data=sys.stdin.buffer.read(); sys.stdout.buffer.write(data); sys.stderr.buffer.write(bytes([255,0])); sys.exit(7)"
        result = capture([sys.executable, "-c", code], cwd=ROOT, env=os.environ.copy(), timeout=5, stdin=b"a\r\nb\x00")
        self.assertIsNone(result["error"])
        self.assertEqual(result["exit_code"], 7)
        self.assertEqual(stream(result, "stdout"), b"a\r\nb\x00")
        self.assertEqual(stream(result, "stderr"), b"\xff\x00")

    def test_timeout_is_a_tool_failure(self):
        result = capture([sys.executable, "-c", "import time; time.sleep(5)"],
                         cwd=ROOT, env=os.environ.copy(), timeout=0.1)
        self.assertIsNotNone(result["error"])
        self.assertNotEqual(result["exit_code"], 0)

    def test_missing_executable_is_actionable(self):
        with self.assertRaises(ToolError):
            executable(str(ROOT / "build/absent-tool"))

    def test_launcher_invocation_and_fingerprint_are_separate(self):
        with workspace() as temp:
            launcher = Path(temp) / "launcher.exe"
            target = Path(temp) / "target.exe"
            launcher.write_bytes(b"launcher")
            target.write_bytes(b"compiler")
            launcher.with_suffix(".shim").write_text(f'path = "{target}"\n', encoding="utf-8")
            with patch("common.shutil.which", return_value=str(launcher)):
                invoked = executable("selected-tool")
            self.assertEqual(invoked, launcher)
            self.assertEqual(real_executable(invoked), target.resolve())
            config = load_config()
            version = process_record(stdout=b"measured version\n")
            with patch("corpus.capture", return_value=version) as run:
                identity = corpus.fingerprint(invoked, config["reference"], config, {})
            self.assertEqual(run.call_args.args[0][0], str(launcher))
            self.assertEqual(identity["path"], str(launcher))
            self.assertEqual(identity["real_path"], str(target.resolve()))
            self.assertEqual(identity["sha256"], hashlib.sha256(b"compiler").hexdigest())
            self.assertEqual(identity["version"], version)

    def test_executable_preserves_unresolved_junction_path(self):
        with workspace() as temp:
            invoked = Path(temp) / "junction" / "compiler.exe"
            target = Path(temp) / "real" / "compiler.exe"
            with patch("common.shutil.which", return_value=str(invoked)), \
                 patch("common.Path.resolve", return_value=target):
                selected = executable(str(invoked))
                self.assertEqual(selected, invoked)
                self.assertEqual(real_executable(selected), target)

    def test_command_expands_arguments_without_a_shell(self):
        args = command(["build", "{source}", "-out:{output}", "{flags}"],
                       source=Path("path with spaces"), output=Path("out"), flags=["-define:VALUE=$(value)"])
        self.assertEqual(args, ["build", "path with spaces", "-out:out", "-define:VALUE=$(value)"])
        with self.assertRaises(ToolError):
            command(["{unknown}"], source=ROOT, output=ROOT, flags=[])


class ArtifactRetentionTests(unittest.TestCase):
    def test_startup_prunes_history_but_keeps_latest_evidence_and_unowned_files(self):
        with workspace() as temp:
            root = Path(temp)
            runs = [root / f"20260101T00000{index}Z-1234abcd" for index in range(3)]
            for index, run in enumerate(runs):
                run.mkdir()
                (run / "raw.json").write_bytes(b"evidence")
                os.utime(run, (index + 1, index + 1))
            archive = root / "manual-archive"
            archive.mkdir()
            (root / "notes.txt").write_text("keep", encoding="utf-8")
            corpus.prune_artifacts(root)
            self.assertEqual(set(root.iterdir()), {runs[-1], archive, root / "notes.txt"})
            self.assertEqual((runs[-1] / "raw.json").read_bytes(), b"evidence")

    def test_finished_run_replaces_previous_evidence_and_cleanup_errors_propagate(self):
        with workspace() as temp:
            root = Path(temp)
            previous = root / "20260101T000000Z-1234abcd"
            current = root / "20260101T000001Z-5678abcd"
            previous.mkdir()
            current.mkdir()
            (current / "result.json").write_bytes(b"raw streams")
            with patch("corpus.shutil.rmtree", side_effect=PermissionError("locked")), \
                 self.assertRaisesRegex(PermissionError, "locked"):
                corpus.prune_artifacts(root, keep=current)
            self.assertTrue(previous.is_dir())
            corpus.prune_artifacts(root, keep=current)
            self.assertEqual(list(root.iterdir()), [current])
            self.assertEqual((current / "result.json").read_bytes(), b"raw streams")

    def test_pruning_refuses_redirected_run_directories(self):
        with workspace() as temp:
            root = Path(temp)
            (root / "20260101T000000Z-1234abcd").mkdir()
            with patch.object(Path, "is_symlink", return_value=True), \
                 self.assertRaisesRegex(ToolError, "redirected corpus"):
                corpus.prune_artifacts(root)

    def test_pruning_refuses_junction_without_path_is_junction(self):
        with workspace() as temp:
            root = Path(temp)
            (root / "20260101T000000Z-1234abcd").mkdir()
            junction = SimpleNamespace(st_mode=stat.S_IFDIR, st_reparse_tag=0xA0000003)
            with patch.object(Path, "lstat", return_value=junction), \
                 patch.object(Path, "is_junction", create=True, return_value=False), \
                 patch.object(stat, "IO_REPARSE_TAG_MOUNT_POINT", 0xA0000003, create=True), \
                 self.assertRaisesRegex(ToolError, "redirected corpus"):
                corpus.prune_artifacts(root)

    def test_empty_lock_file_can_be_locked_by_another_holder(self):
        with workspace() as temp, patch.object(corpus, "ROOT", Path(temp)):
            path = Path(temp) / "artifacts/corpus.lock"
            path.parent.mkdir()
            with path.open("w+b") as lock:
                if os.name == "nt":
                    import msvcrt
                    msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
                else:
                    import fcntl
                    fcntl.flock(lock.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                try:
                    with self.assertRaisesRegex(ToolError, "another corpus run may be active"):
                        with corpus.artifact_lock():
                            self.fail("overlapping lock was acquired")
                finally:
                    if os.name == "nt":
                        msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)
                    else:
                        fcntl.flock(lock.fileno(), fcntl.LOCK_UN)

    def test_lock_excludes_other_processes_and_releases_after_failure(self):
        script = (
            "import sys; from pathlib import Path; "
            f"sys.path.insert(0, {str(ROOT / 'tools')!r}); import corpus; "
            "corpus.ROOT = Path(sys.argv[1]); "
            "exec('with corpus.artifact_lock():\\n print(\"acquired\")')"
        )
        with workspace() as temp, patch.object(corpus, "ROOT", Path(temp)):
            with self.assertRaisesRegex(ToolError, "interrupted"):
                with corpus.artifact_lock():
                    result = capture([sys.executable, "-c", script, temp], cwd=ROOT,
                                     env=os.environ.copy(), timeout=10)
                    self.assertIsNone(result["error"])
                    self.assertNotEqual(result["exit_code"], 0)
                    self.assertIn(b"another corpus run may be active", stream(result, "stderr"))
                    raise ToolError("interrupted")
            result = capture([sys.executable, "-c", script, temp], cwd=ROOT,
                             env=os.environ.copy(), timeout=10)
            self.assertIsNone(result["error"])
            self.assertEqual(result["exit_code"], 0, stream(result, "stderr"))
            self.assertEqual((Path(temp) / "artifacts/corpus.lock").stat().st_size, 0)


class ComparisonTests(unittest.TestCase):
    def setUp(self):
        self.case = {"mode": "run", "compile_exit": 0,
                     "runtime": {"stdout": "answer\n", "stderr": "", "exit": 0}}
        self.result = {"output_dir": str(ROOT / "build/reference"), "compile": process_record(),
                       "run": process_record(stdout=b"answer\n")}

    def test_reference_must_satisfy_independent_expectations(self):
        wrong = deepcopy(self.result)
        wrong["run"] = process_record(stdout=b"wrong\n")
        self.assertTrue(corpus.expectations(self.case, wrong))
        self.assertFalse(corpus.differences(wrong, wrong, ROOT))

    def test_structured_diagnostic_expectations_bind_position_to_message(self):
        case = {"mode": "check", "compile_exit": 1, "diagnostic_contains": "intended",
                "diagnostic_position": {"offset": 12, "line": 2, "column": 3}}
        payload = {"errors": [{"pos": {"offset": 12, "line": 2, "column": 3}, "msgs": ["intended error"]}]}
        result = {"compile": process_record(code=1, stderr=json.dumps(payload).encode())}
        self.assertFalse(corpus.expectations(case, result))
        quoted_case = {**case, "diagnostic_contains": 'intended "λ"'}
        quoted_payload = deepcopy(payload)
        quoted_payload["errors"][0]["msgs"] = ['intended "λ"']
        quoted_result = {"compile": process_record(code=1, stderr=json.dumps(quoted_payload).encode())}
        self.assertFalse(corpus.expectations(quoted_case, quoted_result))
        payload["errors"][0]["pos"]["column"] = 4
        result["compile"] = process_record(code=1, stderr=json.dumps(payload).encode())
        self.assertTrue(corpus.expectations(case, result))
        payload["errors"].append({"pos": case["diagnostic_position"], "msgs": ["unrelated"]})
        result["compile"] = process_record(code=1, stderr=json.dumps(payload).encode())
        self.assertTrue(corpus.expectations(case, result))
        for invalid in (b"intended", b'{"errors": null}', b"[]"):
            result["compile"] = process_record(code=1, stderr=invalid)
            self.assertTrue(corpus.expectations(case, result))

    def test_successful_warning_expectations_bind_severity_position_and_message(self):
        case = {"mode": "check", "compile_exit": 0, "diagnostic_contains": "deprecated tag",
                "diagnostic_position": {"offset": 12, "line": 2, "column": 3}, "diagnostic_severity": "warning"}
        item = {"type": "warning", "pos": case["diagnostic_position"], "msgs": ["deprecated tag"]}
        result = {"compile": process_record(stderr=json.dumps({"errors": [item]}).encode())}
        self.assertFalse(corpus.expectations(case, result))
        for changed in ({**item, "type": "error"}, {**item, "type": "info"},
                        {**item, "pos": {"offset": 13, "line": 2, "column": 4}}, {**item, "msgs": ["unrelated"]}):
            other = {"compile": process_record(stderr=json.dumps({"errors": [changed]}).encode())}
            self.assertTrue(corpus.expectations(case, other))
        promoted = {"compile": process_record(code=1, stderr=json.dumps({"errors": [item]}).encode())}
        self.assertTrue(corpus.expectations(case, promoted))
        split = [{**item, "type": "error"}, {**item, "msgs": ["unrelated"]}]
        self.assertTrue(corpus.expectations(case, {"compile": process_record(stderr=json.dumps({"errors": split}).encode())}))

    def test_manifest_validates_structured_warning_requirements(self):
        with workspace() as temp:
            path = Path(temp) / "manifest.json"
            package = path.parent / "fixture"
            package.mkdir()
            suffix = load_config()["source_suffix"]
            (package / f"main{suffix}").write_text("package main\n", encoding="utf-8")
            valid = {"id": "warning", "category": "diagnostics", "path": "fixture", "mode": "check",
                     "compile_exit": 0, "flags": ["-json-errors"], "diagnostic_contains": "deprecated tag",
                     "diagnostic_position": {"offset": 12, "line": 2, "column": 3}, "diagnostic_severity": "warning"}
            path.write_text(json.dumps({"cases": [valid]}), encoding="utf-8")
            self.assertEqual(corpus.load_cases(path, suffix), [valid])
            eof = {**valid, "diagnostic_position": {"offset": 13, "line": 2, "column": 0}}
            path.write_text(json.dumps({"cases": [eof]}), encoding="utf-8")
            self.assertEqual(corpus.load_cases(path, suffix), [eof])
            for changed in ({"diagnostic_severity": "unexpected"}, {"diagnostic_position": None},
                            {"diagnostic_contains": ""}, {"diagnostic_position": {"offset": 1, "line": 0, "column": 1}},
                            {"diagnostic_position": {"offset": 1, "line": 1, "column": -1}}):
                path.write_text(json.dumps({"cases": [{**valid, **changed}]}), encoding="utf-8")
                with self.subTest(changed=changed), self.assertRaises(ToolError):
                    corpus.load_cases(path, suffix)

    def test_runtime_streams_and_exit_are_exact(self):
        for record in (process_record(stdout=b"answer\r\n"), process_record(stdout=b"answer\n", code=3),
                       process_record(stdout=b"answer\n", stderr=b"extra")):
            other = deepcopy(self.result)
            other["run"] = record
            with self.subTest(record=record):
                self.assertTrue(corpus.expectations(self.case, other))
                self.assertTrue(corpus.differences(self.result, other, ROOT))

    def test_compile_paths_normalize_but_wording_does_not(self):
        other = deepcopy(self.result)
        other["output_dir"] = str(ROOT / "build/candidate")
        self.result["compile"] = process_record(stderr=(self.result["output_dir"] + ": warning\n").encode())
        other["compile"] = process_record(stderr=(other["output_dir"] + ": warning\n").encode())
        self.assertFalse(corpus.differences(self.result, other, ROOT))
        other["compile"] = process_record(stderr=(other["output_dir"] + ": error\n").encode())
        self.assertTrue(corpus.differences(self.result, other, ROOT))

    def test_matching_timeouts_are_still_failures(self):
        other = deepcopy(self.result)
        other["compile"] = process_record(code=1, error="deadline exceeded")
        self.assertTrue(corpus.expectations(self.case, other))

    def test_crash_is_not_a_valid_rejection(self):
        case = {"mode": "check", "compile_exit": 1, "diagnostic_contains": "intended"}
        for code in (-11, 3221225477):
            result = {"compile": process_record(code=code, stderr=b"intended")}
            with self.subTest(code=code):
                self.assertTrue(corpus.expectations(case, result))
        result = {"compile": process_record(code=1, stderr=b"unrelated")}
        self.assertTrue(corpus.expectations(case, result))

    def test_success_without_artifact_fails(self):
        result = {"compile": process_record(), "artifact_error": "missing output"}
        self.assertTrue(corpus.expectations(self.case, result))

    def test_case_validation_rejects_duplicates_and_traversal(self):
        with workspace() as temp:
            path = Path(temp) / "manifest.json"
            package = path.parent / "fixture"
            package.mkdir()
            suffix = load_config()["source_suffix"]
            (package / f"main{suffix}").write_text("package main\n", encoding="utf-8")
            valid = {"id": "fixture", "category": "test", "path": "fixture", "mode": "check",
                     "compile_exit": 0, "flags": []}
            for invalid, message in (([valid, valid], "duplicate"), ([{**valid, "path": "../"}], "within the corpus"),
                                     ([{**valid, "mode": "unexpected"}], "mode check/run"),
                                     ([{**valid, "compile_exit": 999}], "compiler exit"),
                                     *[([{**valid, "source_directory": name}], "safe directory") for name in ("", "..", "a/b", "a\\b", "candidate", "REFERENCE", "CON", "lpt1", "a\x00b")]):
                path.write_text(json.dumps({"cases": invalid}), encoding="utf-8")
                with self.subTest(invalid=invalid), self.assertRaisesRegex(ToolError, message):
                    corpus.load_cases(path, suffix)

    def test_fixture_library_root_is_validated_and_injected(self):
        config = load_config()
        with workspace() as temp:
            root = Path(temp)
            source = root / "fixture"
            source.mkdir()
            (source / f"main{config['source_suffix']}").write_text("package main\n", encoding="utf-8")
            (source / "libs").mkdir()
            case = {"id": "root", "category": "test", "path": "fixture", "mode": "check",
                    "compile_exit": 0, "flags": [], "library_root": "libs"}
            manifest = root / "manifest.json"
            manifest.write_text(json.dumps({"cases": [case]}), encoding="utf-8")
            self.assertEqual(corpus.load_cases(manifest, config["source_suffix"]), [case])
            with patch("corpus.capture", return_value=process_record()) as run:
                corpus.run_case(case, tool=Path("compiler"), protocol=config["reference"], source=source,
                                output_dir=root / "reference", config=config, env={"ODIN_ROOT": "old"})
                self.assertEqual(run.call_args.kwargs["env"]["ODIN_ROOT"], "libs")
            for value in ("../libs", "missing", ""):
                manifest.write_text(json.dumps({"cases": [{**case, "library_root": value}]}), encoding="utf-8")
                with self.subTest(value=value), self.assertRaises(ToolError):
                    corpus.load_cases(manifest, config["source_suffix"])

    def test_unicode_source_directory_is_passed_to_both_compilers(self):
        with workspace() as temp:
            root = Path(temp)
            package = root / "fixture"
            package.mkdir()
            suffix = load_config()["source_suffix"]
            (package / f"main{suffix}").write_text("package main\n", encoding="utf-8")
            case = {"id": "unicode", "category": "test", "path": "fixture", "mode": "check",
                    "compile_exit": 0, "flags": [], "source_directory": "source_\u03bb"}
            manifest = root / "manifest.json"
            manifest.write_text(json.dumps({"cases": [case]}), encoding="utf-8")
            self.assertEqual(corpus.load_cases(manifest, suffix), [case])
            seen = []

            def fake_run(_case, *, source, output_dir, **_kwargs):
                seen.append(source)
                return {"compile": process_record(), "output_dir": str(output_dir)}

            with patch("corpus.run_case", side_effect=fake_run):
                result = corpus.evaluate_case(case, directory=root / "results", manifest_path=manifest,
                                              reference=Path("reference"), candidate=Path("candidate"),
                                              candidate_protocol={}, config=load_config(), env={}, single_file=False)
            self.assertTrue(result["passed"])
            self.assertEqual([path.name for path in seen], ["source_\u03bb", "source_\u03bb"])
            self.assertEqual(seen[0], seen[1])

    def test_compliance_mode_rejects_the_reference_binary(self):
        args = argparse.Namespace(mode="compare", candidate=sys.executable, reference=None, case=None)
        case = {"id": "tag_warning_align", "path": "cases/tag_warning_align", "mode": "check"}
        with patch("corpus.load_cases", return_value=[case]), \
             patch("corpus.reference_executable", return_value=Path(sys.executable)):
            with self.assertRaisesRegex(ToolError, "self-test"):
                corpus.run(args)
            args.case = [case["id"]]
            args.single_file = True
            with self.assertRaisesRegex(ToolError, "self-test"):
                corpus.run(args)

    def test_compliance_rejects_distinct_launchers_for_the_same_binary(self):
        with workspace() as temp:
            root = Path(temp)
            target = root / "compiler.exe"
            target.write_bytes(b"compiler")
            reference = root / "reference.exe"
            candidate = root / "candidate.exe"
            for launcher in (reference, candidate):
                launcher.write_bytes(launcher.name.encode())
                launcher.with_suffix(".shim").write_text(f'path = "{target}"\n', encoding="utf-8")
            args = argparse.Namespace(mode="compare", candidate=str(candidate), reference=None, case=None)
            with patch("corpus.load_cases", return_value=[{"id": "case"}]), \
                 patch("corpus.reference_executable", return_value=reference), \
                 patch("corpus.executable", return_value=candidate), \
                 self.assertRaisesRegex(ToolError, "self-test"):
                corpus.run(args)

    def test_single_file_mode_requires_one_top_level_source_and_check(self):
        suffix = load_config()["source_suffix"]
        with workspace() as temp:
            directory = Path(temp)
            case = {"id": "single", "mode": "check"}
            with self.assertRaisesRegex(ToolError, "exactly one"):
                corpus.single_file_source(case, directory, suffix)
            file = directory / f"main{suffix}"
            file.write_text("package main\n", encoding="utf-8")
            self.assertEqual(corpus.single_file_source(case, directory, suffix), file)
            with self.assertRaisesRegex(ToolError, "check cases"):
                corpus.single_file_source({**case, "mode": "run"}, directory, suffix)
            (directory / f"other{suffix}").write_text("package main\n", encoding="utf-8")
            with self.assertRaisesRegex(ToolError, "exactly one"):
                corpus.single_file_source(case, directory, suffix)

    def test_single_file_mode_uses_configured_protocol_and_package_cwd(self):
        config = load_config()
        suffix = config["source_suffix"]
        with workspace() as temp:
            directory = Path(temp)
            source = directory / "source"
            source.mkdir()
            file = source / f"main{suffix}"
            file.write_text("package main\n", encoding="utf-8")
            case = {"id": "single", "mode": "check", "flags": ["-json-errors"]}
            for name in ("reference", "candidate"):
                with self.subTest(name=name), patch("corpus.capture", return_value=process_record()) as run:
                    corpus.run_case(case, tool=Path("compiler"), protocol=config[name], source=source,
                                    output_dir=directory / name, config=config, env={}, single_file=True)
                    self.assertEqual(run.call_args.args[0], ["compiler"] + command(
                        config[name]["file_check_arguments"], source=file, output=directory / name / "program.exe" if os.name == "nt" else directory / name / "program",
                        flags=case["flags"]))
                    self.assertEqual(run.call_args.kwargs["cwd"], source)

    def test_package_mode_still_uses_directory_protocol(self):
        config = load_config()
        with workspace() as temp:
            directory = Path(temp)
            source = directory / "source"
            source.mkdir()
            case = {"id": "package", "mode": "check", "flags": ["-json-errors"]}
            with patch("corpus.capture", return_value=process_record()) as run:
                corpus.run_case(case, tool=Path("compiler"), protocol=config["reference"], source=source,
                                output_dir=directory / "reference", config=config, env={})
                output = directory / "reference" / ("program.exe" if os.name == "nt" else "program")
                self.assertEqual(run.call_args.args[0], ["compiler"] + command(
                    config["reference"]["check_arguments"], source=source, output=output, flags=case["flags"]))
                self.assertEqual(run.call_args.kwargs["cwd"], source)

    def test_single_file_mode_requires_explicit_case_selection(self):
        args = argparse.Namespace(mode="compare", candidate=None, reference=None, case=None, single_file=True)
        with self.assertRaisesRegex(ToolError, "explicitly selected"):
            corpus.run(args)

    def test_case_list_requires_explicit_valid_utf8_ids(self):
        with workspace() as temp:
            path = Path(temp) / "selection.txt"
            for data in (b"", b"\n", b"first\n\nsecond\n", b"first \n", b"../first\n", b"first\vsecond", b"first\rsecond", b"\xff"):
                path.write_bytes(data)
                with self.subTest(data=data), self.assertRaises(ToolError):
                    corpus.read_case_list(path)
            data = b"second\r\nfirst\r\nsecond\r\n"
            path.write_bytes(data)
            names, raw = corpus.read_case_list(path)
            self.assertEqual(names, ["second", "first", "second"])
            self.assertEqual(raw, data)

    def test_case_list_combines_ids_and_keeps_failures_and_evidence(self):
        config = load_config()
        with workspace() as temp:
            root = Path(temp)
            fixture_root = root / "tests/corpus"
            fixture_root.mkdir(parents=True)
            (root / "config").mkdir()
            (root / "config/toolchain.json").write_text("{}", encoding="utf-8")
            cases = []
            for name in ("first", "second", "third"):
                fixture = fixture_root / name
                fixture.mkdir()
                (fixture / f"main{config['source_suffix']}").write_text("package main\n", encoding="utf-8")
                cases.append({"id": name, "category": "test", "path": name, "mode": "check",
                              "compile_exit": 0, "flags": []})
            (fixture_root / "manifest.json").write_text(json.dumps({"cases": cases}), encoding="utf-8")
            reference = root / "reference"
            candidate = root / "candidate"
            reference.write_bytes(b"reference")
            candidate.write_bytes(b"candidate")
            selection = root / "cases.txt"
            data = b"third\r\nfirst\r\nthird\r\n"
            selection.write_bytes(data)
            previous = root / "artifacts/corpus/20260101T000000Z-1234abcd"
            previous.mkdir(parents=True)
            (previous / "report.json").write_text("{}", encoding="utf-8")
            args = argparse.Namespace(mode="compare", candidate=str(candidate), reference=None,
                                      case=["second"], case_list=selection, single_file=True)
            seen = []

            def evaluate(case, **kwargs):
                seen.append((case["id"], kwargs["single_file"]))
                failed = case["id"] == "second"
                return {"id": case["id"], "passed": not failed, "failures": ["mismatch"] if failed else []}

            with patch.object(corpus, "ROOT", root), patch("corpus.reference_executable", return_value=reference), \
                 patch("corpus.executable", return_value=candidate), patch("corpus.fingerprint", return_value={}), \
                 patch("corpus.evaluate_case", side_effect=evaluate), patch("sys.stdout", new_callable=io.StringIO):
                self.assertEqual(corpus.run(args), 1)
            report_path = next((root / "artifacts/corpus").glob("*/report.json"))
            self.assertFalse(previous.exists())
            report = json.loads(report_path.read_text(encoding="utf-8"))
            self.assertEqual(seen, [("first", True), ("second", True), ("third", True)])
            self.assertEqual(report["selected_cases"], ["first", "second", "third"])
            self.assertEqual(report["case_list_sha256"], hashlib.sha256(data).hexdigest())
            self.assertEqual(base64.b64decode(report["case_list_base64"]), data)
            self.assertFalse(report["passed"])
            self.assertEqual(report["cases"][1]["failures"], ["mismatch"])

    def test_case_list_rejects_unknown_ids_before_compiler_launch(self):
        with workspace() as temp:
            path = Path(temp) / "cases.txt"
            path.write_text("unknown\n", encoding="utf-8")
            args = argparse.Namespace(mode="reference", candidate=None, reference=None,
                                      case=None, case_list=path, single_file=True)
            with patch("corpus.load_cases", return_value=[{"id": "known"}]), \
                 patch("corpus.reference_executable") as reference, \
                 self.assertRaisesRegex(ToolError, "Unknown corpus cases: unknown"):
                corpus.run(args)
            reference.assert_not_called()

    def test_case_list_does_not_skip_ineligible_single_file_cases(self):
        with workspace() as temp:
            path = Path(temp) / "cases.txt"
            path.write_text("runtime\n", encoding="utf-8")
            args = argparse.Namespace(mode="reference", candidate=None, reference=None,
                                      case=None, case_list=path, single_file=True)
            with patch("corpus.load_cases", return_value=[{"id": "runtime", "mode": "run", "path": "unused"}]), \
                 patch("corpus.reference_executable") as reference, \
                 self.assertRaisesRegex(ToolError, "only check cases"):
                corpus.run(args)
            reference.assert_not_called()

    def test_case_list_evidence_survives_interrupted_run(self):
        with workspace() as temp:
            root = Path(temp)
            manifest = root / "tests/corpus/manifest.json"
            manifest.parent.mkdir(parents=True)
            manifest.write_text("{}", encoding="utf-8")
            (root / "config").mkdir()
            (root / "config/toolchain.json").write_text("{}", encoding="utf-8")
            selection = root / "cases.txt"
            data = b"second\nfirst\n"
            selection.write_bytes(data)
            cases = [{"id": "first"}, {"id": "second"}]
            completed = {"id": "first", "passed": True, "failures": []}
            args = argparse.Namespace(mode="reference", candidate=None, reference=None,
                                      case=None, case_list=selection)
            with patch.object(corpus, "ROOT", root), patch("corpus.load_cases", return_value=cases), \
                 patch("corpus.reference_executable", return_value=root / "reference"), \
                 patch("corpus.fingerprint", return_value={}), \
                 patch("corpus.evaluate_case", side_effect=[completed, ToolError("case failed")]), \
                 patch("sys.stdout", new_callable=io.StringIO), self.assertRaisesRegex(ToolError, "case failed"):
                corpus.run(args)
            report_path = next((root / "artifacts/corpus").glob("*/report.json"))
            report = json.loads(report_path.read_text(encoding="utf-8"))
            self.assertEqual(report["selected_cases"], ["first", "second"])
            self.assertEqual(report["case_list_sha256"], hashlib.sha256(data).hexdigest())
            self.assertEqual(base64.b64decode(report["case_list_base64"]), data)
            self.assertEqual(report["cases"], [completed])
            self.assertEqual(report["error"], "case failed")
            self.assertFalse(report["passed"])

    def test_source_digest_covers_names_and_contents(self):
        with workspace() as temp:
            directory = Path(temp)
            first = directory / "first"
            first.write_bytes(b"one")
            before = corpus.tree_digest(directory)
            first.rename(directory / "second")
            self.assertNotEqual(before, corpus.tree_digest(directory))
            renamed = corpus.tree_digest(directory)
            (directory / "second").write_bytes(b"two")
            self.assertNotEqual(renamed, corpus.tree_digest(directory))

    def test_parallel_cases_keep_order_isolation_and_failures(self):
        config = load_config()
        with workspace() as temp:
            root = Path(temp)
            fixture_root = root / "tests/corpus"
            fixture_root.mkdir(parents=True)
            (root / "config").mkdir()
            (root / "config/toolchain.json").write_text("{}", encoding="utf-8")
            cases = []
            for name in ("first", "second"):
                fixture = fixture_root / name
                fixture.mkdir()
                (fixture / f"main{config['source_suffix']}").write_text(name, encoding="utf-8")
                cases.append({"id": name, "category": "test", "path": name, "mode": "check",
                              "compile_exit": 0, "flags": []})
            (fixture_root / "manifest.json").write_text(json.dumps({"cases": cases}), encoding="utf-8")
            reference = root / "reference"
            candidate = root / "candidate"
            reference.write_bytes(b"reference")
            candidate.write_bytes(b"candidate")
            overlap = threading.Event()
            calls = []

            def fake_run(case, *, tool, protocol, source, output_dir, config, env, single_file):
                self.assertEqual((source / f"main{config['source_suffix']}").read_text(), case["id"])
                calls.append((case["id"], tool, source))
                if tool == reference:
                    if case["id"] == "first":
                        if not overlap.wait(5):
                            raise ToolError("Cases did not overlap.")
                    else:
                        overlap.set()
                failed = tool == candidate and case["id"] == "second"
                return {"output_dir": str(output_dir), "compile": process_record(code=1 if failed else 0,
                        stderr=b"candidate failure" if failed else b"")}

            args = argparse.Namespace(mode="compare", candidate=str(candidate), reference=None, case=None, jobs=2)
            with patch.object(corpus, "ROOT", root), patch("corpus.reference_executable", return_value=reference), \
                 patch("corpus.executable", return_value=candidate), \
                 patch("corpus.fingerprint", return_value={}), patch("corpus.run_case", side_effect=fake_run), \
                 patch("corpus.write_json", wraps=corpus.write_json) as write, \
                 patch("sys.stdout", new_callable=io.StringIO):
                self.assertEqual(corpus.run(args), 1)
            report_path = next((root / "artifacts/corpus").glob("*/report.json"))
            self.assertEqual(sum(call.args[0] == report_path for call in write.call_args_list), 2)
            report = json.loads(report_path.read_text())
            self.assertEqual(report["jobs"], 2)
            self.assertEqual([case["id"] for case in report["cases"]], ["first", "second"])
            self.assertEqual([case["passed"] for case in report["cases"]], [True, False])
            self.assertIn("Compile stderr differs. Inspect raw process records.", report["cases"][1]["failures"])
            for name in ("first", "second"):
                record = json.loads((report_path.parent / name / "result.json").read_text())
                self.assertEqual(record["id"], name)
                self.assertIn("reference", record)
                self.assertIn("candidate", record)
                self.assertEqual([tool for case_id, tool, _ in calls if case_id == name], [reference, candidate])
            self.assertNotEqual(next(source for name, _, source in calls if name == "first"),
                                next(source for name, _, source in calls if name == "second"))

    def test_failed_run_saves_completed_cases_in_summary(self):
        with workspace() as temp:
            root = Path(temp)
            manifest = root / "tests/corpus/manifest.json"
            manifest.parent.mkdir(parents=True)
            manifest.write_text("{}", encoding="utf-8")
            (root / "config").mkdir()
            (root / "config/toolchain.json").write_text("{}", encoding="utf-8")
            previous = root / "artifacts/corpus/20260101T000000Z-1234abcd"
            previous.mkdir(parents=True)
            (previous / "report.json").write_text("{}", encoding="utf-8")
            cases = [{"id": "first"}, {"id": "second"}]
            completed = {"id": "first", "passed": True, "failures": []}
            args = argparse.Namespace(mode="reference", candidate=None, reference=None, case=None)
            with patch.object(corpus, "ROOT", root), patch("corpus.load_cases", return_value=cases), \
                 patch("corpus.reference_executable", return_value=root / "reference"), \
                 patch("corpus.fingerprint", return_value={}), \
                 patch("corpus.evaluate_case", side_effect=[completed, ToolError("case failed")]), \
                 patch("sys.stdout", new_callable=io.StringIO), self.assertRaisesRegex(ToolError, "case failed"):
                corpus.run(args)
            report_path = next((root / "artifacts/corpus").glob("*/report.json"))
            self.assertFalse(previous.exists())
            report = json.loads(report_path.read_text())
            self.assertEqual(report["cases"], [completed])
            self.assertEqual(report["error"], "case failed")
            self.assertFalse(report["passed"])

    def test_saved_report_prunes_previous_run_even_if_print_fails(self):
        with workspace() as temp:
            root = Path(temp)
            manifest = root / "tests/corpus/manifest.json"
            manifest.parent.mkdir(parents=True)
            manifest.write_text("{}", encoding="utf-8")
            (root / "config").mkdir()
            (root / "config/toolchain.json").write_text("{}", encoding="utf-8")
            previous = root / "artifacts/corpus/20260101T000000Z-1234abcd"
            previous.mkdir(parents=True)
            (previous / "report.json").write_text("{}", encoding="utf-8")
            args = argparse.Namespace(mode="reference", candidate=None, reference=None, case=None)

            def print_output(text, **kwargs):
                if text.startswith("Report:"):
                    raise BrokenPipeError("closed output")

            with patch.object(corpus, "ROOT", root), patch("corpus.load_cases", return_value=[{"id": "case"}]), \
                 patch("corpus.reference_executable", return_value=root / "reference"), \
                 patch("corpus.fingerprint", return_value={}), \
                 patch("corpus.evaluate_case", return_value={"id": "case", "passed": True, "failures": []}), \
                 patch("corpus.print", side_effect=print_output, create=True), \
                 self.assertRaisesRegex(BrokenPipeError, "closed output"):
                corpus.run(args)
            self.assertFalse(previous.exists())
            report_path = next((root / "artifacts/corpus").glob("*/report.json"))
            self.assertTrue(json.loads(report_path.read_text(encoding="utf-8"))["passed"])

    def test_failed_report_write_preserves_previous_run(self):
        for failing_write in (1, 2):
            with self.subTest(failing_write=failing_write), workspace() as temp:
                root = Path(temp)
                manifest = root / "tests/corpus/manifest.json"
                manifest.parent.mkdir(parents=True)
                manifest.write_text("{}", encoding="utf-8")
                (root / "config").mkdir()
                (root / "config/toolchain.json").write_text("{}", encoding="utf-8")
                previous = root / "artifacts/corpus/20260101T000000Z-1234abcd"
                previous.mkdir(parents=True)
                (previous / "report.json").write_text("old evidence", encoding="utf-8")
                args = argparse.Namespace(mode="reference", candidate=None, reference=None, case=None)
                write_json = corpus.write_json
                writes = []

                def write(path, data):
                    writes.append(path)
                    if len(writes) == failing_write:
                        raise OSError("report write failed")
                    write_json(path, data)

                with patch.object(corpus, "ROOT", root), patch("corpus.load_cases", return_value=[{"id": "case"}]), \
                     patch("corpus.reference_executable", return_value=root / "reference"), \
                     patch("corpus.fingerprint", return_value={}), \
                     patch("corpus.evaluate_case", return_value={"id": "case", "passed": True, "failures": []}), \
                     patch("corpus.write_json", side_effect=write), patch("sys.stdout", new_callable=io.StringIO), \
                     self.assertRaisesRegex(OSError, "report write failed"):
                    corpus.run(args)
                self.assertEqual((previous / "report.json").read_text(encoding="utf-8"), "old evidence")
                self.assertEqual(len(list((root / "artifacts/corpus").iterdir())), 2)

    def test_parallel_runner_rejects_invalid_jobs(self):
        args = argparse.Namespace(mode="reference", candidate=None, reference=None, case=None, jobs=0)
        with self.assertRaisesRegex(ToolError, "positive integer"):
            corpus.run(args)

    def test_case_evaluation_detects_fixture_mutation(self):
        config = load_config()
        with workspace() as temp:
            root = Path(temp)
            fixture = root / "fixture"
            fixture.mkdir()
            (fixture / "input").write_text("original", encoding="utf-8")
            case = {"id": "fixture", "category": "test", "path": "fixture", "mode": "check",
                    "compile_exit": 0, "flags": []}
            reference = root / "reference"
            candidate = root / "candidate"

            def mutate(case, *, tool, protocol, source, output_dir, config, env, single_file):
                if tool == reference:
                    (source / "input").write_text("changed", encoding="utf-8")
                return {"output_dir": str(output_dir), "compile": process_record()}

            with patch("corpus.run_case", side_effect=mutate) as run, \
                 self.assertRaisesRegex(ToolError, "Reference changed fixture inputs"):
                corpus.evaluate_case(case, directory=root / "results", manifest_path=root / "manifest.json",
                                     reference=reference, candidate=candidate, candidate_protocol=config["candidate"],
                                     config=config, env={}, single_file=False)
            self.assertEqual(run.call_count, 1)


if __name__ == "__main__":
    unittest.main()
