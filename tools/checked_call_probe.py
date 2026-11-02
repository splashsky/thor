"""Compare checked direct-call fragments with independently built reference DLLs."""

from __future__ import annotations

import argparse
import hashlib
import os
from pathlib import Path
import platform
import sys
import uuid

from common import ROOT, ToolError, capture, command, digest, executable, load_config, reference_executable, stream, write_json


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--linker", required=True)
    parser.add_argument("--readobj", required=True)
    args = parser.parse_args()
    try:
        if os.name != "nt" or platform.machine().lower() not in ("amd64", "x86_64"):
            raise ToolError("This probe requires a Windows AMD64 host.")
        cfg = load_config()
        reference = reference_executable(cfg)
        linker, readobj = executable(args.linker), executable(args.readobj)
        fixture = ROOT / "tests/native" / ("checked_return_probe" + cfg["source_suffix"])
        caller = ROOT / "tests/native/call_i32.py"
        unwind_inspector = ROOT / "tests/native/inspect_win64_unwind.py"
        stateful_fixture = ROOT / "tests/native" / ("stateful_callee" + cfg["source_suffix"])
        stateful_caller = ROOT / "tests/native/call_i32_last_error.py"
        root = ROOT / "artifacts/checked-call-probe" / uuid.uuid4().hex / "directory with spaces"
        root.mkdir(parents=True, exist_ok=False)
        report_path = root / "result.json"
        env = os.environ.copy()
        env.update(cfg["environment"])
        timeout = cfg["timeouts"]["compile_seconds"]
        report = {"purpose": "checked source function call fragment with explicit callee dependency; not a complete compiler build", "target": {"architecture": "amd64", "operating_system": "windows", "abi": "msvc", "object_format": "coff", "pointer_bits": 64, "byte_order": "little"}, "environment_overrides": cfg["environment"], "environment_sha256": hashlib.sha256(repr(sorted(env.items())).encode("utf-8")).hexdigest(), "fixture": {"path": str(fixture), "sha256": digest(fixture)}, "caller": {"path": str(caller), "sha256": digest(caller), "python": sys.executable, "python_sha256": digest(Path(sys.executable)), "python_version": sys.version}, "unwind_inspector": {"path": str(unwind_inspector), "sha256": digest(unwind_inspector)}, "stateful_fixture": {"path": str(stateful_fixture), "sha256": digest(stateful_fixture)}, "stateful_caller": {"path": str(stateful_caller), "sha256": digest(stateful_caller)}, "cases": [], "refusals": []}
        for name, tool, version_args in (("reference", reference, cfg["reference"]["version_arguments"]), ("linker", linker, ["--version"]), ("readobj", readobj, ["--version"])):
            report[name] = {"path": str(tool), "sha256": digest(tool), "version": capture([str(tool)] + version_args, cwd=root, env=env, timeout=timeout)}
            write_json(report_path, report)
            version = report[name]["version"]
            if version["error"] or version["exit_code"] != 0 or not (stream(version, "stdout").strip() or stream(version, "stderr").strip()):
                raise ToolError(f"Cannot determine {name} version; inspect {report_path}.")
        driver = root / "checked-call-probe.exe"
        flags = ["-file", f"-collection:seam={ROOT / 'src'}", "-vet", "-strict-style", "-warnings-as-errors"]
        report["build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=fixture, output=driver, flags=flags), cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["build"]["error"] or report["build"]["exit_code"] != 0 or not driver.is_file():
            raise ToolError(f"The checked call driver failed to build; inspect {report_path}.")
        report["driver_sha256"] = digest(driver)
        for label, value, caller_body, forward in (("direct", 7, "g()", False), ("forward", -42, "g()", True), ("grouped", 65, "(g())", False)):
            case_dir = root / label
            case_dir.mkdir()
            source = case_dir / "source"
            source.mkdir()
            path = source / ("main" + cfg["source_suffix"])
            callee_text = f'g :: proc "c"() -> i32 {{ return {value} }}\n'
            caller_text = f'@(export)\nreturn_value :: proc "c"() -> i32 {{ return {caller_body} }}\n'
            path.write_text("package main\n" + (caller_text + callee_text if forward else callee_text + caller_text), encoding="utf-8", newline="\n")
            obj, helper, output, expected = case_dir / "caller.obj", case_dir / "callee.obj", case_dir / "output.dll", case_dir / "reference.dll"
            case = {"id": label, "value": value, "source_sha256": digest(path)}
            report["cases"].append(case)
            for key, argv, destination in (("produce_caller", [str(driver), str(path), "return_value", str(obj), "g", "g"], obj), ("produce_callee", [str(driver), str(path), "g", str(helper)], helper)):
                case[key] = capture(argv, cwd=case_dir, env=env, timeout=timeout)
                write_json(report_path, report)
                if case[key]["error"] or case[key]["exit_code"] != 0 or stream(case[key], "stdout") or stream(case[key], "stderr") or not destination.is_file():
                    raise ToolError(f"The checked call fragment failed; inspect {report_path}.")
            case["caller_sha256"], case["callee_sha256"] = digest(obj), digest(helper)
            case["inspect"] = capture([str(readobj), "--relocations", "--unwind", str(obj)], cwd=case_dir, env=env, timeout=timeout)
            write_json(report_path, report)
            if case["inspect"]["error"] or case["inspect"]["exit_code"] != 0 or b"IMAGE_REL_AMD64_REL32 g" not in stream(case["inspect"], "stdout") or b"ALLOC_SMALL" not in stream(case["inspect"], "stdout"):
                raise ToolError(f"The checked call dependency or unwind data differs; inspect {report_path}.")
            case["link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:return_value", f"/out:{output}", str(obj), str(helper)], cwd=case_dir, env=env, timeout=timeout)
            case["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=source, output=expected, flags=["-build-mode:dll"]), cwd=source, env=env, timeout=timeout)
            write_json(report_path, report)
            if case["link"]["error"] or case["link"]["exit_code"] != 0 or not output.is_file() or case["reference_build"]["error"] or case["reference_build"]["exit_code"] != 0 or not expected.is_file():
                raise ToolError(f"The checked call or reference library failed to link; inspect {report_path}.")
            for key, dll in (("call", output), ("reference_call", expected)):
                case[key] = capture([sys.executable, str(caller), str(dll), "return_value"], cwd=case_dir, env=env, timeout=cfg["timeouts"]["run_seconds"])
                write_json(report_path, report)
            actual, baseline = case["call"], case["reference_call"]
            if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != f"{value}\n".encode() or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stderr"):
                raise ToolError(f"The checked call result differs; inspect {report_path}.")
            case["unwind"] = capture([sys.executable, str(unwind_inspector), str(output), "return_value"], cwd=case_dir, env=env, timeout=cfg["timeouts"]["run_seconds"])
            write_json(report_path, report)
            if case["unwind"]["error"] or case["unwind"]["exit_code"] != 0 or stream(case["unwind"], "stdout") != b"win64 unwind restored caller\n" or stream(case["unwind"], "stderr"):
                raise ToolError(f"The checked call could not unwind; inspect {report_path}.")
            print(f"PASS checked call {label} = {value}")
        state_dir = root / "stateful foreign call"
        state_dir.mkdir()
        stub = state_dir / ("stub" + cfg["source_suffix"])
        stub.write_text('package main\nforeign import fake "system:kernel32.lib"\nforeign fake { g :: proc "c"() -> i32 --- }\n@(export)\nreturn_value :: proc "c"() -> i32 { return g() }\n', encoding="utf-8", newline="\n")
        state_source = state_dir / "reference source"
        state_source.mkdir()
        state_path = state_source / ("main" + cfg["source_suffix"])
        state_path.write_text('package main\nimport win32 "core:sys/windows"\ng :: proc "c"() -> i32 { old := win32.GetLastError(); win32.SetLastError(old + 1); return i32(old + 1) }\n@(export)\nreturn_value :: proc "c"() -> i32 { return g() }\n', encoding="utf-8", newline="\n")
        obj, helper, output, expected = state_dir / "caller.obj", state_dir / "callee.obj", state_dir / "output.dll", state_dir / "reference.dll"
        state_driver = state_dir / "stateful-callee.exe"
        case = {"purpose": "checked foreign call with injected stateful callee; reference uses equivalent Windows APIs", "stub_sha256": digest(stub), "reference_source_sha256": digest(state_path)}
        report["stateful"] = case
        case["driver_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=stateful_fixture, output=state_driver, flags=flags), cwd=state_dir, env=env, timeout=timeout)
        write_json(report_path, report)
        if case["driver_build"]["error"] or case["driver_build"]["exit_code"] != 0 or not state_driver.is_file():
            raise ToolError(f"The stateful test callee driver failed to build; inspect {report_path}.")
        case["driver_sha256"] = digest(state_driver)
        case["produce_caller"] = capture([str(driver), str(stub), "return_value", str(obj), "g", "g"], cwd=state_dir, env=env, timeout=timeout)
        case["produce_callee"] = capture([str(state_driver), str(helper)], cwd=state_dir, env=env, timeout=timeout)
        write_json(report_path, report)
        if any(case[key]["error"] or case[key]["exit_code"] != 0 or stream(case[key], "stdout") or stream(case[key], "stderr") for key in ("produce_caller", "produce_callee")) or not obj.is_file() or not helper.is_file():
            raise ToolError(f"The stateful call fragments failed; inspect {report_path}.")
        case["caller_sha256"], case["callee_sha256"] = digest(obj), digest(helper)
        case["link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:return_value", f"/out:{output}", str(obj), str(helper)], cwd=state_dir, env=env, timeout=timeout)
        case["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=state_source, output=expected, flags=["-build-mode:dll"]), cwd=state_source, env=env, timeout=timeout)
        write_json(report_path, report)
        if case["link"]["error"] or case["link"]["exit_code"] != 0 or not output.is_file() or case["reference_build"]["error"] or case["reference_build"]["exit_code"] != 0 or not expected.is_file():
            raise ToolError(f"The stateful call or reference library failed to link; inspect {report_path}.")
        for key, dll in (("call", output), ("reference_call", expected)):
            case[key] = capture([sys.executable, str(stateful_caller), str(dll), "return_value"], cwd=state_dir, env=env, timeout=cfg["timeouts"]["run_seconds"])
            write_json(report_path, report)
        actual, baseline = case["call"], case["reference_call"]
        if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != b"11,12,12\n" or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stderr"):
            raise ToolError(f"The stateful foreign call differs; inspect {report_path}.")
        print("PASS checked foreign call preserves stateful callee effects")
        for label, callee, caller_proc in (
            ("default_argument", 'g :: proc "c"(x: i32 = 7) -> i32 { return x }\n', 'proc "c"() -> i32 { return g() }'),
            ("explicit_argument", 'g :: proc "c"(x: i32) -> i32 { return x }\n', 'proc "c"() -> i32 { return g(7) }'),
            ("procedure_alias", 'g :: proc "c"() -> i32 { return 7 }\np :: g\n', 'proc "c"() -> i32 { return p() }'),
            ("procedure_variable", 'g :: proc "c"() -> i32 { return 7 }\np: proc "c"() -> i32 = g\n', 'proc "c"() -> i32 { return p() }'),
            ("non_c_callee", 'g :: proc "contextless"() -> i32 { return 7 }\n', 'proc "c"() -> i32 { return g() }'),
            ("non_c_caller", 'g :: proc "c"() -> i32 { return 7 }\n', 'proc() -> i32 { return g() }'),
            ("wider_result", 'g :: proc "c"() -> i64 { return 7 }\n', 'proc "c"() -> i64 { return g() }'),
            ("nested_expression", 'g :: proc "c"() -> i32 { return 7 }\n', 'proc "c"() -> i32 { return g() + 1 }'),
            ("extra_statement", 'g :: proc "c"() -> i32 { return 7 }\n', 'proc "c"() -> i32 { x := 1; _ = x; return g() }'),
            ("branch_returns", 'g :: proc "c"() -> i32 { return 7 }\nh :: proc "c"() -> i32 { return 8 }\n', 'proc "c"() -> i32 { if true { return g() } else { return h() } }'),
        ):
            case_dir = root / label
            case_dir.mkdir()
            source = case_dir / "source"
            source.mkdir()
            path = source / ("main" + cfg["source_suffix"])
            path.write_text(f'package main\n{callee}@(export)\nreturn_value :: {caller_proc}\n', encoding="utf-8", newline="\n")
            obj, expected = case_dir / "output.obj", case_dir / "reference.dll"
            case = {"id": label, "source_sha256": digest(path)}
            report["refusals"].append(case)
            case["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=source, output=expected, flags=["-build-mode:dll"]), cwd=source, env=env, timeout=timeout)
            case["produce"] = capture([str(driver), str(path), "return_value", str(obj), "g", "g"], cwd=case_dir, env=env, timeout=timeout)
            write_json(report_path, report)
            if case["reference_build"]["error"] or case["reference_build"]["exit_code"] != 0 or not expected.is_file() or case["produce"]["error"] or case["produce"]["exit_code"] != 3 or stream(case["produce"], "stdout") or stream(case["produce"], "stderr") or obj.exists():
                raise ToolError(f"The ineligible call did not fail closed; inspect {report_path}.")
            print(f"PASS fail-closed call {label}")
        print(f"Report: {report_path}")
        return 0
    except (OSError, ToolError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
