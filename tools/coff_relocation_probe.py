"""Exercise AMD64 COFF external-symbol relocations with a real linker."""

from __future__ import annotations

import argparse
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
        fixture = ROOT / "tests/native" / ("relocation_probe" + cfg["source_suffix"])
        caller = ROOT / "tests/native/call_i32.py"
        unwind_inspector = ROOT / "tests/native/inspect_win64_unwind.py"
        root = ROOT / "artifacts/coff-relocation-probe" / uuid.uuid4().hex / "directory with spaces"
        root.mkdir(parents=True, exist_ok=False)
        report_path = root / "result.json"
        env = os.environ.copy()
        env.update(cfg["environment"])
        timeout = cfg["timeouts"]["compile_seconds"]
        report = {"purpose": "cross-object AMD64 REL32 and rooted IR call; not a complete compiler build", "target": {"architecture": "amd64", "operating_system": "windows", "abi": "msvc", "object_format": "coff", "pointer_bits": 64, "byte_order": "little"}, "environment_overrides": cfg["environment"], "fixture": {"path": str(fixture), "sha256": digest(fixture)}, "caller": {"path": str(caller), "sha256": digest(caller)}, "unwind_inspector": {"path": str(unwind_inspector), "sha256": digest(unwind_inspector)}}
        for name, tool, version_args in (("reference", reference, cfg["reference"]["version_arguments"]), ("linker", linker, ["--version"]), ("readobj", readobj, ["--version"])):
            report[name] = {"path": str(tool), "sha256": digest(tool), "version": capture([str(tool)] + version_args, cwd=root, env=env, timeout=timeout)}
            write_json(report_path, report)
            version = report[name]["version"]
            if version["error"] or version["exit_code"] != 0:
                raise ToolError(f"Cannot determine {name} version; inspect {report_path}.")
        driver = root / "relocation-probe.exe"
        flags = ["-file", f"-collection:seam={ROOT / 'src'}", "-vet", "-strict-style", "-warnings-as-errors"]
        report["build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=fixture, output=driver, flags=flags), cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["build"]["error"] or report["build"]["exit_code"] != 0 or not driver.is_file():
            raise ToolError(f"The relocation probe failed to build; inspect {report_path}.")
        report["driver_sha256"] = digest(driver)
        obj, helper = root / "caller.obj", root / "helper.obj"
        report["produce"] = capture([str(driver), str(obj), str(helper)], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["produce"]["error"] or report["produce"]["exit_code"] != 0 or not obj.is_file() or not helper.is_file():
            raise ToolError(f"Object creation failed; inspect {report_path}.")
        report["objects"] = {"caller_sha256": digest(obj), "helper_sha256": digest(helper)}
        repeated_obj, repeated_helper = root / "caller-repeat.obj", root / "helper-repeat.obj"
        report["produce_repeat"] = capture([str(driver), str(repeated_obj), str(repeated_helper)], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["produce_repeat"]["error"] or report["produce_repeat"]["exit_code"] != 0 or not repeated_obj.is_file() or not repeated_helper.is_file() or repeated_obj.read_bytes() != obj.read_bytes() or repeated_helper.read_bytes() != helper.read_bytes():
            raise ToolError(f"Object creation was not deterministic; inspect {report_path}.")
        report["inspection"] = capture([str(readobj), "--relocations", "--symbols", str(obj)], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        inspection = report["inspection"]
        if inspection["error"] or inspection["exit_code"] != 0 or b"IMAGE_REL_AMD64_REL32" not in stream(inspection, "stdout") or b"helper_function" not in stream(inspection, "stdout"):
            raise ToolError(f"External relocation inspection failed; inspect {report_path}.")
        dll, expected = root / "output.dll", root / "reference.dll"
        report["link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:call_value", f"/out:{dll}", str(obj), str(helper)], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["link"]["error"] or report["link"]["exit_code"] != 0 or not dll.is_file():
            raise ToolError(f"Relocated link failed; inspect {report_path}.")
        missing = root / "missing.dll"
        report["missing_link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:call_value", f"/out:{missing}", str(obj)], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        failure = report["missing_link"]
        if failure["error"] or failure["exit_code"] != 1 or b"undefined symbol: helper_function" not in stream(failure, "stderr") or missing.exists():
            raise ToolError(f"Missing relocation target did not fail as expected; inspect {report_path}.")
        source = root / "source"
        source.mkdir()
        source_file = source / ("main" + cfg["source_suffix"])
        source_file.write_text('package main\nhelper_function :: proc "c"() -> i32 { return 42 }\n@(export)\ncall_value :: proc "c"() -> i32 { return helper_function() }\n', encoding="utf-8", newline="\n")
        report["source_sha256"] = digest(source_file)
        report["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=source, output=expected, flags=["-build-mode:dll"]), cwd=source, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["reference_build"]["error"] or report["reference_build"]["exit_code"] != 0 or not expected.is_file():
            raise ToolError(f"Reference DLL build failed; inspect {report_path}.")
        for key, path in (("call", dll), ("reference_call", expected)):
            report[key] = capture([sys.executable, str(caller), str(path), "call_value"], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
            write_json(report_path, report)
        actual, baseline = report["call"], report["reference_call"]
        if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != b"42\n" or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr"):
            raise ToolError(f"Relocated function differs from reference; inspect {report_path}.")
        ir_obj, ir_helper, ir_dll = root / "ir-caller.obj", root / "ir-helper.obj", root / "ir-output.dll"
        report["ir_produce"] = capture([str(driver), str(ir_obj), str(ir_helper), "ir"], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["ir_produce"]["error"] or report["ir_produce"]["exit_code"] != 0 or not ir_obj.is_file() or not ir_helper.is_file():
            raise ToolError(f"IR call emission failed; inspect {report_path}.")
        report["ir_object_sha256"] = digest(ir_obj)
        report["ir_inspection"] = capture([str(readobj), "--relocations", "--unwind", str(ir_obj)], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        inspected = report["ir_inspection"]
        inspected_text = stream(inspected, "stdout")
        if inspected["error"] or inspected["exit_code"] != 0 or b"IMAGE_REL_AMD64_REL32" not in inspected_text or b"helper_function" not in inspected_text or b"ALLOC_SMALL" not in inspected_text:
            raise ToolError(f"IR call relocation or unwind inspection failed; inspect {report_path}.")
        report["ir_link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:call_value", f"/out:{ir_dll}", str(ir_obj), str(ir_helper)], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["ir_link"]["error"] or report["ir_link"]["exit_code"] != 0 or not ir_dll.is_file():
            raise ToolError(f"IR call link failed; inspect {report_path}.")
        report["ir_call"] = capture([sys.executable, str(caller), str(ir_dll), "call_value"], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
        report["ir_unwind"] = capture([sys.executable, str(unwind_inspector), str(ir_dll), "call_value"], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
        write_json(report_path, report)
        actual = report["ir_call"]
        unwound = report["ir_unwind"]
        if actual["error"] or actual["exit_code"] != 0 or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or unwound["error"] or unwound["exit_code"] != 0 or stream(unwound, "stdout") != b"win64 unwind restored caller\n" or stream(unwound, "stderr"):
            raise ToolError(f"IR call result or Windows unwind differs; inspect {report_path}.")
        print("PASS REL32 inspection, linked call, and reference result")
        print("PASS unresolved external fails without an output")
        print("PASS rooted IR call and Windows virtual unwind")
        print(f"Report: {report_path}")
        return 0
    except (OSError, ToolError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
