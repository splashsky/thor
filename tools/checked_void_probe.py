"""Compare a checked empty void fragment with an independently built DLL."""

from __future__ import annotations

import argparse
import hashlib
import os
from pathlib import Path
import platform
import struct
import sys
import uuid

from common import ROOT, ToolError, capture, command, digest, executable, load_config, reference_executable, stream, write_json


def text_bytes(path: Path) -> bytes:
    data = path.read_bytes()
    try:
        machine, count, _, _, _, optional, _ = struct.unpack_from("<HHIIIHH", data, 0)
        if machine != 0x8664 or count < 1:
            raise ValueError("not an AMD64 COFF object")
        section = 20 + optional
        name, _, _, size, offset = struct.unpack_from("<8sIIII", data, section)
        if name.rstrip(b"\0") != b".text" or offset + size > len(data):
            raise ValueError("invalid text section")
        return data[offset:offset + size]
    except (ValueError, struct.error) as error:
        raise ToolError(f"Invalid COFF object {path}: {error}") from error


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
        caller = ROOT / "tests/native/call_void.py"
        root = ROOT / "artifacts/checked-void-probe" / uuid.uuid4().hex / "directory with spaces"
        root.mkdir(parents=True, exist_ok=False)
        report_path = root / "result.json"
        env = os.environ.copy()
        env.update(cfg["environment"])
        timeout = cfg["timeouts"]["compile_seconds"]
        report = {"purpose": "checked empty C ABI void function fragment, not a complete compiler build", "target": {"architecture": "amd64", "operating_system": "windows", "abi": "msvc", "object_format": "coff", "pointer_bits": 64, "byte_order": "little"}, "environment_overrides": cfg["environment"], "environment_sha256": hashlib.sha256(repr(sorted(env.items())).encode("utf-8")).hexdigest(), "fixture": {"path": str(fixture), "sha256": digest(fixture)}, "caller": {"path": str(caller), "sha256": digest(caller), "python": sys.executable, "python_sha256": digest(Path(sys.executable)), "python_version": sys.version}, "refusals": []}
        for name, tool, version_args in (("reference", reference, cfg["reference"]["version_arguments"]), ("linker", linker, ["--version"]), ("readobj", readobj, ["--version"])):
            report[name] = {"path": str(tool), "sha256": digest(tool), "version": capture([str(tool)] + version_args, cwd=root, env=env, timeout=timeout)}
            write_json(report_path, report)
            version = report[name]["version"]
            if version["error"] or version["exit_code"] != 0 or not (stream(version, "stdout").strip() or stream(version, "stderr").strip()):
                raise ToolError(f"Cannot determine {name} version; inspect {report_path}.")
        driver = root / "checked-void-probe.exe"
        flags = ["-file", f"-collection:seam={ROOT / 'src'}", "-vet", "-strict-style", "-warnings-as-errors"]
        report["build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=fixture, output=driver, flags=flags), cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["build"]["error"] or report["build"]["exit_code"] != 0 or not driver.is_file():
            raise ToolError(f"The checked fragment driver failed to build; inspect {report_path}.")
        report["driver_sha256"] = digest(driver)
        source = root / "source"
        source.mkdir()
        path = source / ("main" + cfg["source_suffix"])
        path.write_text('package main\n@(export)\nquiet :: proc "c"() {}\n', encoding="utf-8", newline="\n")
        report["source_sha256"] = digest(path)
        obj, dll, expected = root / "quiet.obj", root / "quiet.dll", root / "reference.dll"
        report["produce"] = capture([str(driver), str(path), "quiet", str(obj), "--void"], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["produce"]["error"] or report["produce"]["exit_code"] != 0 or stream(report["produce"], "stdout") or stream(report["produce"], "stderr") or not obj.is_file():
            raise ToolError(f"The checked void fragment failed; inspect {report_path}.")
        report["object_sha256"] = digest(obj)
        report["text_hex"] = text_bytes(obj).hex()
        if report["text_hex"] != "c3":
            raise ToolError(f"The void fragment did not encode the leaf return; inspect {report_path}.")
        report["inspect"] = capture([str(readobj), "--sections", "--symbols", str(obj)], cwd=root, env=env, timeout=timeout)
        report["link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:quiet", f"/out:{dll}", str(obj)], cwd=root, env=env, timeout=timeout)
        report["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=source, output=expected, flags=["-build-mode:dll"]), cwd=source, env=env, timeout=timeout)
        write_json(report_path, report)
        if any(report[key]["error"] or report[key]["exit_code"] != 0 for key in ("inspect", "link", "reference_build")) or not dll.is_file() or not expected.is_file():
            raise ToolError(f"The fragment or reference failed to link; inspect {report_path}.")
        inspection = stream(report["inspect"], "stdout")
        if b"Name: quiet" not in inspection or b"RelocationCount: 0" not in inspection or b"Name: .pdata" in inspection or b"Name: .xdata" in inspection:
            raise ToolError(f"The leaf symbol or section layout differs; inspect {report_path}.")
        for key, library in (("call", dll), ("reference_call", expected)):
            report[key] = capture([sys.executable, str(caller), str(library), "quiet"], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
            write_json(report_path, report)
        actual, baseline = report["call"], report["reference_call"]
        if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != b"23063\n" or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stderr"):
            raise ToolError(f"The checked void call differs; inspect {report_path}.")
        for label, declaration in (("nonempty", 'quiet :: proc "c"() { _ = 1 }'), ("explicit_return", 'quiet :: proc "c"() { return }'), ("parameter", 'quiet :: proc "c"(x: i32) {}'), ("non_c", 'quiet :: proc() {}'), ("value_return", 'quiet :: proc "c"() -> i32 { return 1 }'), ("effect", 'x: int\nquiet :: proc "c"() { x = 1 }')):
            case_dir = root / label
            case_dir.mkdir()
            case_source = case_dir / "source"
            case_source.mkdir()
            case_path = case_source / ("main" + cfg["source_suffix"])
            case_path.write_text('package main\n' + declaration + '\nmain :: proc() {}\n', encoding="utf-8", newline="\n")
            case_obj, case_ref = case_dir / "quiet.obj", case_dir / "reference.exe"
            item = {"id": label, "source_sha256": digest(case_path)}
            report["refusals"].append(item)
            item["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=case_source, output=case_ref, flags=[]), cwd=case_source, env=env, timeout=timeout)
            item["produce"] = capture([str(driver), str(case_path), "quiet", str(case_obj), "--void"], cwd=case_dir, env=env, timeout=timeout)
            write_json(report_path, report)
            if item["reference_build"]["error"] or item["reference_build"]["exit_code"] != 0 or not case_ref.is_file() or item["produce"]["error"] or item["produce"]["exit_code"] != 3 or stream(item["produce"], "stdout") or stream(item["produce"], "stderr") or case_obj.exists():
                raise ToolError(f"The ineligible void fragment did not fail closed; inspect {report_path}.")
        print("PASS checked empty void fragment, reference call and fail-closed cases")
        print(f"Report: {report_path}")
        return 0
    except (OSError, ToolError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
