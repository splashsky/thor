"""Run the opt-in retained-program probe over a corpus case list."""

from __future__ import annotations

import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import ctypes
import json
import os
from pathlib import Path
import re
import stat
import struct
import subprocess
import sys
import time

from common import ROOT, ToolError, capture, command, digest, executable, load_config, reference_executable, stream, write_json
from corpus import expectations, fingerprint, load_cases, normalized, read_case_list
from generate_target_features import feature_list


HEADER = struct.Struct("<BBHQQIIB")
BODY_RECORD = struct.Struct("<BBHQQIIBQQIIIBIII")
NEUTRAL_FLAGS = {"-json-errors", "-thread-count:1"}
CHECK_FLAGS = ("-no-entry-point", "-strict-style", "-vet", "-warnings-as-errors")
VET_FLAGS = (
    "unused-variables", "unused-imports", "unused-procedures", "shadowing",
    "using-stmt", "using-param", "style", "semicolon", "deprecated", "cast",
    "tabs", "explicit-allocators", "when-shadowing",
)
VET_GROUPS = {"-vet-unused": ("unused-variables", "unused-imports")}
VET_INDIVIDUAL = {f"-vet-{name}": (name,) for name in VET_FLAGS
                  if name not in {"unused-procedures", "deprecated", "explicit-allocators"}}
DIVISION_MODES = ("trap", "zero", "self", "all-bits")
LOCATION_MODES = ("normal", "filename", "none")
UNIVERSE_POLICY_FLAGS = (
    "-debug", "-disable-assert", "-no-bounds-check", "-no-type-assert",
    "-foreign-error-procedures", "-default-to-nil-allocator", "-default-to-panic-allocator",
)

if os.name == "nt":
    from ctypes import wintypes

    class ProcessMemoryCounters(ctypes.Structure):
        _fields_ = [
            ("cb", wintypes.DWORD),
            ("page_fault_count", wintypes.DWORD),
            ("peak_working_set", ctypes.c_size_t),
            ("working_set", ctypes.c_size_t),
            ("peak_paged_pool", ctypes.c_size_t),
            ("paged_pool", ctypes.c_size_t),
            ("peak_nonpaged_pool", ctypes.c_size_t),
            ("nonpaged_pool", ctypes.c_size_t),
            ("commit", ctypes.c_size_t),
            ("peak_commit", ctypes.c_size_t),
        ]

    _process_memory_info = ctypes.WinDLL("psapi", use_last_error=True).GetProcessMemoryInfo
    _process_memory_info.argtypes = [wintypes.HANDLE, ctypes.POINTER(ProcessMemoryCounters), wintypes.DWORD]
    _process_memory_info.restype = wintypes.BOOL


def new_probe_memory() -> dict:
    return {"runs": 0, "peak_working_set_bytes": None, "peak_commit_bytes": None,
            "elapsed_seconds": 0.0, "measurement_errors": []}


def probe_peak_memory(process: subprocess.Popen) -> tuple[int | None, int | None, str | None]:
    if os.name != "nt":
        return None, None, "Peak process memory is unavailable on this platform."
    counters = ProcessMemoryCounters()
    counters.cb = ctypes.sizeof(counters)
    try:
        success = _process_memory_info(process._handle, ctypes.byref(counters), counters.cb)
    except (OSError, ValueError, TypeError) as error:
        return None, None, f"GetProcessMemoryInfo failed: {error}"
    if not success:
        return None, None, f"GetProcessMemoryInfo failed with Windows error {ctypes.get_last_error()}."
    return int(counters.peak_working_set), int(counters.peak_commit), None


