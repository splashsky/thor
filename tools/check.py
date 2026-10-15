"""Run repository policy, tooling regressions, and component compiler checks."""

from __future__ import annotations

import argparse
import os
import subprocess
import sys

import architecture
from common import ROOT, ToolError, capture, command, load_config, read_json, reference_executable, stream, write_json


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", help="Reference executable path or PATH name")
    args = parser.parse_args()
    try:
        count = architecture.check()
        print(f"Component boundaries passed ({count} source files).", flush=True)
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
