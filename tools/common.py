"""Shared configuration and process evidence for repository tools."""

from __future__ import annotations

import base64
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]


class ToolError(Exception):
    """An actionable configuration or tool failure."""


def read_json(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise ToolError(f"Cannot read {path}: {error}") from error


def digest(path: Path) -> str:
    try:
        with path.open("rb") as stream:
            return hashlib.file_digest(stream, "sha256").hexdigest()
    except OSError as error:
        raise ToolError(f"Cannot fingerprint {path}: {error}") from error


def write_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, ensure_ascii=True) + "\n", encoding="utf-8")


def load_config() -> dict:
    config = read_json(ROOT / "config/toolchain.json")
    try:
        suffix = config["source_suffix"]
        if not isinstance(suffix, str) or not re.fullmatch(r"\.[A-Za-z0-9_]+", suffix):
            raise ValueError("source_suffix must be a file suffix")
        selected = config["reference"]["executable"]
        if not isinstance(selected, str) or not selected.strip():
            raise ValueError("reference.executable must name a compiler executable")
        suffix_flag = config["candidate_build"]["source_suffix_flag"]
        if not isinstance(suffix_flag, str) or not suffix_flag.startswith("-") or suffix_flag.count("{source_suffix}") != 1:
            raise ValueError("candidate_build.source_suffix_flag needs one source_suffix placeholder")
        try:
            suffix_flag.format(source_suffix=suffix)
        except (KeyError, ValueError, IndexError) as error:
            raise ValueError("candidate_build.source_suffix_flag has an invalid placeholder") from error
        root_flag = config["candidate_build"]["library_root_flag"]
        if not isinstance(root_flag, str) or not root_flag.startswith("-") or root_flag.count("{library_root}") != 1:
            raise ValueError("candidate_build.library_root_flag needs one library_root placeholder")
        try:
            root_flag.format(library_root="root")
        except (KeyError, ValueError, IndexError) as error:
            raise ValueError("candidate_build.library_root_flag has an invalid placeholder") from error
        windows_flags = config["candidate_build"]["windows_linker_flags"]
        if not isinstance(windows_flags, list) or not all(isinstance(v, str) and v.startswith("-") for v in windows_flags):
            raise ValueError("candidate_build.windows_linker_flags must be a string array of flags")
        for name in ("reference", "candidate"):
            keys = ["version_arguments", "check_arguments", "file_check_arguments", "build_arguments"]
            if name == "reference":
                keys.extend(("root_arguments", "package_check_arguments", "test_arguments"))
            for key in keys:
                values = config[name][key]
                if not isinstance(values, list) or not values or not all(isinstance(v, str) for v in values):
                    raise ValueError(f"{name}.{key} must be a nonempty string array")
                command(values, source=ROOT, output=ROOT / "build/output", flags=[])
                if key in ("check_arguments", "file_check_arguments", "build_arguments"):
                    if not any("{source}" in value for value in values) or values.count("{flags}") != 1:
                        raise ValueError(f"{name}.{key} needs source and one standalone flags placeholder")
                if key == "build_arguments" and not any("{output}" in value for value in values):
                    raise ValueError(f"{name}.{key} needs the requested output path")
        for key in ("compile_seconds", "run_seconds"):
            value = config["timeouts"][key]
            if type(value) not in (int, float) or not 0 < value <= 3600:
                raise ValueError(f"timeouts.{key} must be greater than zero and at most 3600")
        if not isinstance(config["environment"], dict) or not all(
            isinstance(k, str) and isinstance(v, str) for k, v in config["environment"].items()
        ):
            raise ValueError("environment must map strings to strings")
    except (KeyError, TypeError, ValueError) as error:
        raise ToolError(f"Invalid toolchain configuration: {error}") from error
    return config


def executable(value: str) -> Path:
    found = shutil.which(value)
    if not found:
        raise ToolError(f"Cannot find executable '{value}'. Supply its path or add it to PATH.")
    return Path(found).absolute()


def real_executable(invoked: Path) -> Path:
    path = invoked
    seen = set()
    while True:
        if path in seen:
            raise ToolError(f"Executable launcher cycle reaches '{path}'.")
        seen.add(path)
        if path.with_suffix(".shim").is_file():
            metadata = path.with_suffix(".shim").read_text(encoding="utf-8")
            match = re.fullmatch(r'\s*path\s*=\s*"([^"\r\n]+)"\s*', metadata)
            if not match:
                raise ToolError(f"Use the underlying executable directly; launcher metadata is ambiguous: {path}")
            path = Path(os.path.expandvars(match[1])).absolute()
            if not path.is_file():
                raise ToolError(f"Launcher target does not exist: {path}")
            continue
        resolved = path.resolve()
        if resolved == path:
            return path
        path = resolved


def reference_executable(config: dict, override: str | None = None) -> Path:
    return executable(override or os.environ.get("THOR_REFERENCE") or config["reference"]["executable"])


def command(template: list[str], *, source: Path, output: Path, flags: list[str]) -> list[str]:
    result = []
    for argument in template:
        if argument == "{flags}":
            result.extend(flags)
        else:
            try:
                result.append(argument.format(source=str(source), output=str(output)))
            except (KeyError, ValueError, IndexError) as error:
                raise ToolError(f"Invalid command argument '{argument}': {error}") from error
    return result


def capture(argv: list[str], *, cwd: Path, env: dict[str, str], timeout: float, stdin: bytes = b"") -> dict:
    started = time.monotonic()
    error = None
    code = None
    stdout = stderr = b""
    try:
        # A process group lets timeouts terminate compiler/linker descendants too.
        options = {"creationflags": subprocess.CREATE_NEW_PROCESS_GROUP} if os.name == "nt" else {"start_new_session": True}
        with subprocess.Popen(argv, cwd=cwd, env=env, stdin=subprocess.PIPE,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, **options) as process:
            try:
                stdout, stderr = process.communicate(stdin, timeout=timeout)
            except subprocess.TimeoutExpired:
                if os.name == "nt":
                    subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"],
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
                else:
                    import signal
                    os.killpg(process.pid, signal.SIGKILL)
                process.kill()
                stdout, stderr = process.communicate()
                error = f"Process exceeded the {timeout:g} second limit. Inspect the captured streams."
            code = process.returncode
    except OSError as failure:
        error = f"Cannot run '{argv[0]}': {failure}"
    return {
        "argv": argv, "cwd": str(cwd), "exit_code": code,
        "stdin_sha256": hashlib.sha256(stdin).hexdigest(),
        "stdout_base64": base64.b64encode(stdout).decode("ascii"),
        "stderr_base64": base64.b64encode(stderr).decode("ascii"),
        "duration_seconds": time.monotonic() - started, "error": error,
    }


def stream(record: dict, name: str) -> bytes:
    return base64.b64decode(record[f"{name}_base64"])
