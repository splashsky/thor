"""Exercise the explicit unlimited Windows process executor with a real child."""

from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import sys
import uuid

from common import ROOT, ToolError, capture, command, digest, load_config, reference_executable, stream, write_json


def main() -> int:
    try:
        if os.name != "nt" or platform.machine().lower() not in ("amd64", "x86_64"):
            raise ToolError("This probe requires a Windows AMD64 host.")
        cfg = load_config()
        reference = reference_executable(cfg)
        fixture = ROOT / "tests/native" / ("windows_process_probe" + cfg["source_suffix"])
        child = ROOT / "tests/native/windows_process_child.py"
        native_fixture = ROOT / "tests/native" / ("windows_process_native_child" + cfg["source_suffix"])
        arguments_fixture = ROOT / "tests/native" / ("windows_arguments_probe" + cfg["source_suffix"])
        root = ROOT / "artifacts/windows-process-probe" / uuid.uuid4().hex / "directory with spaces"
        root.mkdir(parents=True, exist_ok=False)
        report_path = root / "result.json"
        env = os.environ.copy()
        env.update(cfg["environment"])
        env["PARENT_ONLY_SECRET"] = "must not be inherited"
        timeout = cfg["timeouts"]["compile_seconds"]
        report = {"purpose": "Windows process execution and wide command-line argument capture", "environment_overrides": cfg["environment"], "environment_sha256": hashlib.sha256(repr(sorted(env.items())).encode("utf-8")).hexdigest(), "fixture": {"path": str(fixture), "sha256": digest(fixture)}, "native_fixture": {"path": str(native_fixture), "sha256": digest(native_fixture)}, "arguments_fixture": {"path": str(arguments_fixture), "sha256": digest(arguments_fixture)}, "child": {"path": str(child), "sha256": digest(child), "python": sys.executable, "python_sha256": digest(Path(sys.executable)), "python_version": sys.version}, "reference": {"path": str(reference), "sha256": digest(reference), "version": capture([str(reference)] + cfg["reference"]["version_arguments"], cwd=root, env=env, timeout=timeout)}, "cases": []}
        write_json(report_path, report)
        if report["reference"]["version"]["error"] or report["reference"]["version"]["exit_code"] != 0:
            raise ToolError(f"Reference version query failed; inspect {report_path}.")
        driver = root / "process-probe.exe"
        flags = ["-file", f"-collection:seam={ROOT / 'src'}", "-vet", "-strict-style", "-warnings-as-errors"]
        report["build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=fixture, output=driver, flags=flags), cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["build"]["error"] or report["build"]["exit_code"] != 0 or not driver.is_file():
            raise ToolError(f"The process test driver failed to build; inspect {report_path}.")
        report["driver_sha256"] = digest(driver)
        arguments_driver = root / "wide arguments.exe"
        report["arguments_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=arguments_fixture, output=arguments_driver, flags=flags), cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["arguments_build"]["error"] or report["arguments_build"]["exit_code"] != 0 or not arguments_driver.is_file():
            raise ToolError(f"The wide-argument driver failed to build; inspect {report_path}.")
        report["arguments_driver_sha256"] = digest(arguments_driver)
        wide_arguments = ["", "a b", "tab\tvalue", 'a"b', 'slash\\"quote', "trailing\\", "\u03bb", "\U0001f98a"]
        report["arguments_run"] = capture([str(arguments_driver)] + wide_arguments, cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        expected_arguments = b"".join(len(value.encode("utf-8")).to_bytes(4, "little") + value.encode("utf-8") for value in wide_arguments)
        if report["arguments_run"]["error"] or report["arguments_run"]["exit_code"] != 0 or stream(report["arguments_run"], "stdout") != expected_arguments or stream(report["arguments_run"], "stderr"):
            raise ToolError(f"Wide command-line arguments differ; inspect {report_path}.")
        print("PASS wide command-line arguments")
        child_directory = root / "native executable with spaces"
        child_directory.mkdir()
        native_child = child_directory / "child executable.exe"
        report["native_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=native_fixture, output=native_child, flags=["-file", "-vet", "-strict-style", "-warnings-as-errors"]), cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["native_build"]["error"] or report["native_build"]["exit_code"] != 0 or not native_child.is_file():
            raise ToolError(f"The native child failed to build; inspect {report_path}.")
        report["native_child_sha256"] = digest(native_child)
        arguments = ["", "a b", "tab\tvalue", 'a"b', 'slash\\"quote', "trailing\\", "\u03bb", "{x}=y"]
        driver_arguments = ["__unicode__" if value == "\u03bb" else value for value in arguments]
        for mode, expected_exit, child_runs in (("normal", 23, True), ("zero_writes", 23, True), ("unicode_cwd", 23, True), ("program_path", 0, True), ("program_unicode", 0, True), ("overflow", 61, True), ("closed_stdout", 23, True), ("closed_stderr", 23, True), ("handles", 0, True), ("parallel", 0, False), ("deadline", 62, False), ("cancel", 62, False), ("stdin", 62, False), ("duplicate", 62, False), ("empty_environment", 62, False), ("relative", 62, False), ("launch", 63, False)):
            directory = root / ("unicode_\u03bb" if mode == "unicode_cwd" else "executable_\u03bb" if mode == "program_unicode" else mode)
            directory.mkdir()
            secret, marker = directory / "private handle", directory / "started"
            secret.write_bytes(b"private parent handle")
            if mode == "program_unicode":
                shutil.copyfile(native_child, directory / "child_\u03bb.exe")
            executable_path = directory / "missing.exe" if mode == "launch" else native_child if mode == "program_path" else Path(sys.executable)
            child_arguments = ["__close_stdout__"] if mode == "closed_stdout" else ["__close_stderr__"] if mode == "closed_stderr" else ["__zero_writes__"] if mode == "zero_writes" else driver_arguments
            secret_argument = "__local_secret__" if mode in ("unicode_cwd", "program_unicode") else str(secret)
            marker_argument = "__local_marker__" if mode == "unicode_cwd" else str(marker)
            if mode == "program_unicode":
                argv = [str(driver), mode, secret_argument, "__local_executable__", "__child_local_marker__"]
            elif mode == "program_path":
                argv = [str(driver), mode, secret_argument, str(executable_path), marker_argument]
            else:
                argv = [str(driver), mode, secret_argument, str(executable_path), str(child), marker_argument] + child_arguments
            record = capture(argv, cwd=directory, env=env, timeout=timeout)
            case = {"id": mode, "process": record, "marker_exists": marker.exists()}
            report["cases"].append(case)
            write_json(report_path, report)
            if record["error"] or record["exit_code"] != expected_exit or marker.exists() != child_runs:
                raise ToolError(f"Unexpected process outcome for {mode}; inspect {report_path}.")
            if mode == "parallel" and not (marker.with_name(marker.name + ".0").is_file() and marker.with_name(marker.name + ".1").is_file()):
                raise ToolError(f"Concurrent children did not complete; inspect {report_path}.")
            payload = {"arguments": ["__zero_writes__"] if mode == "zero_writes" else arguments, "cwd": str(directory), "probe": "explicit_\u03bb", "hidden": None, "stdin": "", "leaked": False}
            expected_stdout = b"OUT\0" + json.dumps(payload, ensure_ascii=True, separators=(",", ":")).encode("ascii") + b"\n" + b"A" * 180000
            expected_stderr = b"ERR\0" + b"B" * 180000
            if mode in ("normal", "zero_writes", "unicode_cwd"):
                correct = stream(record, "stdout") == expected_stdout and stream(record, "stderr") == expected_stderr
            elif mode in ("program_path", "program_unicode"):
                correct = stream(record, "stdout") == b"native child\n" and not stream(record, "stderr")
            elif mode == "overflow":
                correct = stream(record, "stdout") == expected_stdout[:32] and stream(record, "stderr") == expected_stderr[:32]
            elif mode == "closed_stdout":
                correct = not stream(record, "stdout") and stream(record, "stderr") == expected_stderr
            elif mode == "closed_stderr":
                correct = stream(record, "stdout") == b"OUT\0" + b"A" * 180000 and not stream(record, "stderr")
            elif mode == "handles":
                correct = stream(record, "stdout") == b"handles stable\n" and stream(record, "stderr") == b""
            elif mode == "parallel":
                correct = stream(record, "stdout") == b"parallel complete\n" and stream(record, "stderr") == b""
            else:
                correct = not stream(record, "stdout") and not stream(record, "stderr")
            if not correct:
                raise ToolError(f"Captured process bytes differ for {mode}; inspect {report_path}.")
            print(f"PASS process {mode}")
        print(f"Report: {report_path}")
        return 0
    except (OSError, ToolError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
