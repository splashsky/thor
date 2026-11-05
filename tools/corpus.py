"""Run independent corpus expectations and differential compiler comparisons."""

from __future__ import annotations

import argparse
import base64
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from datetime import datetime, timezone
from functools import partial
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import stat
import sys
import uuid

from common import (ROOT, ToolError, capture, command, digest, executable, load_config,
                    read_json, real_executable, reference_executable, stream, write_json)


def load_cases(path: Path, suffix: str) -> list[dict]:
    manifest = read_json(path)
    if not isinstance(manifest, dict) or set(manifest) != {"cases"} or not isinstance(manifest["cases"], list):
        raise ToolError("Corpus manifest must contain a cases array.")
    seen = set()
    cases = manifest["cases"]
    if not cases:
        raise ToolError("The corpus must contain at least one case.")
    for case in cases:
        required = {"id", "category", "path", "mode", "compile_exit", "flags"}
        optional = {"diagnostic_contains", "diagnostic_position", "diagnostic_severity", "runtime", "source_directory", "library_root"}
        if not isinstance(case, dict) or not required <= case.keys() or case.keys() - required - optional:
            raise ToolError("Every corpus case needs explicit identity, category, path, mode, exit, and flags.")
        name = case["id"]
        if not isinstance(name, str) or not re.fullmatch(r"[a-z][a-z0-9_]*", name) or name in seen:
            raise ToolError(f"Invalid or duplicate corpus ID: {name!r}.")
        seen.add(name)
        if not isinstance(case["category"], str) or not case["category"]:
            raise ToolError(f"Case '{name}' needs a category.")
        if case["mode"] not in ("check", "run") or type(case["compile_exit"]) is not int or case["compile_exit"] not in (0, 1):
            raise ToolError(f"Case '{name}' needs mode check/run and compiler exit 0/1.")
        if not isinstance(case["flags"], list) or not all(isinstance(f, str) and f.startswith("-") for f in case["flags"]):
            raise ToolError(f"Case '{name}' flags must be explicit option strings.")
        if not isinstance(case["path"], str):
            raise ToolError(f"Case '{name}' needs a relative package path.")
        source_directory = case.get("source_directory", "source")
        reserved = {"reference", "candidate", "con", "prn", "aux", "nul"} | {f"{prefix}{number}" for prefix in ("com", "lpt") for number in range(1, 10)}
        if not isinstance(source_directory, str) or not source_directory or source_directory.casefold() in reserved or not all(ch.isalnum() or ch in "_-" for ch in source_directory):
            raise ToolError(f"Case '{name}' source_directory must be a single safe directory name.")
        package = (path.parent / case["path"]).resolve()
        if not package.is_relative_to(path.parent.resolve()) or not package.is_dir():
            raise ToolError(f"Case '{name}' package must be a directory within the corpus.")
        files = list(package.rglob("*"))
        if any(f.is_symlink() for f in files) or not any(f.suffix == suffix for f in files):
            raise ToolError(f"Case '{name}' must contain source files and no symbolic links.")
        if "library_root" in case:
            root = case["library_root"]
            if not isinstance(root, str) or not root or not all(ch.isalnum() or ch in "_-" for ch in root) or not (package / root).is_dir():
                raise ToolError(f"Case '{name}' library_root must name a fixture-local directory.")
        fragment = case.get("diagnostic_contains")
        if case["compile_exit"] == 1 and (not isinstance(fragment, str) or not fragment):
            raise ToolError(f"Rejected case '{name}' needs its intended diagnostic fragment.")
        if fragment is not None and not isinstance(fragment, str):
            raise ToolError(f"Case '{name}' diagnostic fragment must be text.")
        position = case.get("diagnostic_position")
        if position is not None:
            if not fragment or not isinstance(position, dict) or set(position) != {"offset", "line", "column"}:
                raise ToolError(f"Case '{name}' diagnostic_position requires a diagnostic fragment and offset, line, and column.")
            if any(type(v) is not int or v < (1 if k == "line" else 0) for k, v in position.items()):
                raise ToolError(f"Case '{name}' diagnostic_position requires nonnegative offset/column and a positive line.")
        if "diagnostic_severity" in case:
            if case["diagnostic_severity"] not in ("error", "warning", "info") or position is None:
                raise ToolError(f"Case '{name}' diagnostic_severity requires error/warning/info and a diagnostic position.")
        runtime = case.get("runtime")
        if case["mode"] == "run":
            keys = {"stdin", "arguments", "stdout", "stderr", "exit"}
            if case["compile_exit"] != 0 or not isinstance(runtime, dict) or set(runtime) != keys:
                raise ToolError(f"Runtime case '{name}' needs successful compilation and explicit process expectations.")
            if not all(isinstance(runtime[k], str) for k in ("stdin", "stdout", "stderr")):
                raise ToolError(f"Runtime case '{name}' streams must be UTF-8 text.")
            if not isinstance(runtime["arguments"], list) or not all(isinstance(v, str) for v in runtime["arguments"]):
                raise ToolError(f"Runtime case '{name}' arguments must be strings.")
            if type(runtime["exit"]) is not int or not 0 <= runtime["exit"] <= 255:
                raise ToolError(f"Runtime case '{name}' exit must be between 0 and 255.")
        elif runtime is not None:
            raise ToolError(f"Check case '{name}' cannot have runtime expectations.")
    return cases


