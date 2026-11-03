"""Build the candidate with identity metadata from the toolchain configuration."""

from __future__ import annotations

import argparse
import os
from pathlib import Path
import sys

from common import ROOT, ToolError, capture, command, digest, load_config, real_executable, reference_executable, stream, write_json


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", help="Compiler used to build the candidate")
    parser.add_argument("--output", type=Path, default=ROOT / "build" / ("thor.exe" if os.name == "nt" else "thor"))
    args = parser.parse_args()
    try:
        config = load_config()
        compiler = reference_executable(config, args.reference)
        compiler_real = real_executable(compiler)
        output = args.output.resolve()
        if output in (compiler.resolve(), compiler_real):
            raise ToolError("The candidate output must not overwrite the build compiler.")
        output.parent.mkdir(parents=True, exist_ok=True)
        env = os.environ.copy()
        env.update(config["environment"])
        timeout = config["timeouts"]["compile_seconds"]
        version = capture([str(compiler)] + config["reference"]["version_arguments"], cwd=ROOT, env=env, timeout=timeout)
        if version["error"] or version["exit_code"] != 0:
            raise ToolError("Cannot obtain the build compiler's version.")
        root = capture([str(compiler)] + config["reference"]["root_arguments"], cwd=ROOT, env=env, timeout=timeout)
        if root["error"] or root["exit_code"] != 0:
            raise ToolError("Cannot obtain the build compiler's library root.")
        try:
            library_root = stream(root, "stdout").decode("utf-8").rstrip("\r\n")
        except UnicodeDecodeError as error:
            raise ToolError("The build compiler's library root is not UTF-8.") from error
        if not library_root or "\x00" in library_root or "\n" in library_root or "\r" in library_root:
            raise ToolError("The build compiler returned an invalid library root.")
        flags = [
            config["candidate_build"]["source_suffix_flag"].format(source_suffix=config["source_suffix"]),
            config["candidate_build"]["library_root_flag"].format(library_root=library_root),
        ]
        if os.name == "nt":
            flags.extend(config["candidate_build"]["windows_linker_flags"])
        argv = [str(compiler)] + command(config["reference"]["build_arguments"], source=ROOT / "src/thor", output=output, flags=flags)
        result = capture(argv, cwd=ROOT, env=env, timeout=timeout)
        write_json(ROOT / "artifacts/checks/candidate-build.json", {
            "compiler_path": str(compiler), "compiler_real_path": str(compiler_real),
            "compiler_sha256": digest(compiler_real), "compiler_version": version, "compiler_root": root, "build": result,
        })
        for channel in ("stdout", "stderr"):
            data = stream(result, channel)
            if data:
                (sys.stdout.buffer if channel == "stdout" else sys.stderr.buffer).write(data)
        if result["error"] or result["exit_code"] != 0:
            raise ToolError(result["error"] or f"Candidate build exited with {result['exit_code']}.")
        if not output.is_file():
            raise ToolError("Candidate build succeeded without producing its output.")
        print(f"Built {output}")
        return 0
    except (ToolError, OSError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
