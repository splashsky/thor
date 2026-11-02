"""Exercise the injected COFF linker adapter with real Windows tools.

The probe builds test drivers using the configured compiler, generates objects
through Thor's machine and checked-function paths, and compares linked outputs
with independently built reference programs. It uses the Windows unlimited
process executor and a test output publisher.
"""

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


def pe_export_module_name(path: Path) -> str:
    """Read the PE export directory's DLL name, not just exported symbols."""
    data = path.read_bytes()
    try:
        u16 = lambda offset: struct.unpack_from("<H", data, offset)[0]
        u32 = lambda offset: struct.unpack_from("<I", data, offset)[0]
        pe = u32(0x3c)
        if data[:2] != b"MZ" or data[pe:pe + 4] != b"PE\0\0" or u16(pe + 24) != 0x20b:
            raise ValueError("not a PE32+ image")
        sections = u16(pe + 6)
        optional_size = u16(pe + 20)
        section_table = pe + 24 + optional_size
        export_rva = u32(pe + 24 + 112)

        def file_offset(rva: int) -> int:
            for index in range(sections):
                entry = section_table + index * 40
                virtual_size, virtual_address, raw_size, raw_offset = struct.unpack_from("<IIII", data, entry + 8)
                delta = rva - virtual_address
                if 0 <= delta < min(virtual_size, raw_size):
                    return raw_offset + delta
            raise ValueError("unmapped export RVA")

        if not export_rva:
            raise ValueError("missing export directory")
        name_offset = file_offset(u32(file_offset(export_rva) + 12))
        end = data.index(b"\0", name_offset)
        return data[name_offset:end].decode("ascii")
    except (ValueError, UnicodeDecodeError, struct.error) as error:
        raise ToolError(f"Invalid PE export directory in {path}: {error}") from error


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--linker", required=True)
    parser.add_argument("--readobj", required=True)
    args = parser.parse_args()
    try:
        if os.name != "nt" or platform.machine().lower() not in ("amd64", "x86_64"):
            raise ToolError("This probe requires a Windows AMD64 host.")
        config = load_config()
        reference = reference_executable(config)
        linker, readobj = executable(args.linker), executable(args.readobj)
        root = ROOT / "artifacts/link-adapter-probe" / uuid.uuid4().hex / "directory with spaces"
        root.mkdir(parents=True, exist_ok=False)
        report_path = root / "result.json"
        env = os.environ.copy()
        env.update(config["environment"])
        timeout = config["timeouts"]["compile_seconds"]
        fixtures = {name: ROOT / "tests/native" / (name + config["source_suffix"]) for name in ("link_adapter_probe", "coff_probe", "checked_return_probe")}
        caller = ROOT / "tests/native/call_i32.py"
        report = {
            "purpose": "injected COFF linker adapter with the Windows unlimited process executor and a test output publisher",
            "target": {"architecture": "amd64", "operating_system": "windows", "abi": "msvc", "object_format": "coff", "pointer_bits": 64, "byte_order": "little"},
            "environment_overrides": config["environment"],
            "environment_sha256": hashlib.sha256(repr(sorted(env.items())).encode("utf-8")).hexdigest(),
            "fixtures": {name: {"path": str(path), "sha256": digest(path)} for name, path in fixtures.items()},
            "caller": {"path": str(caller), "sha256": digest(caller), "python": sys.executable, "python_sha256": digest(Path(sys.executable)), "python_version": sys.version},
            "builds": {},
        }
        for name, tool, version_args in (("reference", reference, config["reference"]["version_arguments"]), ("linker", linker, ["--version"]), ("readobj", readobj, ["--version"])):
            report[name] = {"path": str(tool), "sha256": digest(tool), "version": capture([str(tool)] + version_args, cwd=root, env=env, timeout=timeout)}
        write_json(report_path, report)
        for name in ("reference", "linker", "readobj"):
            version = report[name]["version"]
            if version["error"] or version["exit_code"] != 0 or not (stream(version, "stdout").strip() or stream(version, "stderr").strip()):
                raise ToolError(f"Cannot determine the {name} version; inspect {report_path}.")
        drivers = {}
        for name, fixture in fixtures.items():
            driver = root / (name + ".exe")
            flags = ["-file", f"-collection:seam={ROOT / 'src'}", "-vet", "-strict-style", "-warnings-as-errors"]
            record = capture([str(reference)] + command(config["reference"]["build_arguments"], source=fixture, output=driver, flags=flags), cwd=root, env=env, timeout=timeout)
            report["builds"][name] = record
            write_json(report_path, report)
            if record["error"] or record["exit_code"] != 0 or not driver.is_file():
                raise ToolError(f"A link test driver failed to build; inspect {report_path}.")
            drivers[name] = driver
            report["builds"][name + "_sha256"] = digest(driver)
        exe_case = root / "executable"
        exe_case.mkdir()
        obj, output, workspace = exe_case / "input.obj", exe_case / "program.exe", exe_case / "private workspace"
        expected = exe_case / "reference.exe"
        exe = {"value": 42}
        report["executable"] = exe
        exe["produce"] = capture([str(drivers["coff_probe"]), "42", "entry", str(obj), "entry", "ir"], cwd=exe_case, env=env, timeout=timeout)
        write_json(report_path, report)
        if exe["produce"]["error"] or exe["produce"]["exit_code"] != 0 or stream(exe["produce"], "stdout") != b"entry\nentry" or stream(exe["produce"], "stderr") or not obj.is_file():
            raise ToolError(f"The executable object failed; inspect {report_path}.")
        exe["object_sha256"] = digest(obj)
        output.write_bytes(b"old sentinel")
        exe["link"] = capture([str(drivers["link_adapter_probe"]), str(linker), str(output), str(workspace), str(obj), "entry", "exe"], cwd=exe_case, env=env, timeout=timeout)
        write_json(report_path, report)
        if exe["link"]["error"] or exe["link"]["exit_code"] != 0 or not output.is_file() or workspace.exists():
            raise ToolError(f"The executable link failed or left its workspace; inspect {report_path}.")
        ref_source = exe_case / "reference"
        ref_source.mkdir()
        (ref_source / ("main" + config["source_suffix"])).write_text('package main\nimport "core:os"\nmain :: proc() { os.exit(42) }\n', encoding="utf-8", newline="\n")
        exe["reference_build"] = capture([str(reference)] + command(config["reference"]["build_arguments"], source=ref_source, output=expected, flags=[]), cwd=ref_source, env=env, timeout=timeout)
        write_json(report_path, report)
        if exe["reference_build"]["error"] or exe["reference_build"]["exit_code"] != 0 or not expected.is_file():
            raise ToolError(f"The reference executable failed to build; inspect {report_path}.")
        exe["run"] = capture([str(output)], cwd=exe_case, env=env, timeout=config["timeouts"]["run_seconds"])
        exe["reference_run"] = capture([str(expected)], cwd=exe_case, env=env, timeout=config["timeouts"]["run_seconds"])
        write_json(report_path, report)
        actual, baseline = exe["run"], exe["reference_run"]
        if actual["error"] or baseline["error"] or actual["exit_code"] != 42 or baseline["exit_code"] != 42 or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr"):
            raise ToolError(f"The linked executable differs; inspect {report_path}.")
        print("PASS adapter executable exit 42")
        dll_case = root / "library"
        dll_case.mkdir()
        source = dll_case / "source"
        source.mkdir()
        source_file = source / ("main" + config["source_suffix"])
        source_file.write_text('package main\n@(export)\nreturn_value :: proc "c"() -> i32 { return -7 %% 3 }\n', encoding="utf-8", newline="\n")
        reference_output = dll_case / "reference output"
        reference_output.mkdir()
        obj, output, expected, workspace = dll_case / "input.obj", dll_case / "output name.dll", reference_output / "output name.dll", dll_case / "private workspace"
        lib = {"source_sha256": digest(source_file)}
        report["library"] = lib
        lib["produce"] = capture([str(drivers["checked_return_probe"]), str(source_file), "return_value", str(obj)], cwd=dll_case, env=env, timeout=timeout)
        write_json(report_path, report)
        if lib["produce"]["error"] or lib["produce"]["exit_code"] != 0 or not obj.is_file():
            raise ToolError(f"The checked function object failed; inspect {report_path}.")
        lib["object_sha256"] = digest(obj)
        lib["link"] = capture([str(drivers["link_adapter_probe"]), str(linker), str(output), str(workspace), str(obj), "return_value", "dll"], cwd=dll_case, env=env, timeout=timeout)
        write_json(report_path, report)
        if lib["link"]["error"] or lib["link"]["exit_code"] != 0 or not output.is_file() or workspace.exists():
            raise ToolError(f"The library link failed or left its workspace; inspect {report_path}.")
        lib["reference_build"] = capture([str(reference)] + command(config["reference"]["build_arguments"], source=source, output=expected, flags=["-build-mode:dll"]), cwd=source, env=env, timeout=timeout)
        write_json(report_path, report)
        if lib["reference_build"]["error"] or lib["reference_build"]["exit_code"] != 0 or not expected.is_file():
            raise ToolError(f"The reference library failed to build; inspect {report_path}.")
        lib["export_module_name"] = pe_export_module_name(output)
        lib["reference_export_module_name"] = pe_export_module_name(expected)
        write_json(report_path, report)
        if lib["export_module_name"] != output.name or lib["export_module_name"] != lib["reference_export_module_name"]:
            raise ToolError(f"The library export module name differs; inspect {report_path}.")
        for key, path in (("exports", output), ("reference_exports", expected)):
            lib[key] = capture([str(readobj), "--coff-exports", str(path)], cwd=dll_case, env=env, timeout=timeout)
            write_json(report_path, report)
            if lib[key]["error"] or lib[key]["exit_code"] != 0:
                raise ToolError(f"The export inspection failed; inspect {report_path}.")
        names = lambda result: [line.strip() for line in stream(result, "stdout").splitlines() if line.strip().startswith(b"Name: ")]
        if names(lib["exports"]) != [b"Name: return_value"] or names(lib["exports"]) != names(lib["reference_exports"]):
            raise ToolError(f"The library exports differ; inspect {report_path}.")
        for key, path in (("call", output), ("reference_call", expected)):
            lib[key] = capture([sys.executable, str(caller), str(path), "return_value"], cwd=dll_case, env=env, timeout=config["timeouts"]["run_seconds"])
            write_json(report_path, report)
        actual, baseline = lib["call"], lib["reference_call"]
        if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != b"2\n" or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stderr"):
            raise ToolError(f"The library call differs; inspect {report_path}.")
        print("PASS adapter checked-source DLL return 2")
        failure = root / "link failure"
        failure.mkdir()
        destination, workspace = failure / "program.exe", failure / "private workspace"
        sentinel = b"existing destination\x00preserved"
        destination.write_bytes(sentinel)
        failed = {"destination_before_sha256": digest(destination)}
        report["failure"] = failed
        failed["link"] = capture([str(drivers["link_adapter_probe"]), str(linker), str(destination), str(workspace), str(exe_case / "input.obj"), "missing_entry", "exe"], cwd=failure, env=env, timeout=timeout)
        failed["destination_after_sha256"] = digest(destination)
        failed["workspace_exists"] = workspace.exists()
        direct_output = failure / "direct.exe"
        failed["direct_link"] = capture([str(linker), "/nologo", "/machine:x64", "/nodefaultlib", f"/out:{direct_output}", "/subsystem:console", "/entry:missing_entry", str(exe_case / "input.obj")], cwd=failure, env=env, timeout=timeout)
        write_json(report_path, report)
        adapter, direct = failed["link"], failed["direct_link"]
        if adapter["error"] or direct["error"] or adapter["exit_code"] != 10 or direct["exit_code"] != 1 or b"undefined symbol: missing_entry" not in stream(direct, "stderr") or any(stream(adapter, channel) != stream(direct, channel) for channel in ("stdout", "stderr")) or destination.read_bytes() != sentinel or workspace.exists() or direct_output.exists():
            raise ToolError(f"The linker failure was not preserved atomically; inspect {report_path}.")
        print("PASS failed link preserves destination and raw diagnostics")
        launch = root / "launch failure"
        launch.mkdir()
        destination, workspace = launch / "program.exe", launch / "private workspace"
        destination.write_bytes(sentinel)
        failed_launch = {"destination_before_sha256": digest(destination)}
        report["launch_failure"] = failed_launch
        failed_launch["link"] = capture([str(drivers["link_adapter_probe"]), str(launch / "missing-linker.exe"), str(destination), str(workspace), str(exe_case / "input.obj"), "entry", "exe"], cwd=launch, env=env, timeout=timeout)
        failed_launch["destination_after_sha256"] = digest(destination)
        failed_launch["workspace_exists"] = workspace.exists()
        write_json(report_path, report)
        if failed_launch["link"]["error"] or failed_launch["link"]["exit_code"] != 15 or stream(failed_launch["link"], "stdout") or stream(failed_launch["link"], "stderr") or destination.read_bytes() != sentinel or workspace.exists():
            raise ToolError(f"The launch failure was not preserved atomically; inspect {report_path}.")
        print("PASS launch failure remains distinct and preserves destination")
        print(f"Report: {report_path}")
        return 0
    except (OSError, ToolError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