def tree_digest(directory: Path) -> str:
    state = hashlib.sha256()
    for path in sorted(p for p in directory.rglob("*") if p.is_file()):
        name = path.relative_to(directory).as_posix().encode("utf-8")
        content = path.read_bytes()
        state.update(len(name).to_bytes(8, "big"))
        state.update(name)
        state.update(len(content).to_bytes(8, "big"))
        state.update(content)
    return state.hexdigest()


def normalized(data: bytes, roots: list[tuple[Path, bytes]]) -> bytes:
    replacements = []
    for root, marker in roots:
        path = str(root)
        for variant in {path, path.replace("\\", "/"), path.replace("/", "\\")}:
            replacements.append((variant.encode("utf-8"), marker))
    for original, replacement in sorted(replacements, key=lambda pair: len(pair[0]), reverse=True):
        data = data.replace(original, replacement)
    return data


def expectations(case: dict, result: dict) -> list[str]:
    failures = []
    compiled = result["compile"]
    if compiled["error"]:
        failures.append(compiled["error"])
    if compiled["exit_code"] != case["compile_exit"]:
        failures.append(f"Compilation exited with {compiled['exit_code']}; expected {case['compile_exit']}.")
    fragment = case.get("diagnostic_contains")
    if fragment and case.get("diagnostic_position") is None and fragment.encode("utf-8") not in stream(compiled, "stderr"):
        failures.append(f"Compilation did not report the expected diagnostic fragment: {fragment!r}.")
    if case.get("diagnostic_position") is not None:
        try:
            payload = json.loads(stream(compiled, "stderr"))
            diagnostics = payload.get("errors", []) if isinstance(payload, dict) else []
            if not isinstance(diagnostics, list):
                diagnostics = []
            matches = any(
                isinstance(item, dict) and isinstance(item.get("pos"), dict)
                and all(type(item["pos"].get(k)) is int and item["pos"][k] == v
                        for k, v in case["diagnostic_position"].items())
                and isinstance(item.get("msgs"), list)
                and any(isinstance(text, str) and fragment in text for text in item["msgs"])
                and ("diagnostic_severity" not in case or item.get("type") == case["diagnostic_severity"])
                for item in diagnostics
            )
            if not matches:
                failures.append("The intended diagnostic has a different source position or severity.")
        except (ValueError, UnicodeDecodeError):
            failures.append("Expected structured compiler diagnostics on stderr. Check the case's compiler flags.")
    if result.get("artifact_error"):
        failures.append(result["artifact_error"])
    runtime = result.get("run")
    if case["mode"] == "run":
        if runtime is None:
            failures.append("The expected program could not be executed.")
        else:
            if runtime["error"]:
                failures.append(runtime["error"])
            expected = case["runtime"]
            if runtime["exit_code"] != expected["exit"]:
                failures.append(f"Program exited with {runtime['exit_code']}; expected {expected['exit']}.")
            for name in ("stdout", "stderr"):
                if stream(runtime, name) != expected[name].encode("utf-8"):
                    failures.append(f"Program {name} differs from the independent expectation.")
    return failures


