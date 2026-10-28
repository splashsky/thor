"""Capture reference and candidate evidence for raw-pointer checking."""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import uuid
from datetime import datetime, timezone
from pathlib import Path

from common import ROOT, ToolError, command, digest, executable, load_config, reference_executable

CASES = {'zero': 'p: rawptr\n_ = p',
 'nil': 'p: rawptr = nil\n_ = p',
 'nil_compare': 'p: rawptr\n_ = p == nil',
 'pointer_to_raw': 'x: int\np: rawptr = &x\n_ = p',
 'raw_to_pointer': 'p: rawptr\nq: ^int = p\n_ = q',
 'pointer_cast_raw': 'x: int\np := cast(rawptr)&x\n_ = p',
 'raw_cast_pointer': 'p: rawptr\nq := cast(^int)p\n_ = q',
 'raw_to_uintptr': 'p: rawptr\nq := cast(uintptr)p\n_ = q',
 'uintptr_to_raw': 'p := cast(rawptr)uintptr(1)\n_ = p',
 'int_to_raw': 'p := cast(rawptr)int(1)\n_ = p',
 'raw_to_int': 'p: rawptr\nq := cast(int)p\n_ = q',
 'deref': 'p: rawptr\n_ = p^',
 'index': 'p: rawptr\n_ = p[0]',
 'slice': 'p: rawptr\n_ = p[:]',
 'add': 'p: rawptr\n_ = p + 1',
 'equal': 'p, q: rawptr\n_ = p == q',
 'ordered': 'p, q: rawptr\n_ = p < q',
 'bitwise': 'p, q: rawptr\n_ = p & q',
 'size': '#assert(size_of(rawptr) == size_of(uintptr))',
 'align': '#assert(align_of(rawptr) == align_of(uintptr))',
 'to_any': 'p: rawptr\nx: any = p\n_ = x',
 'distinct': 'R :: distinct rawptr\np: R = nil\n_ = p',
 'type_alias': 'R :: rawptr\np: R = nil\n_ = p',
 'call_arg': 'f :: proc(p: rawptr) { _ = p }\nx: int\nf(&x)',
 'return_ptr': 'f :: proc(p: ^int) -> rawptr { return p }\n_ = f',
 'transmute': 'p: rawptr\nu := transmute(uintptr)p\n_ = u',
 'constant': 'p :: rawptr(nil)\n_ = p',
 'compare_typed': 'x: int\np: rawptr\n_ = p == &x',
 'compare_cstring': 'p: rawptr\ns: cstring\n_ = p == s',
 'cast_cstring': 'p: rawptr\ns := cast(cstring)p\n_ = s'}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", required=True)
    args = parser.parse_args()
    config = load_config()
    reference = reference_executable(config)
    candidate = executable(args.candidate)
    if digest(reference) == digest(candidate):
        raise ToolError("Candidate must be distinct from the reference compiler.")
    environment = os.environ.copy()
    environment.update(config["environment"])
    timeout = config["timeouts"]["compile_seconds"]
    run_id = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ") + "-" + uuid.uuid4().hex[:8]
    root = ROOT / "artifacts/rawptr-probes" / run_id
    root.mkdir(parents=True)
    report = {"cases": [], "reference": {}, "candidate": {}}
    for label, tool in (("reference", reference), ("candidate", candidate)):
        protocol = config[label]
        result = subprocess.run([str(tool), *protocol["version_arguments"]], cwd=ROOT,
                                env=environment, capture_output=True, timeout=timeout)
        if result.returncode:
            raise ToolError(f"Cannot obtain {label} compiler version.")
        report[label] = {"sha256": digest(tool), "version": result.stdout.decode("utf-8", errors="replace")}
    for name, body in CASES.items():
        directory = root / name
        directory.mkdir()
        source = directory / ("main" + config["source_suffix"])
        source.write_bytes(("package main\nmain :: proc() {\n" + body + "\n}\n").encode())
        row = {"name": name}
        for label, tool in (("reference", reference), ("candidate", candidate)):
            protocol = config[label]
            # The current candidate command accepts one file; the reference accepts a package.
            input_path = directory if label == "reference" else source
            arguments = command(protocol["check_arguments"], source=input_path,
                                output=directory, flags=["-json-errors"])
            result = subprocess.run([str(tool), *arguments], cwd=ROOT, env=environment,
                                    capture_output=True, timeout=timeout)
            (directory / (label + ".stdout")).write_bytes(result.stdout)
            (directory / (label + ".stderr")).write_bytes(result.stderr)
            if result.returncode not in (0, 1):
                raise ToolError(f"{label} crashed or failed for {name}: {result.returncode}")
            messages = []
            if result.returncode:
                try:
                    errors = json.loads(result.stderr)["errors"]
                    messages = [entry["msgs"] for entry in errors if entry["type"] == "error"]
                except (ValueError, KeyError, TypeError) as error:
                    raise ToolError(f"{label} did not report a structured source error for {name}.") from error
                if not messages:
                    raise ToolError(f"{label} failed without a source error for {name}.")
            row[label] = {"exit": result.returncode, "messages": messages}
        report["cases"].append(row)
        print(name, row["reference"]["exit"], row["reference"]["messages"], flush=True)
    (root / "report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("Evidence:", root)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (ToolError, OSError, subprocess.TimeoutExpired) as error:
        print(f"error: {error}", file=sys.stderr)
        raise SystemExit(1)
