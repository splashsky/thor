"""List reference checker diagnostic and vet call-site candidates."""

from __future__ import annotations

import argparse
from bisect import bisect_right
import hashlib
import json
import os
from pathlib import Path
import re
import sys

from common import ROOT, ToolError, capture, digest, load_config, real_executable, reference_executable, stream


SITE = re.compile(
    r"\b(?P<name>error_line|error|warning|(?=[A-Za-z_])[A-Za-z_0-9]*?(?:vet|style)[A-Za-z_0-9]*)\s*\("
    r"|\b(?P<flag>VetFlag_[A-Za-z_0-9]+)\b",
    re.IGNORECASE,
)
RAW_OPEN = re.compile(r'R"([^\s()\\]{0,16})\(')


def mask_noncode(text: str) -> str:
    chars = list(text)

    def mask(start: int, end: int) -> None:
        for at in range(start, end):
            if text[at] not in "\r\n":
                chars[at] = " "

    i = 0
    while i < len(text):
        if text.startswith("//", i):
            end = i + 2
            while end < len(text):
                if text[end] == "\n":
                    previous = end - 1
                    if previous >= i and text[previous] == "\r":
                        previous -= 1
                    if previous < i or text[previous] != "\\":
                        break
                end += 1
            mask(i, end)
            i = end
        elif text.startswith("/*", i):
            end = text.find("*/", i + 2)
            if end < 0:
                raise ToolError("Unclosed C++ block comment.")
            end += 2
            mask(i, end)
            i = end
        elif text.startswith('R"', i):
            opener = RAW_OPEN.match(text, i)
            if opener is None:
                raise ToolError("Invalid C++ raw string delimiter.")
            closing = ")" + opener.group(1) + '"'
            end = text.find(closing, opener.end())
            if end < 0:
                raise ToolError("Unclosed C++ raw string.")
            end += len(closing)
            mask(i, end)
            i = end
        elif text[i] in ('"', "'") and not (
            text[i] == "'" and i > 0 and i + 1 < len(text)
            and text[i - 1].isdigit() and text[i + 1].isdigit()
        ):
            quote = text[i]
            end = i + 1
            while end < len(text) and text[end] != quote:
                end += 2 if text[end] == "\\" else 1
            if end >= len(text):
                raise ToolError("Unclosed C++ string or character literal.")
            end += 1
            mask(i, end)
            i = end
        else:
            i += 1
    return "".join(chars)


def scan_text(text: str, filename: str) -> list[dict]:
    masked = mask_noncode(text)
    starts = [0] + [index + 1 for index, value in enumerate(text) if value == "\n"]
    sites = []
    for match in SITE.finditer(masked):
        line = bisect_right(starts, match.start())
        column = len(text[starts[line - 1]:match.start()].encode("utf-8")) + 1
        name = match.group("name") or match.group("flag")
        kind = "vet_flag" if match.group("flag") else (
            name.lower() if name.lower() in {"error", "warning", "error_line"} else "vet_style")
        sites.append({"file": filename, "line": line, "column": column, "kind": kind, "name": name})
    return sites


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", required=True, type=Path)
    parser.add_argument("--reference", help="Selected reference executable")
    parser.add_argument("--output", type=Path, help="Output JSON inside build")
    args = parser.parse_args()
    files = sorted(args.source_root.glob("check*.cpp"))
    if not files:
        raise ToolError("No reference checker source files were found.")
    config = load_config()
    reference = reference_executable(config, args.reference)
    env = {**os.environ, **config["environment"]}
    version = capture([str(reference)] + config["reference"]["version_arguments"], cwd=ROOT, env=env,
                      timeout=config["timeouts"]["compile_seconds"])
    if version["error"] or version["exit_code"] != 0:
        raise ToolError("Cannot obtain the selected reference version.")
    sources, sites = [], []
    for path in files:
        data = path.read_bytes()
        text = data.decode("utf-8")
        sources.append({"file": path.name, "sha256": hashlib.sha256(data).hexdigest()})
        sites.extend(scan_text(text, path.name))
    result = {"reference_version": stream(version, "stdout").decode("utf-8").strip(),
              "reference_sha256": digest(real_executable(reference)), "sources": sources, "sites": sites}
    encoded = json.dumps(result, indent=2, ensure_ascii=False) + "\n"
    if args.output is None:
        print(encoded, end="")
    else:
        output = args.output.resolve()
        if not output.is_relative_to((ROOT / "build").resolve()):
            raise ToolError("Inventory output must be inside build.")
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(encoded, encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, UnicodeError, ToolError) as error:
        print(f"diagnostic inventory: {error}", file=sys.stderr)
        sys.exit(1)
