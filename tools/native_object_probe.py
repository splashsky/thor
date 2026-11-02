"""Exercise the machine-to-COFF seam and link its output as a native test.

This compiles only the test driver and reference comparison programs. The driver
either supplies fixed instruction bytes or asks the backend to emit a constructed
IR return. Neither path compiles user source or calls an assembler.
"""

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
    parser.add_argument("--linker", required=True, help="Path to the Windows COFF linker")
    parser.add_argument("--readobj", required=True, help="Path to an independent object inspector")
    parser.add_argument("--producer", choices=("fixed", "ir"), default="fixed")
    parser.add_argument("--objdump", help="Path to an independent disassembler (required for IR)")
    args = parser.parse_args()
    try:
        if os.name != "nt" or platform.machine().lower() not in ("amd64", "x86_64"):
            raise ToolError("This probe requires a Windows AMD64 host to execute its output.")
        config = load_config()
        reference = reference_executable(config)
        linker = executable(args.linker)
        readobj = executable(args.readobj)
        if args.producer == "ir" and not args.objdump:
            raise ToolError("The IR probe requires an independent disassembler via --objdump.")
        objdump = executable(args.objdump) if args.objdump else None
        fixture = ROOT / "tests/native" / ("coff_probe" + config["source_suffix"])
        if not fixture.is_file():
            raise ToolError(f"Cannot find the object probe source: {fixture}")
        root = ROOT / "artifacts/native-object-probe" / uuid.uuid4().hex
        root.mkdir(parents=True, exist_ok=False)
        report_path = root / "result.json"
        env = os.environ.copy()
        env.update(config["environment"])
        timeout = config["timeouts"]["compile_seconds"]
        report = {
            "purpose": f"{args.producer} machine-to-COFF test; not source-compiler output",
            "target": {"architecture": "amd64", "operating_system": "windows", "abi": "msvc", "object_format": "coff", "pointer_bits": 64, "byte_order": "little"},
            "environment_overrides": config["environment"],
            "reference": {"path": str(reference), "sha256": digest(reference), "version": capture([str(reference)] + config["reference"]["version_arguments"], cwd=root, env=env, timeout=timeout)},
            "linker": {"path": str(linker), "sha256": digest(linker), "version": capture([str(linker), "--version"], cwd=root, env=env, timeout=timeout)},
            "readobj": {"path": str(readobj), "sha256": digest(readobj), "version": capture([str(readobj), "--version"], cwd=root, env=env, timeout=timeout)},
            "fixture": {"path": str(fixture), "sha256": digest(fixture)},
            "cases": [],
        }
        if args.producer == "ir":
            call_fixture = ROOT / "tests/native/call_i32.py"
            report["call_fixture"] = {"path": str(call_fixture), "sha256": digest(call_fixture), "python": sys.executable, "python_sha256": digest(Path(sys.executable)), "python_version": sys.version}
            report["calls"] = []
        if objdump:
            report["objdump"] = {"path": str(objdump), "sha256": digest(objdump), "version": capture([str(objdump), "--version"], cwd=root, env=env, timeout=timeout)}
        write_json(report_path, report)
        for name in ("reference", "linker", "readobj") + (("objdump",) if objdump else ()):
            version = report[name]["version"]
            if version["error"] or version["exit_code"] != 0 or not (stream(version, "stdout").strip() or stream(version, "stderr").strip()):
                raise ToolError(f"Cannot determine the {name} version; inspect {report_path}.")
        driver = root / "object-probe.exe"
        flags = ["-file", f"-collection:seam={ROOT / 'src'}", "-vet", "-strict-style", "-warnings-as-errors"]
        build = capture([str(reference)] + command(config["reference"]["build_arguments"], source=fixture, output=driver, flags=flags), cwd=root, env=env, timeout=timeout)
        report["probe_build"] = build
        write_json(report_path, report)
        if build["error"] or build["exit_code"] != 0 or not driver.is_file():
            raise ToolError(f"The native object test driver failed to build; inspect {report_path}.")
        report["probe_sha256"] = digest(driver)
        for value, name, reason in ((0, "entry", "entry"), (1, "entry", "entry"), (42, "long_entry_symbol", "entry"), (255, "entry", "entry"), (17, "exported", "export"), (42, "long_export_symbol", "export")):
            case_dir = root / f"case-{value}-{reason}"
            case_dir.mkdir()
            obj, obj_repeat = case_dir / "output.obj", case_dir / "repeat.obj"
            output, expected = case_dir / "output.exe", case_dir / "reference.exe"
            case = {"value": value, "symbol": name, "root": reason}
            report["cases"].append(case)
            for key, path in (("produce", obj), ("produce_repeat", obj_repeat)):
                case[key] = capture([str(driver), str(value), name, str(path), reason, args.producer], cwd=case_dir, env=env, timeout=timeout)
                write_json(report_path, report)
                if case[key]["error"] or case[key]["exit_code"] != 0 or not path.is_file():
                    raise ToolError(f"The object test driver failed; inspect {report_path}.")
                if stream(case[key], "stdout") != (reason + "\n" + name).encode() or stream(case[key], "stderr"):
                    raise ToolError(f"The object test driver lost root metadata; inspect {report_path}.")
            retained_reason, retained_name = stream(case["produce"], "stdout").decode("utf-8").split("\n")
            case["object_sha256"] = digest(obj)
            case["repeat_sha256"] = digest(obj_repeat)
            if obj.read_bytes() != obj_repeat.read_bytes():
                raise ToolError(f"The object writer produced nondeterministic bytes; inspect {report_path}.")
            case["inspect"] = capture([str(readobj), "--file-headers", "--sections", "--symbols", str(obj)], cwd=case_dir, env=env, timeout=timeout)
            inspection = stream(case["inspect"], "stdout")
            if case["inspect"]["error"] or case["inspect"]["exit_code"] != 0 or b"COFF-x86-64" not in inspection or b".text" not in inspection or name.encode() not in inspection:
                write_json(report_path, report)
                raise ToolError(f"The object inspector rejected the output; inspect {report_path}.")
            if objdump:
                case["disassemble"] = capture([str(objdump), "-d", str(obj)], cwd=case_dir, env=env, timeout=timeout)
                assembly = stream(case["disassemble"], "stdout")
                write_json(report_path, report)
                if case["disassemble"]["error"] or case["disassemble"]["exit_code"] != 0 or b"movl" not in assembly or f"${value:#x}".encode() not in assembly or b"%eax" not in assembly or b"retq" not in assembly:
                    raise ToolError(f"The disassembler rejected the emitted instructions; inspect {report_path}.")
            link_args = [str(linker), "/nologo", "/machine:x64", "/subsystem:console", f"/entry:{retained_name}", "/nodefaultlib", f"/out:{output}", str(obj)]
            if retained_reason == "export":
                link_args.append(f"/export:{retained_name}")
            case["link"] = capture(link_args, cwd=case_dir, env=env, timeout=timeout)
            if case["link"]["error"] or case["link"]["exit_code"] != 0 or not output.is_file():
                write_json(report_path, report)
                raise ToolError(f"The object linker failed; inspect {report_path}.")
            source = case_dir / "reference"
            source.mkdir()
            export_source = f'@(export)\n{name} :: proc "c"() -> i32 {{ return {value} }}\n' if reason == "export" else ""
            (source / ("main" + config["source_suffix"])).write_text(f'package main\nimport "core:os"\n{export_source}main :: proc() {{ os.exit({value}) }}\n', encoding="utf-8", newline="\n")
            case["reference_build"] = capture([str(reference)] + command(config["reference"]["build_arguments"], source=source, output=expected, flags=[]), cwd=source, env=env, timeout=timeout)
            if case["reference_build"]["error"] or case["reference_build"]["exit_code"] != 0 or not expected.is_file():
                write_json(report_path, report)
                raise ToolError(f"The reference comparison program failed to build; inspect {report_path}.")
            if reason == "export":
                for key, path in (("exports", output), ("reference_exports", expected)):
                    case[key] = capture([str(readobj), "--coff-exports", str(path)], cwd=case_dir, env=env, timeout=timeout)
                    write_json(report_path, report)
                    if case[key]["error"] or case[key]["exit_code"] != 0:
                        raise ToolError(f"The PE export inspector failed; inspect {report_path}.")
                names = lambda result: [line.strip() for line in stream(result, "stdout").splitlines() if line.strip().startswith(b"Name: ")]
                if names(case["exports"]) != [b"Name: " + name.encode()] or names(case["exports"]) != names(case["reference_exports"]):
                    raise ToolError(f"The PE exports differ from the reference; inspect {report_path}.")
            case["run"] = capture([str(output)], cwd=case_dir, env=env, timeout=config["timeouts"]["run_seconds"])
            case["reference_run"] = capture([str(expected)], cwd=case_dir, env=env, timeout=config["timeouts"]["run_seconds"])
            write_json(report_path, report)
            actual, baseline = case["run"], case["reference_run"]
            if actual["error"] or baseline["error"] or actual["exit_code"] != value or baseline["exit_code"] != value or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr"):
                raise ToolError(f"The linked test output differs from the reference; inspect {report_path}.")
            print(f"PASS object/link/run exit {value}, {reason} symbol {name}")
        if args.producer == "ir":
            for value in (-2147483648, -1, 0, 0x12345678, 2147483647):
                case_dir = root / f"call-{value}"
                case_dir.mkdir()
                obj, output, expected = case_dir / "output.obj", case_dir / "output.dll", case_dir / "reference.dll"
                name = "return_value"
                case = {"value": value, "symbol": name}
                report["calls"].append(case)
                case["produce"] = capture([str(driver), str(value), name, str(obj), "export", "ir"], cwd=case_dir, env=env, timeout=timeout)
                write_json(report_path, report)
                if case["produce"]["error"] or case["produce"]["exit_code"] != 0 or not obj.is_file() or stream(case["produce"], "stdout") != ("export\n" + name).encode() or stream(case["produce"], "stderr"):
                    raise ToolError(f"The IR call object failed; inspect {report_path}.")
                case["object_sha256"] = digest(obj)
                case["disassemble"] = capture([str(objdump), "-d", str(obj)], cwd=case_dir, env=env, timeout=timeout)
                assembly = stream(case["disassemble"], "stdout")
                write_json(report_path, report)
                if case["disassemble"]["error"] or case["disassemble"]["exit_code"] != 0 or b"movl" not in assembly or f"${value & 0xffffffff:#x}".encode() not in assembly or b"%eax" not in assembly or b"retq" not in assembly:
                    raise ToolError(f"The disassembler rejected the call instructions; inspect {report_path}.")
                case["link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", f"/export:{name}", f"/out:{output}", str(obj)], cwd=case_dir, env=env, timeout=timeout)
                write_json(report_path, report)
                if case["link"]["error"] or case["link"]["exit_code"] != 0 or not output.is_file():
                    raise ToolError(f"The call test DLL failed to link; inspect {report_path}.")
                source = case_dir / "reference"
                source.mkdir()
                (source / ("main" + config["source_suffix"])).write_text(f'package main\n@(export)\n{name} :: proc "c"() -> i32 {{ return {value} }}\n', encoding="utf-8", newline="\n")
                case["reference_build"] = capture([str(reference)] + command(config["reference"]["build_arguments"], source=source, output=expected, flags=["-build-mode:dll"]), cwd=source, env=env, timeout=timeout)
                write_json(report_path, report)
                if case["reference_build"]["error"] or case["reference_build"]["exit_code"] != 0 or not expected.is_file():
                    raise ToolError(f"The reference call test DLL failed to build; inspect {report_path}.")
                for key, path in (("call", output), ("reference_call", expected)):
                    case[key] = capture([sys.executable, str(call_fixture), str(path), name], cwd=case_dir, env=env, timeout=config["timeouts"]["run_seconds"])
                    write_json(report_path, report)
                actual, baseline = case["call"], case["reference_call"]
                if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != f"{value}\n".encode() or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stderr"):
                    raise ToolError(f"The C ABI call differs from the reference; inspect {report_path}.")
                print(f"PASS i32 C ABI return {value}")
        print(f"Report: {report_path}")
        return 0
    except (OSError, ToolError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