def differences(reference: dict, candidate: dict, source: Path) -> list[str]:
    failures = []
    for stage in ("compile", "run"):
        left, right = reference.get(stage), candidate.get(stage)
        if left is None or right is None:
            if left is not right:
                failures.append(f"Only one compiler produced a {stage} result.")
            continue
        if left["exit_code"] != right["exit_code"]:
            failures.append(f"{stage.capitalize()} exit codes differ.")
        for channel in ("stdout", "stderr"):
            a, b = stream(left, channel), stream(right, channel)
            if stage == "compile":
                a = normalized(a, [(source, b"<source>"), (Path(reference["output_dir"]), b"<output>")])
                b = normalized(b, [(source, b"<source>"), (Path(candidate["output_dir"]), b"<output>")])
            if a != b:
                failures.append(f"{stage.capitalize()} {channel} differs. Inspect raw process records.")
    return failures


def single_file_source(case: dict, directory: Path, suffix: str) -> Path:
    if case["mode"] != "check":
        raise ToolError(f"Single-file comparison supports only check cases; '{case['id']}' is a runtime case.")
    files = [path for path in directory.iterdir() if path.is_file() and path.suffix == suffix]
    if len(files) != 1:
        raise ToolError(f"Single-file comparison requires exactly one top-level source in '{case['id']}'.")
    return files[0]


def run_case(case: dict, *, tool: Path, protocol: dict, source: Path,
             output_dir: Path, config: dict, env: dict[str, str], single_file: bool = False) -> dict:
    output_dir.mkdir(parents=True)
    output = output_dir / ("program.exe" if os.name == "nt" else "program")
    if single_file:
        compiler_source = single_file_source(case, source, config["source_suffix"])
        kind = "file_check_arguments"
    else:
        compiler_source = source
        kind = "build_arguments" if case["mode"] == "run" else "check_arguments"
    argv = [str(tool)] + command(protocol[kind], source=compiler_source, output=output, flags=case["flags"])
    env = {**env, "ODIN_ROOT": case["library_root"]} if "library_root" in case else env
    result = {"output_dir": str(output_dir), "compile": capture(
        argv, cwd=source, env=env, timeout=config["timeouts"]["compile_seconds"])}
    compiled = result["compile"]
    if case["mode"] == "run" and compiled["exit_code"] == 0 and not compiled["error"]:
        if not output.is_file():
            result["artifact_error"] = "Compilation reported success but did not create the requested executable."
        else:
            runtime = case["runtime"]
            result["run"] = capture([str(output)] + runtime["arguments"], cwd=source, env=env,
                                    timeout=config["timeouts"]["run_seconds"], stdin=runtime["stdin"].encode("utf-8"))
    return result


def fingerprint(tool: Path, protocol: dict, config: dict, env: dict[str, str]) -> dict:
    record = capture([str(tool)] + protocol["version_arguments"], cwd=ROOT, env=env,
                     timeout=config["timeouts"]["compile_seconds"])
    if record["error"] or record["exit_code"] != 0:
        raise ToolError(f"Cannot obtain compiler metadata from '{tool}': {record['error'] or record['exit_code']}")
    real_path = real_executable(tool)
    return {"path": str(tool), "real_path": str(real_path), "sha256": digest(real_path), "version": record}


