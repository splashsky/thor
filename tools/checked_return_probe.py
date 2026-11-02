"""Compare a checked source function fragment with a reference DLL function.

The test driver runs Thor's frontend, retained semantic handoff, lowering,
direct code generation and COFF writer. Linking and reference builds occur only
in this external test harness. The driver does not build a complete program.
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
    parser.add_argument("--linker", required=True)
    parser.add_argument("--readobj", required=True)
    parser.add_argument("--objdump", required=True)
    args = parser.parse_args()
    try:
        if os.name != "nt" or platform.machine().lower() not in ("amd64", "x86_64"):
            raise ToolError("This probe requires a Windows AMD64 host.")
        config = load_config()
        reference = reference_executable(config)
        linker, readobj, objdump = (executable(value) for value in (args.linker, args.readobj, args.objdump))
        fixture = ROOT / "tests/native" / ("checked_return_probe" + config["source_suffix"])
        caller = ROOT / "tests/native/call_i32.py"
        root = ROOT / "artifacts/checked-return-probe" / uuid.uuid4().hex
        root.mkdir(parents=True, exist_ok=False)
        report_path = root / "result.json"
        env = os.environ.copy()
        env.update(config["environment"])
        timeout = config["timeouts"]["compile_seconds"]
        report = {
            "purpose": "checked source function fragment through semantic, IR, direct codegen and COFF; not a complete compiler build",
            "target": {"architecture": "amd64", "operating_system": "windows", "abi": "msvc", "object_format": "coff", "pointer_bits": 64, "byte_order": "little"},
            "environment_overrides": config["environment"],
            "fixture": {"path": str(fixture), "sha256": digest(fixture)},
            "caller": {"path": str(caller), "sha256": digest(caller), "python": sys.executable, "python_sha256": digest(Path(sys.executable)), "python_version": sys.version},
            "cases": [],
        }
        for name, tool, version_args in (("reference", reference, config["reference"]["version_arguments"]), ("linker", linker, ["--version"]), ("readobj", readobj, ["--version"]), ("objdump", objdump, ["--version"])):
            report[name] = {"path": str(tool), "sha256": digest(tool), "version": capture([str(tool)] + version_args, cwd=root, env=env, timeout=timeout)}
        write_json(report_path, report)
        for name in ("reference", "linker", "readobj", "objdump"):
            version = report[name]["version"]
            if version["error"] or version["exit_code"] != 0 or not (stream(version, "stdout").strip() or stream(version, "stderr").strip()):
                raise ToolError(f"Cannot determine the {name} version; inspect {report_path}.")
        driver = root / "checked-return-probe.exe"
        flags = ["-file", f"-collection:seam={ROOT / 'src'}", "-vet", "-strict-style", "-warnings-as-errors"]
        report["driver_build"] = capture([str(reference)] + command(config["reference"]["build_arguments"], source=fixture, output=driver, flags=flags), cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["driver_build"]["error"] or report["driver_build"]["exit_code"] != 0 or not driver.is_file():
            raise ToolError(f"The checked-return test driver failed to build; inspect {report_path}.")
        report["driver_sha256"] = digest(driver)
        examples = [
            ("zero", "0", 0),
            ("negative", "-42", -42),
            ("folded", "1 + 2 * 3", 7),
            ("grouped", "(9 - 3) * 5", 30),
            ("minimum", "-2147483648", -2147483648),
            ("maximum", "2147483647", 2147483647),
            ("rune_plain", "'A'", 65),
            ("rune_escape", "'\\n'", 10),
            ("rune_unicode", "'" + chr(0x1f98a) + "'", 129418),
            ("rune_binary", "'a' + 1", 98),
            ("rune_unary", "-('A')", -65),
            ("modulo_positive", "7 %% 3", 1),
            ("modulo_negative_dividend", "-7 %% 3", 2),
            ("modulo_negative_divisor", "7 %% -3", -2),
            ("modulo_negative_both", "-7 %% -3", -1),
            ("negative_shift_past_width", "-1 >> 4", -1),
            ("negative_shift_at_width", "-8 >> 4", -1),
            ("negative_shift_nondivisible", "-9 >> 3", -2),
        ]
        for label, expression, value in examples:
            case_dir = root / label
            case_dir.mkdir()
            source = case_dir / "source"
            source.mkdir()
            path = source / ("main" + config["source_suffix"])
            path.write_text(f'package main\n@(export)\nreturn_value :: proc "c"() -> i32 {{ return {expression} }}\n', encoding="utf-8", newline="\n")
            obj, repeat = case_dir / "output.obj", case_dir / "repeat.obj"
            output, expected = case_dir / "output.dll", case_dir / "reference.dll"
            case = {"id": label, "expression": expression, "value": value, "source_sha256": digest(path)}
            report["cases"].append(case)
            for key, destination in (("produce", obj), ("produce_repeat", repeat)):
                case[key] = capture([str(driver), str(path), "return_value", str(destination)], cwd=case_dir, env=env, timeout=timeout)
                write_json(report_path, report)
                if case[key]["error"] or case[key]["exit_code"] != 0 or stream(case[key], "stdout") or stream(case[key], "stderr") or not destination.is_file():
                    raise ToolError(f"The checked source fragment failed; inspect {report_path}.")
            case["object_sha256"], case["repeat_sha256"] = digest(obj), digest(repeat)
            if obj.read_bytes() != repeat.read_bytes():
                raise ToolError(f"The generated object is nondeterministic; inspect {report_path}.")
            case["disassemble"] = capture([str(objdump), "-d", str(obj)], cwd=case_dir, env=env, timeout=timeout)
            assembly = stream(case["disassemble"], "stdout")
            write_json(report_path, report)
            if case["disassemble"]["error"] or case["disassemble"]["exit_code"] != 0 or b"movl" not in assembly or f"${value & 0xffffffff:#x}".encode() not in assembly or b"%eax" not in assembly or b"retq" not in assembly:
                raise ToolError(f"The fragment disassembly differs; inspect {report_path}.")
            case["link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:return_value", f"/out:{output}", str(obj)], cwd=case_dir, env=env, timeout=timeout)
            write_json(report_path, report)
            if case["link"]["error"] or case["link"]["exit_code"] != 0 or not output.is_file():
                raise ToolError(f"The checked fragment failed to link; inspect {report_path}.")
            case["reference_build"] = capture([str(reference)] + command(config["reference"]["build_arguments"], source=source, output=expected, flags=["-build-mode:dll"]), cwd=source, env=env, timeout=timeout)
            write_json(report_path, report)
            if case["reference_build"]["error"] or case["reference_build"]["exit_code"] != 0 or not expected.is_file():
                raise ToolError(f"The reference DLL failed to build; inspect {report_path}.")
            for key, dll in (("exports", output), ("reference_exports", expected)):
                case[key] = capture([str(readobj), "--coff-exports", str(dll)], cwd=case_dir, env=env, timeout=timeout)
                write_json(report_path, report)
                if case[key]["error"] or case[key]["exit_code"] != 0:
                    raise ToolError(f"The export inspection failed; inspect {report_path}.")
            names = lambda result: [line.strip() for line in stream(result, "stdout").splitlines() if line.strip().startswith(b"Name: ")]
            if names(case["exports"]) != [b"Name: return_value"] or names(case["exports"]) != names(case["reference_exports"]):
                raise ToolError(f"The export names differ; inspect {report_path}.")
            for key, dll in (("call", output), ("reference_call", expected)):
                case[key] = capture([sys.executable, str(caller), str(dll), "return_value"], cwd=case_dir, env=env, timeout=config["timeouts"]["run_seconds"])
                write_json(report_path, report)
            actual, baseline = case["call"], case["reference_call"]
            if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != f"{value}\n".encode() or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stderr"):
                raise ToolError(f"The checked function result differs; inspect {report_path}.")
            print(f"PASS checked source return {label} = {value}")
        report["refusals"] = []
        for label, declarations, body in (
            ("extra_statements", "", "x := 7; _ = x; return 7"),
            ("conversion_call", "", "return i32(7)"),
            ("runtime_call", 'helper :: proc "c"() -> i32 { return 7 }\n', "return helper()"),
            ("global_write", "counter: i32\n", "counter = 1; return 7"),
        ):
            case_dir = root / label
            case_dir.mkdir()
            source = case_dir / "source"
            source.mkdir()
            path = source / ("main" + config["source_suffix"])
            path.write_text(f'package main\n{declarations}@(export)\nreturn_value :: proc "c"() -> i32 {{ {body} }}\n', encoding="utf-8", newline="\n")
            obj, expected = case_dir / "output.obj", case_dir / "reference.dll"
            case = {"id": label, "source_sha256": digest(path)}
            report["refusals"].append(case)
            case["reference_build"] = capture([str(reference)] + command(config["reference"]["build_arguments"], source=source, output=expected, flags=["-build-mode:dll"]), cwd=source, env=env, timeout=timeout)
            case["produce"] = capture([str(driver), str(path), "return_value", str(obj)], cwd=case_dir, env=env, timeout=timeout)
            write_json(report_path, report)
            if case["reference_build"]["error"] or case["reference_build"]["exit_code"] != 0 or not expected.is_file() or case["produce"]["error"] or case["produce"]["exit_code"] != 3 or stream(case["produce"], "stdout") or stream(case["produce"], "stderr") or obj.exists():
                raise ToolError(f"The unsupported fragment did not fail closed; inspect {report_path}.")
            print(f"PASS fail-closed fragment {label}")
        print(f"Report: {report_path}")
        return 0
    except (OSError, ToolError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
