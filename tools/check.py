"""Run repository policy, tooling regressions, and component compiler checks."""

from __future__ import annotations

import argparse
import os
from pathlib import Path
import subprocess
import sys

import architecture
from common import ROOT, ToolError, capture, command, load_config, read_json, reference_executable, stream, write_json


def check_corpus_line_endings(root: Path = ROOT) -> None:
    cases = root / "tests" / "corpus" / "cases"
    if not cases.is_dir():
        raise ToolError(f"Corpus cases directory is missing: {cases}")
    candidates = []
    for path in sorted(cases.rglob("*")):
        if path.is_symlink():
            raise ToolError(f"Corpus fixture cannot be a symbolic link: {path}")
        if path.is_file() and b"\r" in path.read_bytes():
            candidates.append(path.relative_to(root))
    if not candidates:
        return
    names = [os.fsencode(path) for path in candidates]
    try:
        result = subprocess.run(
            ["git", "check-attr", "-z", "--stdin", "binary"],
            cwd=root, input=b"\0".join(names) + b"\0", stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        )
    except OSError as error:
        raise ToolError(f"Cannot check corpus Git attributes: {error}") from error
    if result.returncode:
        detail = result.stderr.decode("utf-8", errors="replace").strip()
        raise ToolError(f"Cannot check corpus Git attributes: {detail or result.returncode}")
    fields = result.stdout.split(b"\0")
    if len(fields) != 3 * len(names) + 1 or fields[-1] != b"":
        raise ToolError("Invalid response from git check-attr for corpus fixtures.")
    for index, name in enumerate(names):
        path, attribute, value = fields[3 * index:3 * index + 3]
        if path != name or attribute != b"binary":
            raise ToolError("Invalid response from git check-attr for corpus fixtures.")
        if value != b"set":
            raise ToolError(
                f"Corpus fixture '{candidates[index]}' contains a CR byte but is not marked binary; "
                "use LF or mark intentional byte-exact input binary in .gitattributes."
            )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", help="Reference executable path or PATH name")
    args = parser.parse_args()
    try:
        count = architecture.check()
        print(f"Component boundaries passed ({count} source files).", flush=True)
        check_corpus_line_endings()
        print("Corpus fixture line endings passed.", flush=True)
        tests = subprocess.run([sys.executable, "-m", "unittest", "discover", "-s", "tests/tooling", "-v"], cwd=ROOT)
        if tests.returncode:
            return tests.returncode
        config = load_config()
        tool = reference_executable(config, args.reference)
        env = os.environ.copy()
        env.update(config["environment"])
        template = config["reference"]["package_check_arguments"]
        for name in read_json(ROOT / "config/architecture.json")["components"]:
            argv = [str(tool)] + command(template, source=ROOT / "src" / name, output=ROOT / "build", flags=[])
            result = capture(argv, cwd=ROOT, env=env, timeout=config["timeouts"]["compile_seconds"])
            if result["error"] or result["exit_code"] != 0:
                for channel in ("stdout", "stderr"):
                    data = stream(result, channel)
                    if data:
                        print(data.decode("utf-8", errors="replace"), file=sys.stderr)
                raise ToolError(result["error"] or f"Component '{name}' failed compiler checking.")
            print(f"PASS component {name}", flush=True)
            directory = ROOT / "src" / name
            if any(directory.glob(f"*_test{config['source_suffix']}")):
                output = ROOT / "build/tests" / (name + (".exe" if os.name == "nt" else ""))
                output.parent.mkdir(parents=True, exist_ok=True)
                test_argv = [str(tool)] + command(config["reference"]["test_arguments"], source=directory, output=output, flags=[])
                result = capture(test_argv, cwd=ROOT, env=env, timeout=config["timeouts"]["compile_seconds"])
                write_json(ROOT / "artifacts/checks" / f"{name}.json", result)
                if result["error"] or result["exit_code"] != 0:
                    for channel in ("stdout", "stderr"):
                        print(stream(result, channel).decode("utf-8", errors="replace"), file=sys.stderr)
                    raise ToolError(result["error"] or f"Component '{name}' failed its tests.")
                print(f"PASS tests {name}", flush=True)
        print("Repository checks passed.")
        return 0
    except (ToolError, OSError, KeyError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