def evaluate_case(case: dict, *, directory: Path, manifest_path: Path, reference: Path,
                  candidate: Path | None, candidate_protocol: dict, config: dict,
                  env: dict[str, str], single_file: bool) -> dict:
    case_dir = directory / case["id"]
    source = case_dir / case.get("source_directory", "source")
    shutil.copytree(manifest_path.parent / case["path"], source)
    original_digest = tree_digest(source)
    record = {"id": case["id"], "category": case["category"], "input_sha256": original_digest}
    reference_result = run_case(case, tool=reference, protocol=config["reference"], source=source,
                                output_dir=case_dir / "reference", config=config, env=env, single_file=single_file)
    record["reference"] = reference_result
    failures = [f"reference: {message}" for message in expectations(case, reference_result)]
    if tree_digest(source) != original_digest:
        raise ToolError(f"Reference changed fixture inputs for '{case['id']}'.")
    if candidate:
        candidate_result = run_case(case, tool=candidate, protocol=candidate_protocol, source=source,
                                    output_dir=case_dir / "candidate", config=config, env=env, single_file=single_file)
        record["candidate"] = candidate_result
        failures += [f"candidate: {message}" for message in expectations(case, candidate_result)]
        failures += differences(reference_result, candidate_result, source)
        if tree_digest(source) != original_digest:
            failures.append("Candidate changed fixture inputs.")
    record["failures"] = failures
    record["passed"] = not failures
    write_json(case_dir / "result.json", record)
    return record


def read_case_list(path: Path) -> tuple[list[str], bytes]:
    data = path.read_bytes()
    try:
        text = data.decode("utf-8").replace("\r\n", "\n")
    except UnicodeDecodeError as error:
        raise ToolError("The case list must be UTF-8 text.") from error
    if text.endswith("\n"):
        text = text[:-1]
    names = text.split("\n")
    if any(not re.fullmatch(r"[a-z][a-z0-9_]*", name) for name in names):
        raise ToolError("The case list must contain one valid case ID per line and no empty lines.")
    return names, data


