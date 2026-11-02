"""Exercise checked call-graph object emission against a reference DLL."""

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
        adapter_fixture = ROOT / "tests/native" / ("link_adapter_probe" + cfg["source_suffix"])
        caller = ROOT / "tests/native/call_i32.py"
        void_caller = ROOT / "tests/native/call_void.py"
        unwind = ROOT / "tests/native/inspect_win64_unwind.py"
        stateful_fixture = ROOT / "tests/native" / ("stateful_callee" + cfg["source_suffix"])
        stateful_caller = ROOT / "tests/native/call_i32_last_error.py"
        root = ROOT / "artifacts/fragment-graph-probe" / uuid.uuid4().hex / "directory with spaces"
        root.mkdir(parents=True, exist_ok=False)
        report_path = root / "result.json"
        env = os.environ.copy()
        env.update(cfg["environment"])
        timeout = cfg["timeouts"]["compile_seconds"]
        report = {"purpose": "checked fragment reachability and injected linker; not a complete compiler build", "target": {"architecture": "amd64", "operating_system": "windows", "abi": "msvc", "object_format": "coff", "pointer_bits": 64, "byte_order": "little"}, "environment_overrides": cfg["environment"], "environment_sha256": hashlib.sha256(repr(sorted(env.items())).encode("utf-8")).hexdigest(), "fixture": {"path": str(fixture), "sha256": digest(fixture)}, "adapter_fixture": {"path": str(adapter_fixture), "sha256": digest(adapter_fixture)}, "caller": {"path": str(caller), "sha256": digest(caller), "python": sys.executable, "python_sha256": digest(Path(sys.executable)), "python_version": sys.version}, "void_caller": {"path": str(void_caller), "sha256": digest(void_caller)}, "unwind": {"path": str(unwind), "sha256": digest(unwind)}, "stateful_fixture": {"path": str(stateful_fixture), "sha256": digest(stateful_fixture)}, "stateful_caller": {"path": str(stateful_caller), "sha256": digest(stateful_caller)}}
        for name, tool, version_args in (("reference", reference, cfg["reference"]["version_arguments"]), ("linker", linker, ["--version"]), ("readobj", readobj, ["--version"])):
            report[name] = {"path": str(tool), "sha256": digest(tool), "version": capture([str(tool)] + version_args, cwd=root, env=env, timeout=timeout)}
            write_json(report_path, report)
            version = report[name]["version"]
            if version["error"] or version["exit_code"] != 0 or not (stream(version, "stdout").strip() or stream(version, "stderr").strip()):
                raise ToolError(f"Cannot determine {name} version; inspect {report_path}.")
        driver = root / "graph-probe.exe"
        flags = ["-file", f"-collection:seam={ROOT / 'src'}", "-vet", "-strict-style", "-warnings-as-errors"]
        report["build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=fixture, output=driver, flags=flags), cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["build"]["error"] or report["build"]["exit_code"] != 0 or not driver.is_file():
            raise ToolError(f"The graph test driver failed to build; inspect {report_path}.")
        report["driver_sha256"] = digest(driver)
        adapter = root / "link-adapter.exe"
        report["adapter_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=adapter_fixture, output=adapter, flags=flags), cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["adapter_build"]["error"] or report["adapter_build"]["exit_code"] != 0 or not adapter.is_file():
            raise ToolError(f"The linker adapter test driver failed to build; inspect {report_path}.")
        report["adapter_sha256"] = digest(adapter)
        source = root / "source"
        source.mkdir()
        path = source / ("main" + cfg["source_suffix"])
        path.write_text('package main\nh :: proc "c"() -> i32 { return 42 }\ng :: proc "c"() -> i32 { return h() }\ndead :: proc "c"() -> i32 { return 99 }\n@(export)\nreturn_value :: proc "c"() -> i32 { return g() }\n', encoding="utf-8", newline="\n")
        report["source_sha256"] = digest(path)
        outputs, repeat = root / "objects", root / "repeat"
        outputs.mkdir()
        repeat.mkdir()
        names = ["return_value", "g", "h", "dead"]
        for key, directory in (("produce", outputs), ("produce_repeat", repeat)):
            report[key] = capture([str(driver), str(path), "return_value", str(directory), "--graph"] + names, cwd=root, env=env, timeout=timeout)
            write_json(report_path, report)
            if report[key]["error"] or report[key]["exit_code"] != 0 or stream(report[key], "stdout") or stream(report[key], "stderr"):
                raise ToolError(f"Fragment graph emission failed; inspect {report_path}.")
            if sorted(p.name for p in directory.iterdir()) != ["g.obj", "h.obj", "return_value.obj"]:
                raise ToolError(f"The graph did not retain exactly the reachable definitions; inspect {report_path}.")
        report["objects"] = {name: digest(outputs / (name + ".obj")) for name in names[:-1]}
        if any((outputs / (name + ".obj")).read_bytes() != (repeat / (name + ".obj")).read_bytes() for name in names[:-1]):
            raise ToolError(f"Graph objects differ across repeated runs; inspect {report_path}.")
        fork_objects = root / "fork objects"
        fork_objects.mkdir()
        report["produce_fork"] = capture([str(driver), str(path), "return_value", str(fork_objects), "--graph", "--fork"] + names, cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["produce_fork"]["error"] or report["produce_fork"]["exit_code"] != 0 or stream(report["produce_fork"], "stdout") or stream(report["produce_fork"], "stderr") or sorted(p.name for p in fork_objects.iterdir()) != ["g.obj", "h.obj", "return_value.obj"]:
            raise ToolError(f"The forked graph did not retain exactly the reachable definitions; inspect {report_path}.")
        report["fork_objects"] = {name: digest(fork_objects / (name + ".obj")) for name in names[:-1]}
        if any((outputs / (name + ".obj")).read_bytes() != (fork_objects / (name + ".obj")).read_bytes() for name in names[:-1]):
            raise ToolError(f"The forked graph changed object bytes; inspect {report_path}.")
        for name, target in (("return_value", b"g"), ("g", b"h")):
            inspection = capture([str(readobj), "--relocations", str(outputs / (name + ".obj"))], cwd=root, env=env, timeout=timeout)
            report["relocations_" + name] = inspection
            write_json(report_path, report)
            if inspection["error"] or inspection["exit_code"] != 0 or b"IMAGE_REL_AMD64_REL32 " + target + b" " not in stream(inspection, "stdout"):
                raise ToolError(f"A graph edge is missing from the object; inspect {report_path}.")
        dll, expected = root / "output.dll", root / "reference.dll"
        report["link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:return_value", f"/out:{dll}"] + [str(outputs / (name + ".obj")) for name in names[:-1]], cwd=root, env=env, timeout=timeout)
        report["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=source, output=expected, flags=["-build-mode:dll"]), cwd=source, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["link"]["error"] or report["link"]["exit_code"] != 0 or not dll.is_file() or report["reference_build"]["error"] or report["reference_build"]["exit_code"] != 0 or not expected.is_file():
            raise ToolError(f"The graph or reference library failed to link; inspect {report_path}.")
        adapter_dll, workspace = root / "adapter.dll", root / "adapter workspace"
        sentinel = b"existing output\x00preserved"
        adapter_dll.write_bytes(sentinel)
        report["adapter_link"] = capture([str(adapter), str(linker), str(adapter_dll), str(workspace), str(outputs / "return_value.obj"), "return_value", "dll", str(outputs / "g.obj"), str(outputs / "h.obj")], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["adapter_link"]["error"] or report["adapter_link"]["exit_code"] != 0 or not adapter_dll.is_file() or adapter_dll.read_bytes() == sentinel or workspace.exists():
            raise ToolError(f"The injected linker could not publish the graph; inspect {report_path}.")
        failed_dll, failed_workspace = root / "failure.dll", root / "failed workspace"
        failed_dll.write_bytes(sentinel)
        report["adapter_failure"] = capture([str(adapter), str(linker), str(failed_dll), str(failed_workspace), str(outputs / "return_value.obj"), "return_value", "dll", str(outputs / "g.obj")], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["adapter_failure"]["error"] or report["adapter_failure"]["exit_code"] != 10 or b"undefined symbol: h" not in stream(report["adapter_failure"], "stderr") or failed_dll.read_bytes() != sentinel or failed_workspace.exists():
            raise ToolError(f"The injected linker failure was not atomic; inspect {report_path}.")
        entry_objects = root / "entry objects"
        entry_objects.mkdir()
        entry_source = root / "entry source"
        entry_source.mkdir()
        entry_path = entry_source / ("main" + cfg["source_suffix"])
        entry_path.write_text('package main\nh :: proc "c"() -> i32 { return 42 }\ng :: proc "c"() -> i32 { return h() }\ndead :: proc "c"() -> i32 { return 99 }\nreturn_value :: proc "c"() -> i32 { return g() }\n', encoding="utf-8", newline="\n")
        entry_reference_source = root / "entry reference source"
        entry_reference_source.mkdir()
        entry_reference_path = entry_reference_source / ("main" + cfg["source_suffix"])
        entry_reference_path.write_text('package main\nimport "core:os"\nh :: proc "c"() -> i32 { return 42 }\ng :: proc "c"() -> i32 { return h() }\nreturn_value :: proc "c"() -> i32 { return g() }\nmain :: proc() { os.exit(int(return_value())) }\n', encoding="utf-8", newline="\n")
        entry_exe, entry_expected = root / "entry.exe", root / "entry-reference.exe"
        entry_workspace = root / "entry workspace"
        entry = {"source_sha256": digest(entry_path), "reference_source_sha256": digest(entry_reference_path)}
        report["executable_call_chain"] = entry
        entry["produce"] = capture([str(driver), str(entry_path), "return_value", str(entry_objects), "--graph", "--entry:return_value", "g", "h", "dead"], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if entry["produce"]["error"] or entry["produce"]["exit_code"] != 0 or stream(entry["produce"], "stdout") or stream(entry["produce"], "stderr") or sorted(p.name for p in entry_objects.iterdir()) != ["g.obj", "h.obj", "return_value.obj"]:
            raise ToolError(f"The executable graph did not retain exactly the reachable definitions; inspect {report_path}.")
        entry["objects"] = {name: digest(entry_objects / (name + ".obj")) for name in names[:-1]}
        entry_exe.write_bytes(sentinel)
        entry["link"] = capture([str(adapter), str(linker), str(entry_exe), str(entry_workspace), str(entry_objects / "return_value.obj"), "return_value", "exe", str(entry_objects / "g.obj"), str(entry_objects / "h.obj")], cwd=root, env=env, timeout=timeout)
        entry["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=entry_reference_source, output=entry_expected, flags=[]), cwd=entry_reference_source, env=env, timeout=timeout)
        write_json(report_path, report)
        if entry["link"]["error"] or entry["link"]["exit_code"] != 0 or not entry_exe.is_file() or entry_exe.read_bytes() == sentinel or entry_workspace.exists() or entry["reference_build"]["error"] or entry["reference_build"]["exit_code"] != 0 or not entry_expected.is_file():
            raise ToolError(f"The executable call graph or reference failed to link; inspect {report_path}.")
        for key, program in (("run", entry_exe), ("reference_run", entry_expected)):
            entry[key] = capture([str(program)], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
        write_json(report_path, report)
        actual, baseline = entry["run"], entry["reference_run"]
        if actual["error"] or baseline["error"] or actual["exit_code"] != 42 or baseline["exit_code"] != 42 or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stdout") or stream(actual, "stderr"):
            raise ToolError(f"The executable call graph differs from the reference; inspect {report_path}.")
        for key, library in (("exports", dll), ("reference_exports", expected)):
            report[key] = capture([str(readobj), "--coff-exports", str(library)], cwd=root, env=env, timeout=timeout)
            write_json(report_path, report)
            if report[key]["error"] or report[key]["exit_code"] != 0:
                raise ToolError(f"Export inspection failed; inspect {report_path}.")
        names_from = lambda result: [line.strip() for line in stream(result, "stdout").splitlines() if line.strip().startswith(b"Name: ")]
        if names_from(report["exports"]) != [b"Name: return_value"] or names_from(report["exports"]) != names_from(report["reference_exports"]):
            raise ToolError(f"The graph exports differ; inspect {report_path}.")
        for key, library in (("call", dll), ("reference_call", expected)):
            report[key] = capture([sys.executable, str(caller), str(library), "return_value"], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
            write_json(report_path, report)
        actual, baseline = report["call"], report["reference_call"]
        if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != b"42\n" or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stderr"):
            raise ToolError(f"The emitted call chain differs; inspect {report_path}.")
        fork_dll = root / "fork.dll"
        report["fork_link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:return_value", f"/out:{fork_dll}"] + [str(fork_objects / (name + ".obj")) for name in names[:-1]], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["fork_link"]["error"] or report["fork_link"]["exit_code"] != 0 or not fork_dll.is_file():
            raise ToolError(f"The forked graph failed to link; inspect {report_path}.")
        report["fork_call"] = capture([sys.executable, str(caller), str(fork_dll), "return_value"], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
        write_json(report_path, report)
        if report["fork_call"]["error"] or report["fork_call"]["exit_code"] != 0 or stream(report["fork_call"], "stdout") != stream(baseline, "stdout") or stream(report["fork_call"], "stderr") != stream(baseline, "stderr"):
            raise ToolError(f"The forked graph result differs from the reference; inspect {report_path}.")
        report["adapter_call"] = capture([sys.executable, str(caller), str(adapter_dll), "return_value"], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
        write_json(report_path, report)
        if report["adapter_call"]["error"] or report["adapter_call"]["exit_code"] != 0 or stream(report["adapter_call"], "stdout") != stream(baseline, "stdout") or stream(report["adapter_call"], "stderr") != stream(baseline, "stderr"):
            raise ToolError(f"The injected-linker result differs; inspect {report_path}.")
        report["unwind_check"] = capture([sys.executable, str(unwind), str(dll), "return_value"], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
        write_json(report_path, report)
        if report["unwind_check"]["error"] or report["unwind_check"]["exit_code"] != 0 or stream(report["unwind_check"], "stdout") != b"win64 unwind restored caller\n" or stream(report["unwind_check"], "stderr"):
            raise ToolError(f"The call-chain entry could not unwind; inspect {report_path}.")
        multi_source = root / "multiple root source"
        multi_source.mkdir()
        multi_path = multi_source / ("main" + cfg["source_suffix"])
        multi_path.write_text('package main\nh :: proc "c"() -> i32 { return 42 }\n@(export)\ng :: proc "c"() -> i32 { return h() }\n@(export)\nother :: proc "c"() -> i32 { return h() }\ndead :: proc "c"() -> i32 { return 99 }\n@(export)\nreturn_value :: proc "c"() -> i32 { return g() }\n', encoding="utf-8", newline="\n")
        multi_objects = root / "multiple root objects"
        multi_objects.mkdir()
        multi_dll, multi_ref = root / "multiple.dll", root / "multiple-reference.dll"
        multi = {"source_sha256": digest(multi_path)}
        report["multiple_roots"] = multi
        multi["produce"] = capture([str(driver), str(multi_path), "return_value", str(multi_objects), "--graph", "return_value", "--root:g", "h", "--root:other", "dead"], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if multi["produce"]["error"] or multi["produce"]["exit_code"] != 0 or stream(multi["produce"], "stdout") or stream(multi["produce"], "stderr") or sorted(p.name for p in multi_objects.iterdir()) != ["g.obj", "h.obj", "other.obj", "return_value.obj"]:
            raise ToolError(f"Multiple roots or their shared dependency were not retained correctly; inspect {report_path}.")
        multi_names = ["return_value", "g", "other"]
        multi["objects"] = {name: digest(multi_objects / (name + ".obj")) for name in multi_names + ["h"]}
        multi["link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib"] + ["/export:" + name for name in multi_names] + [f"/out:{multi_dll}"] + [str(multi_objects / (name + ".obj")) for name in multi_names + ["h"]], cwd=root, env=env, timeout=timeout)
        multi["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=multi_source, output=multi_ref, flags=["-build-mode:dll"]), cwd=multi_source, env=env, timeout=timeout)
        write_json(report_path, report)
        if multi["link"]["error"] or multi["link"]["exit_code"] != 0 or not multi_dll.is_file() or multi["reference_build"]["error"] or multi["reference_build"]["exit_code"] != 0 or not multi_ref.is_file():
            raise ToolError(f"The multiple-root or reference library failed to link; inspect {report_path}.")
        for key, library in (("exports", multi_dll), ("reference_exports", multi_ref)):
            multi[key] = capture([str(readobj), "--coff-exports", str(library)], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        expected_names = sorted(b"Name: " + name.encode("ascii") for name in multi_names)
        if any(multi[key]["error"] or multi[key]["exit_code"] != 0 or sorted(names_from(multi[key])) != expected_names for key in ("exports", "reference_exports")):
            raise ToolError(f"Multiple exports differ; inspect {report_path}.")
        for name in multi_names:
            actual = capture([sys.executable, str(caller), str(multi_dll), name], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
            baseline = capture([sys.executable, str(caller), str(multi_ref), name], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
            multi["call_" + name], multi["reference_call_" + name] = actual, baseline
            write_json(report_path, report)
            if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != b"42\n" or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stderr"):
                raise ToolError(f"Multiple-root result differs for {name}; inspect {report_path}.")
        mixed_source = root / "mixed root source"
        mixed_source.mkdir()
        mixed_path = mixed_source / ("main" + cfg["source_suffix"])
        mixed_path.write_text('package main\nh :: proc "c"() -> i32 { return 42 }\ng :: proc "c"() -> i32 { return h() }\ndead :: proc "c"() -> i32 { return 99 }\ndead_void :: proc "c"() {}\n@(export)\nquiet :: proc "c"() {}\n@(export)\nreturn_value :: proc "c"() -> i32 { return g() }\n', encoding="utf-8", newline="\n")
        mixed_objects = root / "mixed root objects"
        mixed_objects.mkdir()
        mixed_dll, mixed_ref = root / "mixed.dll", root / "mixed-reference.dll"
        mixed = {"source_sha256": digest(mixed_path)}
        report["mixed_roots"] = mixed
        mixed["produce"] = capture([str(driver), str(mixed_path), "return_value", str(mixed_objects), "--graph", "--fork", "return_value", "g", "h", "dead", "--root:quiet", "dead_void"], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        mixed_names = ["return_value", "g", "h", "quiet"]
        if mixed["produce"]["error"] or mixed["produce"]["exit_code"] != 0 or stream(mixed["produce"], "stdout") or stream(mixed["produce"], "stderr") or sorted(p.name for p in mixed_objects.iterdir()) != sorted(name + ".obj" for name in mixed_names):
            raise ToolError(f"Mixed roots did not retain exactly the reachable definitions; inspect {report_path}.")
        mixed["objects"] = {name: digest(mixed_objects / (name + ".obj")) for name in mixed_names}
        mixed["link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:return_value", "/export:quiet", f"/out:{mixed_dll}"] + [str(mixed_objects / (name + ".obj")) for name in mixed_names], cwd=root, env=env, timeout=timeout)
        mixed["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=mixed_source, output=mixed_ref, flags=["-build-mode:dll"]), cwd=mixed_source, env=env, timeout=timeout)
        write_json(report_path, report)
        if mixed["link"]["error"] or mixed["link"]["exit_code"] != 0 or not mixed_dll.is_file() or mixed["reference_build"]["error"] or mixed["reference_build"]["exit_code"] != 0 or not mixed_ref.is_file():
            raise ToolError(f"The mixed-root or reference library failed to link; inspect {report_path}.")
        for label, runner, name, expected_output in (("value", caller, "return_value", b"42\n"), ("void", void_caller, "quiet", b"23063\n")):
            actual = capture([sys.executable, str(runner), str(mixed_dll), name], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
            baseline = capture([sys.executable, str(runner), str(mixed_ref), name], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
            mixed["call_" + label], mixed["reference_call_" + label] = actual, baseline
            write_json(report_path, report)
            if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != expected_output or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stderr"):
                raise ToolError(f"The mixed-root {label} result differs; inspect {report_path}.")
        print("PASS mixed i32 and void roots, DCE and reference calls")
        void_source = root / "void chain source"
        void_source.mkdir()
        void_path = void_source / ("main" + cfg["source_suffix"])
        void_path.write_text('package main\nquiet :: proc "c"() {}\nmiddle :: proc "c"() { quiet() }\ndead :: proc "c"() {}\n@(export)\nrelay :: proc "c"() { middle() }\n', encoding="utf-8", newline="\n")
        void_objects = root / "void chain objects"
        void_objects.mkdir()
        void_dll, void_ref = root / "void-chain.dll", root / "void-chain-reference.dll"
        void_chain = {"source_sha256": digest(void_path)}
        report["void_call_chain"] = void_chain
        void_chain["produce"] = capture([str(driver), str(void_path), "relay", str(void_objects), "--graph", "--fork", "relay", "middle", "quiet", "dead"], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        void_names = ["relay", "middle", "quiet"]
        if void_chain["produce"]["error"] or void_chain["produce"]["exit_code"] != 0 or stream(void_chain["produce"], "stdout") or stream(void_chain["produce"], "stderr") or sorted(p.name for p in void_objects.iterdir()) != sorted(name + ".obj" for name in void_names):
            raise ToolError(f"The void call chain did not retain exactly the reachable definitions; inspect {report_path}.")
        void_chain["objects"] = {name: digest(void_objects / (name + ".obj")) for name in void_names}
        for name, target in (("relay", b"middle"), ("middle", b"quiet")):
            inspection = capture([str(readobj), "--relocations", "--unwind", str(void_objects / (name + ".obj"))], cwd=root, env=env, timeout=timeout)
            void_chain["inspect_" + name] = inspection
            write_json(report_path, report)
            if inspection["error"] or inspection["exit_code"] != 0 or b"IMAGE_REL_AMD64_REL32 " + target + b" " not in stream(inspection, "stdout") or b"ALLOC_SMALL" not in stream(inspection, "stdout"):
                raise ToolError(f"A void call edge or unwind record is missing; inspect {report_path}.")
        void_chain["link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:relay", f"/out:{void_dll}"] + [str(void_objects / (name + ".obj")) for name in void_names], cwd=root, env=env, timeout=timeout)
        void_chain["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=void_source, output=void_ref, flags=["-build-mode:dll"]), cwd=void_source, env=env, timeout=timeout)
        write_json(report_path, report)
        if void_chain["link"]["error"] or void_chain["link"]["exit_code"] != 0 or not void_dll.is_file() or void_chain["reference_build"]["error"] or void_chain["reference_build"]["exit_code"] != 0 or not void_ref.is_file():
            raise ToolError(f"The void chain or reference failed to link; inspect {report_path}.")
        for key, library in (("call", void_dll), ("reference_call", void_ref)):
            void_chain[key] = capture([sys.executable, str(void_caller), str(library), "relay"], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
            write_json(report_path, report)
        actual, baseline = void_chain["call"], void_chain["reference_call"]
        if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != b"23063\n" or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stderr"):
            raise ToolError(f"The void call chain differs; inspect {report_path}.")
        void_chain["refusals"] = []
        for label, declarations, body in (
            ("alias", 'g :: proc "c"() {}\np :: g\n', 'proc "c"() { p() }'),
            ("variable", 'g :: proc "c"() {}\np: proc "c"() = g\n', 'proc "c"() { p() }'),
            ("default_argument", 'g :: proc "c"(x: i32 = 1) {}\n', 'proc "c"() { g() }'),
            ("explicit_argument", 'g :: proc "c"(x: i32) {}\n', 'proc "c"() { g(1) }'),
            ("extra_statement", 'g :: proc "c"() {}\n', 'proc "c"() { x := 1; _ = x; g() }'),
            ("deferred", 'g :: proc "c"() {}\n', 'proc "c"() { defer g() }'),
            ("conditional", 'g :: proc "c"() {}\n', 'proc "c"() { if true { g() } }'),
            ("non_c_caller", 'g :: proc "c"() {}\n', 'proc() { g() }'),
            ("non_c_callee", 'g :: proc "contextless"() {}\n', 'proc "c"() { g() }'),
        ):
            case = root / ("void refusal " + label)
            case.mkdir()
            case_source = case / "source"
            case_source.mkdir()
            case_path = case_source / ("main" + cfg["source_suffix"])
            case_path.write_text('package main\n' + declarations + '@(export)\nf :: ' + body + '\n', encoding="utf-8", newline="\n")
            case_objects = case / "objects"
            case_objects.mkdir()
            item = {"id": label, "source_sha256": digest(case_path)}
            void_chain["refusals"].append(item)
            item["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=case_source, output=case / "reference.dll", flags=["-build-mode:dll"]), cwd=case_source, env=env, timeout=timeout)
            item["produce"] = capture([str(driver), str(case_path), "f", str(case_objects), "--graph", "f", "g"], cwd=case, env=env, timeout=timeout)
            write_json(report_path, report)
            if item["reference_build"]["error"] or item["reference_build"]["exit_code"] != 0 or not (case / "reference.dll").is_file() or item["produce"]["error"] or item["produce"]["exit_code"] != 3 or stream(item["produce"], "stdout") or stream(item["produce"], "stderr") or any(case_objects.iterdir()):
                raise ToolError(f"The ineligible void call did not fail atomically; inspect {report_path}.")
        print("PASS void call chain, explicit edges, DCE and reference call")
        dual_source = root / "dual root source"
        dual_source.mkdir()
        dual_path = dual_source / ("main" + cfg["source_suffix"])
        dual_path.write_text('package main\n@(export)\ndual :: proc "c"() -> i32 { return 42 }\n', encoding="utf-8", newline="\n")
        dual_ref_source = root / "dual root reference source"
        dual_ref_source.mkdir()
        dual_ref_path = dual_ref_source / ("main" + cfg["source_suffix"])
        dual_ref_path.write_text('package main\nimport "core:os"\n@(export)\ndual :: proc "c"() -> i32 { return 42 }\nmain :: proc() { os.exit(int(dual())) }\n', encoding="utf-8", newline="\n")
        dual_objects = root / "dual root objects"
        dual_objects.mkdir()
        dual_exe, dual_ref = root / "dual.exe", root / "dual-reference.exe"
        dual = {"source_sha256": digest(dual_path), "reference_source_sha256": digest(dual_ref_path)}
        report["entry_and_export"] = dual
        dual["produce"] = capture([str(driver), str(dual_path), "dual", str(dual_objects), "--graph", "--entry-export:dual"], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if dual["produce"]["error"] or dual["produce"]["exit_code"] != 0 or stream(dual["produce"], "stdout") or stream(dual["produce"], "stderr") or sorted(p.name for p in dual_objects.iterdir()) != ["dual.obj"]:
            raise ToolError(f"The combined entry/export was not emitted once; inspect {report_path}.")
        dual["object_sha256"] = digest(dual_objects / "dual.obj")
        dual["link"] = capture([str(linker), "/nologo", "/machine:x64", "/nodefaultlib", "/subsystem:console", "/entry:dual", "/export:dual", f"/out:{dual_exe}", str(dual_objects / "dual.obj")], cwd=root, env=env, timeout=timeout)
        dual["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=dual_ref_source, output=dual_ref, flags=[]), cwd=dual_ref_source, env=env, timeout=timeout)
        write_json(report_path, report)
        if dual["link"]["error"] or dual["link"]["exit_code"] != 0 or not dual_exe.is_file() or dual["reference_build"]["error"] or dual["reference_build"]["exit_code"] != 0 or not dual_ref.is_file():
            raise ToolError(f"The combined-root or reference executable failed to link; inspect {report_path}.")
        for key, program in (("exports", dual_exe), ("reference_exports", dual_ref)):
            dual[key] = capture([str(readobj), "--coff-exports", str(program)], cwd=root, env=env, timeout=timeout)
        for key, program in (("run", dual_exe), ("reference_run", dual_ref)):
            dual[key] = capture([str(program)], cwd=root, env=env, timeout=cfg["timeouts"]["run_seconds"])
        write_json(report_path, report)
        if any(dual[key]["error"] or dual[key]["exit_code"] != 0 or names_from(dual[key]) != [b"Name: dual"] for key in ("exports", "reference_exports")) or any(dual[key]["error"] or dual[key]["exit_code"] != 42 or stream(dual[key], "stdout") or stream(dual[key], "stderr") for key in ("run", "reference_run")):
            raise ToolError(f"The combined-root executable's exports or runtime differ; inspect {report_path}.")
        foreign = root / "foreign"
        foreign.mkdir()
        stub = foreign / ("stub" + cfg["source_suffix"])
        stub.write_text('package main\nforeign import fake "system:kernel32.lib"\nforeign fake { g :: proc "c"() -> i32 --- }\n@(export)\nreturn_value :: proc "c"() -> i32 { return g() }\n', encoding="utf-8", newline="\n")
        reference_source = foreign / "reference source"
        reference_source.mkdir()
        reference_path = reference_source / ("main" + cfg["source_suffix"])
        reference_path.write_text('package main\nimport win32 "core:sys/windows"\ng :: proc "c"() -> i32 { old := win32.GetLastError(); win32.SetLastError(old + 1); return i32(old + 1) }\n@(export)\nreturn_value :: proc "c"() -> i32 { return g() }\n', encoding="utf-8", newline="\n")
        foreign_outputs = foreign / "objects"
        foreign_outputs.mkdir()
        helper_driver, helper_obj, foreign_dll, foreign_ref = foreign / "callee.exe", foreign / "callee.obj", foreign / "output.dll", foreign / "reference.dll"
        state = {"purpose": "explicit external binding with supplied stateful test callee", "stub_sha256": digest(stub), "reference_source_sha256": digest(reference_path)}
        report["foreign"] = state
        state["produce"] = capture([str(driver), str(stub), "return_value", str(foreign_outputs), "--graph", "return_value", "--external:g"], cwd=foreign, env=env, timeout=timeout)
        state["driver_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=stateful_fixture, output=helper_driver, flags=flags), cwd=foreign, env=env, timeout=timeout)
        write_json(report_path, report)
        if state["produce"]["error"] or state["produce"]["exit_code"] != 0 or sorted(p.name for p in foreign_outputs.iterdir()) != ["return_value.obj"] or state["driver_build"]["error"] or state["driver_build"]["exit_code"] != 0 or not helper_driver.is_file():
            raise ToolError(f"The explicit external graph failed; inspect {report_path}.")
        state["helper_driver_sha256"] = digest(helper_driver)
        state["helper_produce"] = capture([str(helper_driver), str(helper_obj)], cwd=foreign, env=env, timeout=timeout)
        write_json(report_path, report)
        if state["helper_produce"]["error"] or state["helper_produce"]["exit_code"] != 0 or not helper_obj.is_file():
            raise ToolError(f"The test external failed to emit; inspect {report_path}.")
        state["helper_sha256"] = digest(helper_obj)
        state["link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:return_value", f"/out:{foreign_dll}", str(foreign_outputs / "return_value.obj"), str(helper_obj)], cwd=foreign, env=env, timeout=timeout)
        state["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=reference_source, output=foreign_ref, flags=["-build-mode:dll"]), cwd=reference_source, env=env, timeout=timeout)
        write_json(report_path, report)
        if state["link"]["error"] or state["link"]["exit_code"] != 0 or not foreign_dll.is_file() or state["reference_build"]["error"] or state["reference_build"]["exit_code"] != 0 or not foreign_ref.is_file():
            raise ToolError(f"The foreign graph or reference failed to link; inspect {report_path}.")
        for key, library in (("call", foreign_dll), ("reference_call", foreign_ref)):
            state[key] = capture([sys.executable, str(stateful_caller), str(library), "return_value"], cwd=foreign, env=env, timeout=cfg["timeouts"]["run_seconds"])
            write_json(report_path, report)
        actual, baseline = state["call"], state["reference_call"]
        if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != b"11,12,12\n" or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stderr"):
            raise ToolError(f"The foreign graph lost callee effects; inspect {report_path}.")
        void_foreign = root / "void foreign"
        void_foreign.mkdir()
        void_stub = void_foreign / ("stub" + cfg["source_suffix"])
        void_stub.write_text('package main\nforeign import fake "system:kernel32.lib"\nforeign fake { g :: proc "c"() --- }\n@(export)\nrelay :: proc "c"() { g() }\n', encoding="utf-8", newline="\n")
        void_ref_source = void_foreign / "reference source"
        void_ref_source.mkdir()
        void_ref_path = void_ref_source / ("main" + cfg["source_suffix"])
        void_ref_path.write_text('package main\nimport win32 "core:sys/windows"\ng :: proc "c"() { old := win32.GetLastError(); win32.SetLastError(old + 1) }\n@(export)\nrelay :: proc "c"() { g() }\n', encoding="utf-8", newline="\n")
        void_foreign_objects = void_foreign / "objects"
        void_foreign_objects.mkdir()
        void_foreign_dll, void_foreign_ref = void_foreign / "output.dll", void_foreign / "reference.dll"
        void_state = {"stub_sha256": digest(void_stub), "reference_source_sha256": digest(void_ref_path), "helper_sha256": digest(helper_obj)}
        report["void_foreign"] = void_state
        void_state["produce"] = capture([str(driver), str(void_stub), "relay", str(void_foreign_objects), "--graph", "relay", "--external:g"], cwd=void_foreign, env=env, timeout=timeout)
        void_state["link"] = capture([str(linker), "/nologo", "/dll", "/noentry", "/machine:x64", "/nodefaultlib", "/export:relay", f"/out:{void_foreign_dll}", str(void_foreign_objects / "relay.obj"), str(helper_obj)], cwd=void_foreign, env=env, timeout=timeout)
        void_state["reference_build"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=void_ref_source, output=void_foreign_ref, flags=["-build-mode:dll"]), cwd=void_ref_source, env=env, timeout=timeout)
        write_json(report_path, report)
        if void_state["produce"]["error"] or void_state["produce"]["exit_code"] != 0 or stream(void_state["produce"], "stdout") or stream(void_state["produce"], "stderr") or sorted(p.name for p in void_foreign_objects.iterdir()) != ["relay.obj"] or void_state["link"]["error"] or void_state["link"]["exit_code"] != 0 or not void_foreign_dll.is_file() or void_state["reference_build"]["error"] or void_state["reference_build"]["exit_code"] != 0 or not void_foreign_ref.is_file():
            raise ToolError(f"The stateful void foreign graph failed; inspect {report_path}.")
        for key, library in (("call", void_foreign_dll), ("reference_call", void_foreign_ref)):
            void_state[key] = capture([sys.executable, str(void_caller), str(library), "relay"], cwd=void_foreign, env=env, timeout=cfg["timeouts"]["run_seconds"])
            write_json(report_path, report)
        actual, baseline = void_state["call"], void_state["reference_call"]
        if actual["error"] or baseline["error"] or actual["exit_code"] != 0 or baseline["exit_code"] != 0 or stream(actual, "stdout") != b"23064\n" or stream(actual, "stdout") != stream(baseline, "stdout") or stream(actual, "stderr") != stream(baseline, "stderr") or stream(actual, "stderr"):
            raise ToolError(f"The void call lost the foreign callee's effect; inspect {report_path}.")
        print("PASS void external call preserves stateful callee effect")
        bad_source = root / "unhandled"
        bad_source.mkdir()
        bad_path = bad_source / ("main" + cfg["source_suffix"])
        bad_path.write_text('package main\nh :: proc "c"() -> i32 { x: i32 = 42; return x }\ng :: proc "c"() -> i32 { return h() }\n@(export)\nreturn_value :: proc "c"() -> i32 { return g() }\n', encoding="utf-8", newline="\n")
        bad_outputs = root / "unhandled objects"
        bad_outputs.mkdir()
        report["unhandled_source_sha256"] = digest(bad_path)
        report["unhandled_reference"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=bad_source, output=root / "unhandled-reference.dll", flags=["-build-mode:dll"]), cwd=bad_source, env=env, timeout=timeout)
        report["unhandled_produce"] = capture([str(driver), str(bad_path), "return_value", str(bad_outputs), "--graph", "return_value", "g", "h"], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["unhandled_reference"]["error"] or report["unhandled_reference"]["exit_code"] != 0 or report["unhandled_produce"]["error"] or report["unhandled_produce"]["exit_code"] != 3 or stream(report["unhandled_produce"], "stdout") or stream(report["unhandled_produce"], "stderr") or any(bad_outputs.iterdir()):
            raise ToolError(f"The unhandled reachable body did not fail atomically; inspect {report_path}.")
        invalid_source = root / "invalid unreachable"
        invalid_source.mkdir()
        invalid_path = invalid_source / ("main" + cfg["source_suffix"])
        invalid_path.write_text('package main\ng :: proc "c"() -> i32 { return 7 }\ndead :: proc "c"() -> i32 { return missing }\n@(export)\nreturn_value :: proc "c"() -> i32 { return g() }\n', encoding="utf-8", newline="\n")
        invalid_outputs = root / "invalid objects"
        invalid_outputs.mkdir()
        report["invalid_source_sha256"] = digest(invalid_path)
        report["invalid_reference"] = capture([str(reference)] + command(cfg["reference"]["build_arguments"], source=invalid_source, output=root / "invalid-reference.dll", flags=["-build-mode:dll"]), cwd=invalid_source, env=env, timeout=timeout)
        report["invalid_produce"] = capture([str(driver), str(invalid_path), "return_value", str(invalid_outputs), "--graph", "return_value", "g", "dead"], cwd=root, env=env, timeout=timeout)
        write_json(report_path, report)
        if report["invalid_reference"]["error"] or report["invalid_reference"]["exit_code"] != 1 or b"Undeclared name: missing" not in stream(report["invalid_reference"], "stderr") or report["invalid_produce"]["error"] or report["invalid_produce"]["exit_code"] != 4 or stream(report["invalid_produce"], "stdout") or stream(report["invalid_produce"], "stderr") != b"Undeclared name: missing\n" or any(invalid_outputs.iterdir()):
            raise ToolError(f"The unreachable source error was not retained; inspect {report_path}.")
        print("PASS reachable call chain, dead function elimination, reference result and unwind")
        print("PASS executable call chain through injected linker and reference runtime")
        print("PASS multiple explicit exports, shared dependency and reference results")
        print("PASS one symbol as entry and export, reference runtime and export table")
        print("PASS unhandled reachable body fails without object output")
        print("PASS unreachable declaration remains checked before graph emission")
        print("PASS external graph binding preserves stateful callee effects")
        print("PASS injected linker publishes graph atomically and preserves failed destination")
        print(f"Report: {report_path}")
        return 0
    except (OSError, ToolError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