def measured_probe(args: list[str], *, cwd: Path, env: dict, timeout: int,
                   memory: dict | None = None) -> subprocess.CompletedProcess:
    start = time.monotonic()
    with subprocess.Popen(args, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as process:
        try:
            try:
                stdout, stderr = process.communicate(timeout=timeout)
            except subprocess.TimeoutExpired as error:
                process.kill()
                error.output, error.stderr = process.communicate()
                raise
            except BaseException:
                process.kill()
                raise
            return subprocess.CompletedProcess(args, process.returncode, stdout, stderr)
        finally:
            if memory is not None:
                working_set, commit, error = probe_peak_memory(process)
                memory["runs"] += 1
                memory["elapsed_seconds"] += time.monotonic() - start
                for key, value in (("peak_working_set_bytes", working_set), ("peak_commit_bytes", commit)):
                    if value is not None:
                        memory[key] = max(memory[key] or 0, value)
                if error is not None and error not in memory["measurement_errors"]:
                    memory["measurement_errors"].append(error)


def positive_error_limit(value: str) -> int | None:
    if re.fullmatch(r"[0-9]+", value):
        if len(value) > 10:
            return None
        result = int(value)
    elif re.fullmatch(r"0x[0-9A-Fa-f]+", value):
        if len(value) > 10:
            return None
        result = int(value[2:], 16)
    else:
        match = re.fullmatch(r"([0-9]+)[eE]\+?([0-9]+)", value)
        if not match or len(match[1]) > 10 or len(match[2]) > 2:
            return None
        exponent = int(match[2])
        if exponent > 9:
            return None
        result = int(match[1]) * 10**exponent
    return result if 0 < result <= 2**31 - 1 else None


RETAINED_TARGETS = {
    "windows_amd64": ("windows", "amd64"),
    "linux_arm64": ("linux", "arm64"),
    "js_wasm32": ("js", "wasm32"),
    "freestanding_amd64_win64": ("freestanding", "amd64"),
}


def selected_target(flags: list[str], target_os: str | None, target_arch: str | None) -> str | None:
    selected = []
    for flag in flags:
        word = flag[1:] if flag.startswith("--") else flag
        if word.startswith("-target:"):
            selected.append(word[len("-target:"):])
    if len(selected) > 1:
        return None
    name = selected[0] if selected else f"{target_os}_{target_arch}"
    return name if name in RETAINED_TARGETS else None


def checking_options(flags: list[str], target_os: str | None = None,
                     target_arch: str | None = None, source: Path | None = None,
                     thread_warning_proven: bool = False, mode: str = "check") -> tuple[str, str, bytes, list[str]]:
    unsupported = []
    limit = "36"
    limit_seen = False
    seen = set()
    enabled = set()
    vet = set()
    division = None
    location = None
    error_pos_seen = False
    target_seen = False
    features_seen = False
    microarch_seen = False
    definitions = set()
    collection_names = {"base", "core", "vendor", "shared", "system"}
    string_options = bytearray()
    vet_packages_seen = False
    unused_procedures_flag = None
    for flag in flags:
        word = flag[1:] if flag.startswith("--") else flag
        if word in seen:
            unsupported.append(flag)
            continue
        seen.add(word)
        if word.startswith("-target:") and not target_seen:
            target_seen = True
            if word[len("-target:"):] in RETAINED_TARGETS:
                continue
            unsupported.append(flag)
            continue
        if word.startswith("-target-features:") and not features_seen:
            features_seen = True
            features = word[len("-target-features:"):]
            if mode == "run" and re.fullmatch(r"[A-Za-z0-9_+.,-]+", features):
                continue
            unsupported.append(flag)
            continue
        if word.startswith("-microarch:") and not microarch_seen:
            microarch_seen = True
            microarch = word[len("-microarch:"):]
            if mode == "run" and re.fullmatch(r"[A-Za-z0-9_.-]+", microarch):
                continue
            unsupported.append(flag)
            continue
        if word in NEUTRAL_FLAGS or word in CHECK_FLAGS:
            enabled.add(word)
            continue
        if word == "-internal-ignore-panic":
            enabled.add(word)
            continue
        if word.startswith("-error-pos-style:") and not error_pos_seen:
            error_pos_seen = True
            value = word[len("-error-pos-style:"):]
            if value.isascii() and value.lower() in ("odin", "default", "unix"):
                continue
            unsupported.append(flag)
            continue
        if thread_warning_proven and word.startswith("-thread-count:"):
            continue
        if word in ("-no-rtti", "-bedrock", "-disable-non-constant-globals", "-disable-init-fini"):
            enabled.add(word)
            continue
        if word in UNIVERSE_POLICY_FLAGS:
            if (word == "-default-to-nil-allocator" and "-default-to-panic-allocator" in enabled or
                    word == "-default-to-panic-allocator" and "-default-to-nil-allocator" in enabled):
                unsupported.append(flag)
            else:
                enabled.add(word)
            continue
        if word == "-vet-unused-procedures":
            unused_procedures_flag = flag
            continue
        if word in VET_GROUPS or word in VET_INDIVIDUAL:
            vet.update((VET_GROUPS | VET_INDIVIDUAL)[word])
            continue
        if word.startswith("-define:"):
            value = word[len("-define:"):]
            if len(value) > 1 and value[0] == '"' and value[-1] == '"':
                value = value[1:-1]
            name, equal, value = value.partition("=")
            if (equal and value and name != "_" and
                    re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", name) and name not in definitions):
                name_bytes, value_bytes = name.encode("utf-8"), value.encode("utf-8")
                if b"\x00" not in value_bytes and max(len(name_bytes), len(value_bytes)) <= 2**32 - 1:
                    definitions.add(name)
                    string_options += (b"D" + struct.pack("<I", len(name_bytes)) + name_bytes +
                                       struct.pack("<I", len(value_bytes)) + value_bytes)
                    continue
        if word.startswith("-collection:") and source is not None:
            name, equal, path = word[len("-collection:"):].partition("=")
            if (equal and path and "\x00" not in path and name != "_" and name not in collection_names and
                    re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", name)):
                try:
                    resolved = (source / path).resolve()
                    if resolved.is_relative_to(ROOT) and resolved.is_dir():
                        encoded = f"-collection:{name}={resolved}".encode("utf-8")
                        if len(encoded) <= 2**32 - 1:
                            collection_names.add(name)
                            string_options += b"C" + struct.pack("<I", len(encoded)) + encoded
                            continue
                except (OSError, ValueError):
                    pass
        if word.startswith("-custom-attribute:"):
            value = word[len("-custom-attribute:"):]
            if len(value) > 1 and value[0] == '"' and value[-1] == '"':
                value = value[1:-1]
            names = [name.strip(" \t\r\n") for name in value.split(",")]
            names = [name for name in names if name]
            if names and all(re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", name) for name in names):
                for name in names:
                    data = name.encode("utf-8")
                    string_options += b"A" + struct.pack("<I", len(data)) + data
                continue
        if word.startswith("-vet-packages:") and not vet_packages_seen:
            vet_packages_seen = True
            value = word[len("-vet-packages:"):]
            if len(value) > 1 and value[0] == '"' and value[-1] == '"':
                value = value[1:-1]
            names = [name.strip(" \t\r\n") for name in value.split(",")]
            names = [name for name in names if name]
            if names and all(re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", name) for name in names):
                for name in names:
                    data = name.encode("utf-8")
                    string_options += b"V" + struct.pack("<I", len(data)) + data
                continue
            vet_packages_seen = False
        division_prefix = "-integer-division-by-zero:"
        if word.startswith(division_prefix) and division is None:
            mode = word[len(division_prefix):].lower()
            if mode in DIVISION_MODES:
                division = mode
                continue
        location_prefix = "-source-code-locations:"
        if word.startswith(location_prefix) and location is None:
            mode = word[len(location_prefix):]
            if mode in LOCATION_MODES:
                location = mode
                continue
        prefix = "-max-error-count:"
        if word.startswith(prefix) and not limit_seen:
            value = word[len(prefix):]
            number = positive_error_limit(value)
            if number is not None:
                limit = str(number)
                limit_seen = True
                continue
        unsupported.append(flag)
    if unused_procedures_flag is not None:
        if vet_packages_seen:
            vet.add("unused-procedures")
        else:
            unsupported.append(unused_procedures_flag)
    selected = selected_target(flags, target_os, target_arch)
    selected_os = RETAINED_TARGETS[selected][0] if selected else target_os
    if "-no-rtti" in enabled and "-bedrock" not in enabled and selected_os and selected_os != "freestanding":
        enabled.remove("-no-rtti")
        unsupported.append("-no-rtti")
    bits = "".join("1" if flag in enabled else "0" for flag in CHECK_FLAGS)
    bits += "".join("1" if name in vet else "0" for name in VET_FLAGS)
    bits += "1" if "-no-rtti" in enabled or "-bedrock" in enabled else "0"
    bits += "".join("1" if mode == division else "0" for mode in DIVISION_MODES)
    bits += "".join("1" if mode == location else "0" for mode in LOCATION_MODES)
    bits += "".join("1" if flag in enabled else "0" for flag in UNIVERSE_POLICY_FLAGS)
    bits += "".join("1" if flag in enabled else "0" for flag in
                    ("-bedrock", "-disable-non-constant-globals", "-disable-init-fini"))
    return bits, limit, bytes(string_options), unsupported


def microarchitecture_defaults(output: str, architecture: str, microarchitecture: str) -> str | None:
    try:
        _, implied = feature_list(output, architecture)
    except ToolError:
        return None
    if set(implied) != {microarchitecture}:
        return None
    return ",".join(sorted(implied[microarchitecture]))


def native_microarchitecture_defaults(output: str) -> str | None:
    matches = re.findall(r"(?m)^\[DEBUG\] Default microarch features: ([^\r\n]+)\r?$", output)
    if len(matches) != 1:
        return None
    states = {}
    for item in matches[0].split(","):
        if not re.fullmatch(r"[+-][A-Za-z0-9_.-]+", item):
            return None
        states[item[1:]] = item[0] == "+"
    return ",".join(sorted(name for name, enabled in states.items() if enabled))


def reference_microarchitecture_defaults(reference: Path, source: Path, target: str,
                                         architecture: str, microarchitecture: str,
                                         env: dict, timeout: int, scratch: Path | None = None,
                                         evidence: Path | None = None) -> str | None:
    if microarchitecture.lower() == "native":
        if scratch is None:
            return None
        scratch.write_text("package main\n?\n", encoding="utf-8", newline="\n")
        try:
            result = capture([str(reference), "build", str(scratch), "-file", f"-target:{target}",
                              "-microarch:native", "-show-debug-messages",
                              f"-out:{scratch.with_suffix('.exe')}"], cwd=ROOT, env=env, timeout=timeout)
        finally:
            scratch.unlink(missing_ok=True)
    else:
        result = capture([str(reference), "build", str(source), f"-target:{target}",
                          f"-microarch:{microarchitecture}", "-target-features:?"], cwd=ROOT, env=env, timeout=timeout)
    if evidence is not None:
        write_json(evidence, result)
    if result["error"]:
        raise ToolError(result["error"])
    code = result["exit_code"]
    if code is not None and code & 0xFFFFFFFF in {0x80000003, 0xC0000005, 0xC000012D, 0xC0000142, 0xC0000409}:
        raise ToolError(f"Reference feature query exited with {code}.")
    if code != 1:
        return None
    try:
        output = (stream(result, "stdout") + stream(result, "stderr")).decode("utf-8")
    except UnicodeDecodeError:
        return None
    if microarchitecture.lower() == "native":
        return native_microarchitecture_defaults(output)
    return microarchitecture_defaults(output, architecture, microarchitecture)


def selected_error_pos_style(flags: list[str], environment: dict) -> str | None:
    value = environment.get("ODIN_ERROR_POS_STYLE", "")
    if not value.isascii():
        return None
    value = value.strip(" \t\r\n")
    if value in ("", "default", "odin"):
        style = "default"
    elif value in ("unix", "gcc", "clang", "llvm"):
        style = "unix"
    else:
        return None
    for flag in flags:
        word = flag[1:] if flag.startswith("--") else flag
        if not word.startswith("-error-pos-style:"):
            continue
        value = word[len("-error-pos-style:"):]
        if value.isascii() and value.lower() in ("odin", "default", "unix"):
            style = "unix" if value.lower() == "unix" else "default"
    return style


def syntax_kinds() -> list[str]:
    text = (ROOT / "src" / "syntax" / "contracts.odin").read_text(encoding="utf-8")
    match = re.search(r"(?m)^Kind :: enum \{\s*(.*?)^\}", text, re.S)
    if not match:
        raise ToolError("Cannot read the syntax kind vocabulary.")
    names = [name.strip() for name in match.group(1).split(",") if name.strip()]
    if not names or any(not re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", name) for name in names):
        raise ToolError("The syntax kind vocabulary has an unexpected format.")
    return names


def uncovered_owner(stage: int, kind: str) -> str:
    if stage == 0:
        return "decl"
    if stage in {3, 6}:
        return "decl_or_expr"
    if stage == 5:
        if kind == "Foreign_Block_Declaration":
            return "decl"
        if kind == "Field_Declaration":
            return "core_or_decl"
        if kind in {"Call_Expression", "Identifier_Expression", "Name",
                    "Procedure_Expression", "Value_Declaration"}:
            return "decl_or_expr"
        return "unattributed_resolution"
    if stage == 7:
        return "stmt_or_expr"
    return "compose"


def decode_result(data: bytes, kinds: list[str]) -> dict:
    if len(data) < HEADER.size:
        raise ToolError("The retained probe returned a truncated record.")
    status, stage, kind, start, end, file_id, builtin, is_builtin = HEADER.unpack_from(data)
    if status == 4:
        if any((stage, kind, start, end, file_id, builtin, is_builtin)) or len(data) != HEADER.size:
            raise ToolError("The retained probe returned an invalid configuration record.")
        return {"status": "uncovered", "construct": "Checking_Options", "owner": "compose",
                "source": None, "tool_failure": False}
    if status == 3:
        if any((stage, kind, start, end, file_id, builtin, is_builtin)):
            raise ToolError("The retained probe returned an invalid checked record.")
        payload = data[HEADER.size:]
        if len(payload) < 8:
            raise ToolError("The retained probe returned truncated checked diagnostics.")
        exit_code, stdout_len = struct.unpack_from("<iI", payload)
        if exit_code not in (0, 1) or stdout_len > len(payload) - 8:
            raise ToolError("The retained probe returned an invalid stdout length.")
        return {"status": "covered", "exit_code": exit_code,
                "stdout": payload[8:8 + stdout_len], "stderr": payload[8 + stdout_len:]}
    if status == 5:
        payload = data[HEADER.size:]
        if (stage != 9 or kind >= len(kinds) or end < start or not file_id or builtin or is_builtin
                or len(payload) < 20):
            raise ToolError("The retained probe returned an invalid obligation record.")
        lengths = struct.unpack_from("<IIIII", payload)
        path_size, name_size, file_size, procedure_size, line = lengths
        if not all(lengths) or sum(lengths[:4]) != len(payload) - 20:
            raise ToolError("The retained probe returned an invalid obligation payload.")
        offset = 20
        values = []
        try:
            for size in lengths[:4]:
                values.append(payload[offset:offset + size].decode("utf-8"))
                offset += size
        except UnicodeDecodeError as error:
            raise ToolError("The retained probe returned a non-UTF-8 obligation.") from error
        path, name, origin_file, origin_procedure = values
        if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", name):
            raise ToolError("The retained probe returned an invalid obligation name.")
        return {"status": "uncovered", "construct": name, "obligation": name, "stage": stage,
                "source": path, "file": file_id, "start": start, "end": end, "owner": "compose",
                "origin_file": origin_file, "origin_procedure": origin_procedure,
                "origin_line": line, "tool_failure": False}
    if status not in (0, 2) or kind >= len(kinds) or end < start or is_builtin not in (0, 1):
        raise ToolError("The retained probe returned an invalid record.")
    if bool(builtin) != bool(is_builtin) or (status != 0 and is_builtin):
        raise ToolError("The retained probe returned an invalid builtin identity.")
    try:
        path = data[HEADER.size:].decode("utf-8")
    except UnicodeDecodeError as error:
        raise ToolError("The retained probe returned a non-UTF-8 source path.") from error
    if bool(file_id) != bool(path):
        raise ToolError("The retained probe returned inconsistent source identity.")
    construct = (f"Builtin#{builtin}" if is_builtin else kinds[kind]) if status == 0 else "Graph_Failure"
    owner = "builtins" if is_builtin else uncovered_owner(stage, construct) if status == 0 else "compose"
    return {"status": "uncovered", "construct": construct, "stage": stage,
            "source": path or None, "file": file_id, "start": start, "end": end,
            "owner": owner, "tool_failure": status == 2}


def decode_body_census(data: bytes, kinds: list[str]) -> list[dict]:
    if len(data) < 9 or data[:5] != b"THBC2":
        raise ToolError("The body census returned an invalid header.")
    count, = struct.unpack_from("<I", data, 5)
    offset = 9
    records = []
    for _ in range(count):
        if len(data) - offset < BODY_RECORD.size:
            raise ToolError("The body census returned a truncated record.")
        (status, stage, kind, start, end, file_id, builtin, is_builtin, line, column, diagnostics,
         path_size, name_size, owner, origin_file_size, origin_procedure_size, origin_line) = BODY_RECORD.unpack_from(data, offset)
        offset += BODY_RECORD.size
        if (status not in (0, 1) or stage != 7 or kind >= len(kinds) or end < start
                or not file_id or is_builtin not in (0, 1) or bool(builtin) != bool(is_builtin)
                or (status == 1 and (not diagnostics or is_builtin)) or not line or not column
                or owner != (2 if is_builtin else 1)
                or (status == 0 and not (origin_file_size and origin_procedure_size and origin_line))
                or (status == 1 and (origin_file_size or origin_procedure_size or origin_line))
                or not path_size or not name_size
                or path_size + name_size + origin_file_size + origin_procedure_size > len(data) - offset):
            raise ToolError("The body census returned an invalid record.")
        try:
            path = data[offset:offset + path_size].decode("utf-8")
            name = data[offset + path_size:offset + path_size + name_size].decode("utf-8")
            origin_start = offset + path_size + name_size
            origin_file = data[origin_start:origin_start + origin_file_size].decode("utf-8")
            origin_procedure = data[origin_start + origin_file_size:origin_start + origin_file_size + origin_procedure_size].decode("utf-8")
        except UnicodeDecodeError as error:
            raise ToolError("The body census returned invalid UTF-8.") from error
        offset += path_size + name_size + origin_file_size + origin_procedure_size
        if os.name == "nt":
            path = path.replace("/", "\\")
            origin_file = origin_file.replace("/", "\\")
        construct = f"Builtin#{builtin}" if is_builtin else kinds[kind]
        records.append({"status": "diagnostic" if status else "uncovered", "stage": stage,
                        "construct": construct, "owner": "builtins" if owner == 2 else "stmt_or_expr",
                        "source": path, "line": line, "column": column, "start": start, "end": end,
                        "file": file_id, "procedure": name, "diagnostic_count": diagnostics,
                        "origin_file": origin_file, "origin_procedure": origin_procedure, "origin_line": origin_line})
    if offset != len(data):
        raise ToolError("The body census returned trailing data.")
    return records


def format_body_census(records: list[dict]) -> str:
    stops = [record for record in records if record["status"] == "uncovered"]
    lines = [f"Body stops: {len(stops)}; bodies with diagnostics: {len(records) - len(stops)}",
             "", "By origin:"]
    origins = Counter((record["origin_file"], record["origin_procedure"], record["origin_line"]) for record in stops)
    for (file, procedure, line), count in sorted(origins.items(), key=lambda item: (-item[1], item[0])):
        lines.append(f"  {procedure}:{line} ({Path(file).name}): {count}")
        examples = [record for record in stops if (record["origin_file"], record["origin_procedure"], record["origin_line"]) == (file, procedure, line)]
        for record in examples[:5]:
            lines.append(f"    {record['source']}:{record['line']}:{record['column']}  "
                         f"{record['procedure']}  {record['construct']}  owner={record['owner']}")
    lines.extend(["", "By construct:"])
    constructs = Counter(record["construct"] for record in stops)
    for kind, count in sorted(constructs.items(), key=lambda item: (-item[1], item[0])):
        lines.append(f"  {kind}: {count}")
        for record in [entry for entry in stops if entry["construct"] == kind][:5]:
            lines.append(f"    {record['source']}:{record['line']}:{record['column']}  "
                         f"{record['procedure']}  {record['origin_procedure']}:{record['origin_line']}")
    return "\n".join(lines)


def body_census(args: argparse.Namespace, config: dict, probe: Path, reference: Path) -> int:
    output = args.output.resolve()
    if not output.is_relative_to((ROOT / "build").resolve()):
        raise ToolError("Coverage output must be inside build.")
    output.mkdir(parents=True, exist_ok=True)
    binary, census_file = output / "result.bin", output / "body-census.bin"
    binary.unlink(missing_ok=True)
    census_file.unlink(missing_ok=True)
    env = {key: value for key, value in os.environ.items() if not key.startswith("THOR_M3_")}
    env.update(config["environment"])
    reference_info = fingerprint(reference, config["reference"], config, env)
    bits, limit, _, unsupported = checking_options([], args.target_os, args.target_arch)
    if unsupported:
        raise ToolError("Cannot construct the default checking options.")
    env.update(THOR_M3_ROOT=str(args.library_root.resolve()), THOR_M3_INPUT=str(args.body_census.resolve()),
               THOR_M3_SUFFIX=config["source_suffix"], THOR_M3_OS=args.target_os, THOR_M3_ARCH=args.target_arch,
               THOR_M3_OUTPUT=str(binary), THOR_M3_BODY_CENSUS=str(census_file), THOR_M3_OPTIONS=bits,
               THOR_M3_ERROR_LIMIT=limit, THOR_M3_ERROR_POS_STYLE="default", THOR_M3_PANIC_POLICY="report",
               THOR_M3_JSON_ERRORS="0", THOR_M3_REFERENCE_SHA256=reference_info["sha256"])
    if args.intrinsics_profile is not None:
        env["THOR_M3_INTRINSICS_PROFILE"] = args.intrinsics_profile
    try:
        completed = measured_probe([str(probe)], cwd=ROOT, env=env, timeout=args.census_timeout)
    except subprocess.TimeoutExpired as error:
        raise ToolError(f"Body census timed out after {args.census_timeout} seconds.") from error
    if completed.returncode != 0 or not binary.is_file() or not census_file.is_file():
        raise ToolError("Body census probe failed: " + completed.stderr.decode("utf-8", errors="replace"))
    kinds = syntax_kinds()
    result = decode_result(binary.read_bytes(), kinds)
    if result["status"] not in ("uncovered", "covered") or result.get("tool_failure"):
        raise ToolError("Body census did not reach semantic checking.")
    records = decode_body_census(census_file.read_bytes(), kinds)
    print(f"Input: {args.body_census.resolve()}")
    print(f"Library root: {args.library_root.resolve()}")
    version = stream(reference_info["version"], "stdout").decode("utf-8", errors="replace").strip()
    print(f"Reference: {version} SHA-256 {reference_info['sha256']}")
    print(f"Probe SHA-256: {digest(probe)}; target: {args.target_os}_{args.target_arch}; "
          f"intrinsics profile: {args.intrinsics_profile}")
    if result["status"] == "uncovered" and result["stage"] < 7:
        location = result["source"]
        if location:
            if os.name == "nt":
                location = location.replace("/", "\\")
            data = Path(location).read_bytes()
            if result["start"] > len(data):
                raise ToolError("The first stop is outside its source file.")
            prefix = data[:result["start"]].decode("utf-8")
            location = f"{location}:{prefix.count(chr(10)) + 1}:{len(prefix.rsplit(chr(10), 1)[-1]) + 1}"
        print(f"Body census not reached: stage={result['stage']} construct={result['construct']} "
              f"location={location} offset={result['start']}")
        return 1
    if result["status"] == "uncovered" and result["stage"] == 7 and not records:
        raise ToolError("The body census omitted the first body stop.")
    print(format_body_census(records))
    return 0


def compare_diagnostics(candidate: dict, reference: dict, source: Path, output: Path) -> list[str]:
    if reference["error"] or reference["exit_code"] not in (0, 1):
        raise ToolError(f"Reference compilation failed to complete: {reference['error'] or reference['exit_code']}")
    failures = []
    if candidate["exit_code"] != reference["exit_code"]:
        failures.append("exit status differs")
    for channel in ("stdout", "stderr"):
        roots = [(source, b"<source>"), (output, b"<output>")]
        if normalized(candidate[channel], roots) != normalized(stream(reference, channel), roots):
            failures.append(f"{channel} differs")
    return failures


def argument_rejection(probe: Path, flags: list[str], env: dict, timeout: int,
                       memory: dict | None = None) -> dict | None:
    if any("\n" in flag or "\x00" in flag for flag in flags):
        return None
    encoded = "\n".join(flags)
    if len(encoded.encode("utf-8")) >= 32768:
        return None
    env = {**env, "THOR_M3_CLI_FLAGS": encoded}
    try:
        completed = measured_probe([str(probe)], cwd=ROOT, env=env, timeout=timeout, memory=memory)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise ToolError(f"Argument probe failed: {error}") from error
    if completed.returncode != 0:
        raise ToolError("Argument probe failed: " + completed.stderr.decode("utf-8", errors="replace"))
    if completed.stdout == b"0":
        return None
    if completed.stdout.startswith(b"2") and len(completed.stdout) > 1:
        return {"status": "warning", "stderr": completed.stdout[1:]}
    if not completed.stdout.startswith(b"1") or len(completed.stdout) == 1:
        raise ToolError("Argument probe returned an invalid record.")
    return {"status": "covered", "exit_code": 1, "stdout": b"", "stderr": completed.stdout[1:]}


def collection_rejection(flags: list[str], source: Path) -> dict | None:
    seen = {}
    errors = bytearray()
    collection_failed = False
    for flag in flags:
        word = flag[1:] if flag.startswith("--") else flag
        if not word.startswith("-collection:"):
            continue
        if collection_failed:
            errors.extend(b"Previous flag set: 'collection'\n")
            continue
        name, equal, path = word[len("-collection:"):].partition("=")
        if (not equal or not path or "\x00" in path or name in {"base", "core", "vendor", "shared", "system", "_"} or
                not re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", name)):
            return None
        if name in seen:
            message = f"Library collection '{name}' already exists with path '{seen[name]}'\n"
            errors.extend(message.encode("utf-8"))
            collection_failed = True
            continue
        try:
            absolute = Path(os.path.abspath(source / path))
            resolved = absolute.resolve()
            if absolute != resolved or not resolved.is_relative_to(ROOT):
                return None
            try:
                is_directory = stat.S_ISDIR(absolute.stat().st_mode)
            except (FileNotFoundError, NotADirectoryError):
                is_directory = False
            if not is_directory:
                message = f"Library collection '{name}' path must be a directory, got '{absolute.as_posix()}'\n"
                errors.extend(message.encode("utf-8"))
                collection_failed = True
                continue
        except (OSError, ValueError):
            return None
        seen[name] = path
    return {"status": "covered", "exit_code": 1, "stdout": b"", "stderr": bytes(errors)} if errors else None


def windows_no_rtti_rejection(unsupported: list[str], target_os: str, target_arch: str,
                              library: Path, environment: dict, warning: bytes) -> dict | None:
    if (target_os, target_arch) != ("windows", "amd64") or len(unsupported) != 1:
        return None
    if unsupported[0] not in ("-no-rtti", "--no-rtti"):
        return None
    root = environment.get("ODIN_ROOT", "")
    if root and (root[-1] in "/\\" or not Path(root).is_absolute()):
        return None
    try:
        if not (Path(root) if root else library).is_dir():
            return None
    except (OSError, ValueError):
        return None
    message = b"-no-rtti is only allowed on freestanding targets or '-bedrock'\n"
    return {"status": "covered", "exit_code": 1, "stdout": b"", "stderr": warning + message}


def evaluate(case: dict, *, probe: Path, reference: Path, root: Path, output: Path,
             config: dict, kinds: list[str], target_os: str, target_arch: str,
             arguments_probe: Path | None = None, intrinsics_profile: str | None = None,
             reference_sha256: str | None = None) -> dict:
    record = {"id": case["id"], "probe_memory": {
        "graph": new_probe_memory(), "arguments": new_probe_memory(),
    }}
    source = ROOT / "tests" / "corpus" / case["path"]
    selected = selected_target(case["flags"], target_os, target_arch)
    if selected:
        target_os, target_arch = RETAINED_TARGETS[selected]
    bits, limit, string_options, unsupported = checking_options(
        case["flags"], target_os, target_arch, source, mode=case["mode"])
    library = source / case["library_root"] if "library_root" in case else root
    binary = output / "records" / f"{case['id']}.bin"
    binary.unlink(missing_ok=True)
    env = os.environ.copy()
    env.update(config["environment"])
    env.pop("THOR_M3_BODY_CENSUS", None)
    env.pop("THOR_M3_BASE_FEATURES", None)
    env.pop("THOR_M3_INTRINSICS_PROFILE", None)
    if intrinsics_profile is not None:
        env["THOR_M3_INTRINSICS_PROFILE"] = intrinsics_profile
    error_pos_style = selected_error_pos_style(case["flags"], env)
    if error_pos_style is None:
        return {**record, "status": "uncovered", "construct": "Checking_Options",
                "owner": "compose", "flags": ["ODIN_ERROR_POS_STYLE"], "source": None, "tool_failure": False}
    argument_warning = b""
    if unsupported:
        result = None
        if arguments_probe is not None and case["mode"] == "check":
            try:
                result = argument_rejection(arguments_probe, case["flags"], env,
                                            config["timeouts"]["compile_seconds"], record["probe_memory"]["arguments"])
            except ToolError as error:
                return {**record, "status": "uncovered", "construct": "Probe_Failure",
                        "tool_failure": True, "detail": str(error)}
            if result is not None and result["status"] == "covered":
                for flag in case["flags"]:
                    if not flag.lstrip("-").startswith("thread-count:") or flag.lstrip("-") == "thread-count:1":
                        continue
                    try:
                        thread = argument_rejection(arguments_probe, [flag], env, config["timeouts"]["compile_seconds"],
                                                    record["probe_memory"]["arguments"])
                    except ToolError as error:
                        return {**record, "status": "uncovered", "construct": "Probe_Failure",
                                "tool_failure": True, "detail": str(error)}
                    if thread is not None and thread["status"] == "warning":
                        return {**record, "status": "uncovered", "construct": "Checking_Options",
                                "owner": "compose", "flags": unsupported, "source": None, "tool_failure": False}
                if len(unsupported) > 1 and any(flag.lstrip("-").startswith("collection:") for flag in unsupported):
                    return {**record, "status": "uncovered", "construct": "Checking_Options",
                            "owner": "compose", "flags": unsupported, "source": None, "tool_failure": False}
            if (result is None and all(flag.lstrip("-").startswith("collection:") for flag in unsupported)
                    and all("\n" not in flag and "\x00" not in flag for flag in case["flags"])
                    and len("\n".join(case["flags"]).encode("utf-8")) < 32768):
                environment_root = env.get("ODIN_ROOT", "")
                if (not environment_root or environment_root[-1] not in "/\\") and (
                        Path(environment_root).is_dir() if environment_root else library.is_dir()):
                    result = collection_rejection(case["flags"], source)
        if result is not None and result["status"] == "warning":
            argument_warning = result["stderr"]
            bits, limit, string_options, unsupported = checking_options(
                case["flags"], target_os, target_arch, source, thread_warning_proven=True, mode=case["mode"])
            result = None
        if (result is None and arguments_probe is not None
                and any(flag in ("-no-rtti", "--no-rtti") for flag in unsupported)):
            threads = [flag for flag in case["flags"] if flag.lstrip("-").startswith("thread-count:")]
            if len(threads) == 1:
                try:
                    thread = argument_rejection(arguments_probe, threads, env, config["timeouts"]["compile_seconds"],
                                                record["probe_memory"]["arguments"])
                except ToolError as error:
                    return {**record, "status": "uncovered", "construct": "Probe_Failure",
                            "tool_failure": True, "detail": str(error)}
                if thread is not None and thread["status"] == "warning":
                    argument_warning = thread["stderr"]
                    bits, limit, string_options, unsupported = checking_options(
                        case["flags"], target_os, target_arch, source, thread_warning_proven=True, mode=case["mode"])
        if (result is None and arguments_probe is not None and case["mode"] == "check"
                and all("\n" not in flag and "\x00" not in flag for flag in case["flags"])
                and len("\n".join(case["flags"]).encode("utf-8")) < 32768):
            result = windows_no_rtti_rejection(unsupported, target_os, target_arch, library, env, argument_warning)
        if result is None and unsupported:
            return {**record, "status": "uncovered", "construct": "Checking_Options",
                    "owner": "compose", "flags": unsupported, "source": None, "tool_failure": False}
        if result is not None:
            binary.write_bytes(HEADER.pack(3, 0, 0, 0, 0, 0, 0, 0) +
                               struct.pack("<iI", result["exit_code"], 0) + result["stderr"])
    if not unsupported:
        microarchitecture = next((flag.lstrip("-")[len("microarch:"):] for flag in case["flags"]
                                  if flag.lstrip("-").startswith("microarch:")), None)
        if microarchitecture is not None:
            if selected is None or reference_sha256 is None:
                return {**record, "status": "uncovered", "construct": "Checking_Options",
                        "owner": "compose", "flags": [f"-microarch:{microarchitecture}"],
                        "source": None, "tool_failure": False}
            try:
                defaults = reference_microarchitecture_defaults(
                    reference, source, selected, target_arch, microarchitecture, env,
                    config["timeouts"]["compile_seconds"],
                    output / "records" / f"{case['id']}-microarch{config['source_suffix']}",
                    output / "records" / f"{case['id']}-microarch-query.json")
            except (ToolError, OSError) as error:
                return {**record, "status": "uncovered", "construct": "Reference_Failure",
                        "tool_failure": True, "detail": str(error)}
            if defaults is None:
                return {**record, "status": "uncovered", "construct": "Checking_Options",
                        "owner": "compose", "flags": [f"-microarch:{microarchitecture}"],
                        "source": None, "tool_failure": False}
            env["THOR_M3_BASE_FEATURES"] = "1" + defaults
        env.update(THOR_M3_ROOT=str(library), THOR_M3_INPUT=str(source),
                   THOR_M3_SUFFIX=config["source_suffix"], THOR_M3_OS=target_os,
                   THOR_M3_ARCH=target_arch, THOR_M3_OUTPUT=str(binary),
                   THOR_M3_OPTIONS=bits, THOR_M3_ERROR_LIMIT=limit,
                   THOR_M3_ERROR_POS_STYLE=error_pos_style,
                   THOR_M3_PANIC_POLICY="ignore" if any(
                       flag in ("-internal-ignore-panic", "--internal-ignore-panic")
                       for flag in case["flags"]) else "report",
                   THOR_M3_JSON_ERRORS="1" if any(flag in ("-json-errors", "--json-errors") for flag in case["flags"]) else "0")
        if selected:
            env["THOR_M3_TARGET"] = selected
        else:
            env.pop("THOR_M3_TARGET", None)
        env.pop("THOR_M3_TARGET_FEATURES", None)
        env.pop("THOR_M3_REFERENCE_SHA256", None)
        if reference_sha256 is not None:
            env["THOR_M3_REFERENCE_SHA256"] = reference_sha256
        for flag in case["flags"]:
            word = flag[1:] if flag.startswith("--") else flag
            if word.startswith("-target-features:"):
                env["THOR_M3_TARGET_FEATURES"] = word[len("-target-features:"):].lower()
        if string_options:
            options_file = output / "records" / f"{case['id']}-options.bin"
            options_file.write_bytes(string_options)
            env["THOR_M3_STRING_OPTIONS"] = str(options_file)
        else:
            env.pop("THOR_M3_STRING_OPTIONS", None)
        try:
            completed = measured_probe([str(probe)], cwd=ROOT, env=env,
                                       timeout=config["timeouts"]["compile_seconds"],
                                       memory=record["probe_memory"]["graph"])
        except (OSError, subprocess.TimeoutExpired) as error:
            return {**record, "status": "uncovered", "construct": "Probe_Failure",
                    "tool_failure": True, "detail": str(error)}
        if completed.returncode != 0 or not binary.is_file():
            return {**record, "status": "uncovered", "construct": "Probe_Failure",
                    "tool_failure": True, "detail": completed.stderr.decode("utf-8", errors="replace")}
        try:
            result = decode_result(binary.read_bytes(), kinds)
        except ToolError as error:
            return {**record, "status": "uncovered", "construct": "Probe_Failure",
                    "tool_failure": True, "detail": str(error)}
        if argument_warning:
            (output / "records" / f"{case['id']}-argument-warning.bin").write_bytes(argument_warning)
            if result["status"] == "covered":
                result["stderr"] = argument_warning + result["stderr"]
    if result["status"] != "covered":
        return {**record, **result}
    kind = "build_arguments" if case["mode"] == "run" else "check_arguments"
    artifact = output / "records" / f"{case['id']}.exe"
    args = [str(reference)] + command(config["reference"][kind], source=source,
                                      output=artifact, flags=case["flags"])
    if "library_root" in case:
        env["ODIN_ROOT"] = str(library)
    actual = capture(args, cwd=source, env=env, timeout=config["timeouts"]["compile_seconds"])
    write_json(output / "records" / f"{case['id']}-reference.json", actual)
    try:
        failures = compare_diagnostics(result, actual, source, output)
        expected_case = {**case, "mode": "check"}
        expected_case.pop("runtime", None)
        expected_failures = expectations(expected_case, {"compile": actual})
        if expected_failures:
            if failures:
                return {**record, "status": "covered_mismatch", "differences": failures,
                        "construct": "Reference_Failure", "tool_failure": True,
                        "detail": "Reference did not satisfy case expectations: " + "; ".join(expected_failures)}
            raise ToolError("Reference did not satisfy case expectations: " + "; ".join(expected_failures))
    except ToolError as error:
        return {**record, "status": "uncovered", "construct": "Reference_Failure",
                "tool_failure": True, "detail": str(error)}
    return {**record, "status": "covered_mismatch" if failures else "covered_match", "differences": failures}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--probe", required=True, type=Path)
    parser.add_argument("--arguments-probe", type=Path)
    parser.add_argument("--reference", type=Path)
    parser.add_argument("--library-root", required=True, type=Path)
    parser.add_argument("--target-os", required=True)
    parser.add_argument("--target-arch", required=True)
    parser.add_argument("--case-list", type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--jobs", type=int, default=1)
    parser.add_argument("--intrinsics-profile", choices=("00", "01", "10", "11"),
                        help="Attest selected-reference atomic-order and fast-math profiles, respectively.")
    parser.add_argument("--body-census", type=Path, help="Census procedure body stops for this input instead of the corpus.")
    parser.add_argument("--census-timeout", type=int, default=300)
    args = parser.parse_args()
    if args.jobs < 1 or args.jobs > 4:
        raise ToolError("Use between one and four coverage jobs.")
    if args.census_timeout <= 0:
        raise ToolError("The census timeout must be positive.")
    config = load_config()
    if args.body_census:
        return body_census(args, config, executable(args.probe), reference_executable(config, args.reference))
    output = args.output.resolve()
    if not output.is_relative_to((ROOT / "build").resolve()):
        raise ToolError("Coverage output must be inside build.")
    cases = load_cases(ROOT / "tests" / "corpus" / "manifest.json", config["source_suffix"])
    if args.case_list:
        names, _ = read_case_list(args.case_list)
        selected = set(names)
        unknown = selected - {case["id"] for case in cases}
        if unknown:
            raise ToolError(f"Unknown corpus cases: {', '.join(sorted(unknown))}.")
        cases = [case for case in cases if case["id"] in selected]
    probe = executable(args.probe)
    arguments_probe = executable(args.arguments_probe) if args.arguments_probe else None
    reference = reference_executable(config, args.reference)
    kinds = syntax_kinds()
    (output / "records").mkdir(parents=True, exist_ok=True)
    env = {**os.environ, **config["environment"]}
    report = {"manifest_sha256": digest(ROOT / "tests" / "corpus" / "manifest.json"),
              "probe_sha256": digest(probe),
              "arguments_probe_sha256": digest(arguments_probe) if arguments_probe else None,
              "reference": fingerprint(reference, config["reference"], config, env),
              "intrinsics_profile": args.intrinsics_profile,
              "target": {"os": args.target_os, "arch": args.target_arch}, "cases": []}
    write_json(output / "report.json", report)
    def run(case: dict) -> dict:
        return evaluate(case, probe=probe, reference=reference, root=args.library_root.resolve(),
                        output=output, config=config, kinds=kinds,
                        target_os=args.target_os, target_arch=args.target_arch, arguments_probe=arguments_probe,
                        intrinsics_profile=args.intrinsics_profile, reference_sha256=report["reference"]["sha256"])
    with (output / "cases.jsonl").open("w", encoding="utf-8", newline="\n") as evidence:
        with ThreadPoolExecutor(max_workers=args.jobs) as executor:
            for record in executor.map(run, cases):
                report["cases"].append(record)
                evidence.write(json.dumps(record, ensure_ascii=False) + "\n")
                evidence.flush()
                print(f"{record['id']}: {record['status']} {record.get('construct', '')}", flush=True)
    report["summary"] = dict(Counter(record["status"] for record in report["cases"]))
    report["uncovered_constructs"] = dict(Counter(record["construct"] for record in report["cases"]
                                                  if record["status"] == "uncovered").most_common())
    owners = Counter((record["owner"], record["construct"]) for record in report["cases"]
                     if record["status"] == "uncovered" and not record.get("tool_failure"))
    report["uncovered_by_owner"] = [{"owner": owner, "construct": construct, "cases": count}
                                     for (owner, construct), count in owners.most_common(15)]
    report["tool_failures"] = sum(bool(record.get("tool_failure")) for record in report["cases"])
    report["covered_mismatches"] = [
        {"id": record["id"], "differences": record["differences"]}
        for record in report["cases"] if record["status"] == "covered_mismatch"
    ]
    write_json(output / "report.json", report)
    print(json.dumps({key: report[key] for key in ("summary", "covered_mismatches", "uncovered_constructs",
                                                   "uncovered_by_owner", "tool_failures")}, indent=2))
    return 0 if report["tool_failures"] == 0 and not report["covered_mismatches"] else 1


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ToolError, ValueError) as error:
        print(f"retained coverage: {error}", file=sys.stderr)
        sys.exit(1)