@contextmanager
def artifact_lock():
    path = ROOT / "artifacts/corpus.lock"
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a+b") as lock:
        lock.seek(0)
        if os.name == "nt":
            import msvcrt
            acquire = lambda: msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
            release = lambda: msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)
        else:
            import fcntl
            acquire = lambda: fcntl.flock(lock.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
            release = lambda: fcntl.flock(lock.fileno(), fcntl.LOCK_UN)
        try:
            acquire()
        except OSError as error:
            raise ToolError(f"Cannot lock corpus artifacts; another corpus run may be active: {error}") from error
        try:
            yield
        finally:
            lock.seek(0)
            release()


def prune_artifacts(directory: Path, keep: Path | None = None) -> None:
    runs = []
    for path in directory.iterdir():
        if not re.fullmatch(r"\d{8}T\d{6}Z-[0-9a-f]{8}", path.name):
            continue
        if path.is_symlink() or getattr(path.lstat(), "st_reparse_tag", 0) == getattr(stat, "IO_REPARSE_TAG_MOUNT_POINT", -1):
            raise ToolError(f"Refusing to prune redirected corpus artifact directory: {path}")
        if path.is_dir():
            runs.append(path)
    if keep is None and runs:
        keep = max(runs, key=lambda path: path.stat().st_mtime_ns)
    for path in runs:
        if path != keep:
            shutil.rmtree(path)


def run(args: argparse.Namespace) -> int:
    with artifact_lock():
        return run_locked(args)


def run_locked(args: argparse.Namespace) -> int:
    config = load_config()
    manifest_path = ROOT / "tests/corpus/manifest.json"
    cases = load_cases(manifest_path, config["source_suffix"])
    single_file = getattr(args, "single_file", False)
    jobs = getattr(args, "jobs", 1)
    if type(jobs) is not int or jobs < 1:
        raise ToolError("The number of corpus jobs must be a positive integer.")
    requested = list(args.case or [])
    case_list_data = None
    if case_list := getattr(args, "case_list", None):
        names, case_list_data = read_case_list(case_list)
        requested.extend(names)
    if single_file and not requested:
        raise ToolError("Single-file comparison requires explicitly selected case IDs.")
    if requested:
        selected = set(requested)
        unknown = selected - {c["id"] for c in cases}
        if unknown:
            raise ToolError(f"Unknown corpus cases: {', '.join(sorted(unknown))}.")
        cases = [c for c in cases if c["id"] in selected]
    if single_file:
        for case in cases:
            single_file_source(case, manifest_path.parent / case["path"], config["source_suffix"])
    reference = reference_executable(config, args.reference)
    candidate = None
    if args.mode == "compare":
        if not args.candidate:
            raise ToolError("Supply --candidate <executable> for a comparison.")
        candidate = executable(args.candidate)
        if digest(real_executable(candidate)) == digest(real_executable(reference)):
            raise ToolError("The candidate is the reference binary. Use self-test for harness validation.")
    elif args.candidate:
        raise ToolError("--candidate is valid only in compare mode.")
    elif args.mode == "self-test":
        candidate = reference
    env = os.environ.copy()
    env.update(config["environment"])
    run_id = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ") + "-" + uuid.uuid4().hex[:8]
    directory = ROOT / "artifacts/corpus" / run_id
    directory.parent.mkdir(parents=True, exist_ok=True)
    prune_artifacts(directory.parent)
    directory.mkdir(parents=True)
    report = {
        "mode": args.mode, "purpose": "harness validation" if args.mode == "self-test" else args.mode,
        "source_mode": "single-file" if single_file else "package",
        "platform": platform.platform(), "machine": platform.machine(),
        "manifest_sha256": digest(manifest_path), "configuration_sha256": digest(ROOT / "config/toolchain.json"),
        "environment_overrides": config["environment"],
        "environment_sha256": hashlib.sha256(repr(sorted(env.items())).encode("utf-8")).hexdigest(),
        "jobs": jobs, "cases": [], "passed": False,
    }
    if case_list_data is not None:
        report["case_list_sha256"] = hashlib.sha256(case_list_data).hexdigest()
        report["case_list_base64"] = base64.b64encode(case_list_data).decode("ascii")
        report["selected_cases"] = [case["id"] for case in cases]
    report_path = directory / "report.json"
    # Write an initial report so metadata/process failures still leave a useful location.
    write_json(report_path, report)
    try:
        report["reference"] = fingerprint(reference, config["reference"], config, env)
        candidate_protocol = config["reference"] if args.mode == "self-test" else config["candidate"]
        if candidate:
            report["candidate"] = fingerprint(candidate, candidate_protocol, config, env)
        evaluate = partial(evaluate_case, directory=directory, manifest_path=manifest_path, reference=reference,
                           candidate=candidate, candidate_protocol=candidate_protocol, config=config, env=env,
                           single_file=single_file)
        executor = ThreadPoolExecutor(max_workers=jobs) if jobs > 1 else None
        try:
            records = executor.map(evaluate, cases) if executor else map(evaluate, cases)
            for record in records:
                failures = record["failures"]
                report["cases"].append({"id": record["id"], "passed": record["passed"], "failures": failures})
                print(f"{'PASS' if not failures else 'FAIL'} {record['id']}", flush=True)
                for message in failures:
                    print(f"  {message}", flush=True)
        finally:
            if executor:
                executor.shutdown(wait=True, cancel_futures=True)
        report["passed"] = all(c["passed"] for c in report["cases"])
    except (ToolError, OSError) as error:
        report["error"] = str(error)
        raise
    finally:
        write_json(report_path, report)
        try:
            print(f"Report: {report_path}", flush=True)
        finally:
            prune_artifacts(directory.parent, keep=directory)
    print(f"{sum(c['passed'] for c in report['cases'])}/{len(cases)} cases passed ({report['purpose']}).")
    return 0 if report["passed"] else 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("reference", "self-test", "compare"))
    parser.add_argument("--reference", help="Reference compiler executable path or PATH name")
    parser.add_argument("--candidate", help="Candidate compiler executable path or PATH name")
    parser.add_argument("--case", action="append", help="Run a case ID; repeat to select several")
    parser.add_argument("--case-list", type=Path, help="Read explicit case IDs from a UTF-8 file, one per line")
    parser.add_argument("--jobs", type=int, default=1, help="Number of independent cases to run concurrently (default: 1)")
    parser.add_argument("--single-file", action="store_true", help="Compare explicitly selected check cases as single source files")
    try:
        return run(parser.parse_args())
    except (ToolError, OSError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
