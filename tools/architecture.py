"""Enforce the component graph and validate every source import."""

from __future__ import annotations

import re
from pathlib import Path
import sys

from common import ROOT, ToolError, load_config, read_json


def tokens(text: str) -> list[tuple[str, str]]:
    """Read identifiers/strings while honoring line and nested block comments."""
    result = []
    i = 0
    while i < len(text):
        if text[i].isspace():
            i += 1
        elif text.startswith("//", i):
            end = text.find("\n", i)
            i = len(text) if end < 0 else end
        elif text.startswith("/*", i):
            depth = 1
            i += 2
            while i < len(text) and depth:
                if text.startswith("/*", i):
                    depth += 1
                    i += 2
                elif text.startswith("*/", i):
                    depth -= 1
                    i += 2
                else:
                    i += 1
            if depth:
                raise ToolError("Unclosed block comment in component source.")
        elif text[i] in ('"', "'", "`"):
            quote = text[i]
            start = i
            i += 1
            while i < len(text):
                if text[i] == "\\" and quote != "`":
                    i += 2
                elif text[i] == quote:
                    i += 1
                    break
                else:
                    i += 1
            else:
                raise ToolError("Unclosed literal in component source.")
            result.append(("string" if quote in ('"', "`") else "rune", text[start + 1:i - 1]))
        elif text[i].isalpha() or text[i] == "_":
            end = i + 1
            while end < len(text) and (text[end].isalnum() or text[end] == "_"):
                end += 1
            result.append(("identifier", text[i:end]))
            i = end
        else:
            result.append(("punctuation", text[i]))
            i += 1
    return result


def imports(text: str) -> list[str]:
    items = tokens(text)
    found = []
    for index, item in enumerate(items):
        if item != ("identifier", "import"):
            continue
        position = index + 1
        if position < len(items) and items[position][0] == "identifier":
            position += 1
        if position >= len(items) or items[position][0] != "string":
            raise ToolError("Use one explicit import per declaration so its dependency can be checked.")
        path = items[position][1]
        if "\\" in path:
            raise ToolError("Use literal forward-slash import paths without escapes.")
        found.append(path)
    return found


def validate_graph(graph: dict) -> None:
    if not isinstance(graph, dict) or not graph:
        raise ToolError("The component graph must be a nonempty object.")
    visiting, visited = set(), set()

    def visit(name: str):
        if name in visiting:
            raise ToolError(f"Component dependency cycle reaches '{name}'.")
        if name in visited:
            return
        dependencies = graph[name]
        if not isinstance(dependencies, list) or not all(isinstance(d, str) for d in dependencies):
            raise ToolError(f"Dependencies for '{name}' must be a string array.")
        if len(dependencies) != len(set(dependencies)):
            raise ToolError(f"Duplicate dependencies for '{name}'.")
        visiting.add(name)
        for dependency in dependencies:
            if dependency not in graph:
                raise ToolError(f"Unknown component '{dependency}' required by '{name}'.")
            visit(dependency)
        visiting.remove(name)
        visited.add(name)

    for name in graph:
        if not re.fullmatch(r"[a-z][a-z0-9_]*", name):
            raise ToolError(f"Invalid component name '{name}'.")
        visit(name)


def check(root: Path = ROOT) -> int:
    policy = read_json(root / "config/architecture.json")
    graph = policy["components"]
    external = policy["external_imports"]
    test_imports = policy.get("test_imports", {})
    validate_graph(graph)
    for kind, groups in (("External", external), ("Test", test_imports)):
        if not isinstance(groups, dict) or set(groups) - set(graph):
            raise ToolError(f"{kind} imports must be keyed by declared components.")
        for name, allowed in groups.items():
            if not isinstance(allowed, list) or not all(isinstance(v, str) for v in allowed):
                raise ToolError(f"{kind} imports for '{name}' must be a string array.")
    suffix = load_config()["source_suffix"]
    source_root = root / "src"
    directories = {p.name for p in source_root.iterdir() if p.is_dir()}
    if directories != set(graph):
        raise ToolError(f"Component directories and policy differ: {sorted(directories ^ set(graph))}")
    count = 0
    for name in graph:
        directory = source_root / name
        if not (directory / "CONTRACT.md").is_file():
            raise ToolError(f"Component '{name}' needs CONTRACT.md.")
        files = sorted(directory.rglob(f"*{suffix}"))
        if not files:
            raise ToolError(f"Component '{name}' has no source declarations.")
        for path in files:
            if path.is_symlink() or path.parent != directory:
                raise ToolError(f"Keep component source directly in its declared package: {path}")
            count += 1
            content = path.read_text(encoding="utf-8")
            declarations = tokens(content)
            if declarations[:2] != [("identifier", "package"), ("identifier", name)]:
                raise ToolError(f"{path.relative_to(root)} must declare package '{name}'.")
            allowed_external = external.get(name, [])
            if path.name.endswith(f"_test{suffix}"):
                allowed_external = allowed_external + test_imports.get(name, [])
            for imported in imports(content):
                if imported.startswith("../"):
                    dependency = imported[3:]
                    if imported != f"../{dependency}" or dependency not in graph[name]:
                        raise ToolError(f"{path.relative_to(root)} imports undeclared component '{imported}'.")
                elif imported not in allowed_external:
                    raise ToolError(f"{path.relative_to(root)} imports undeclared external path '{imported}'.")
    for path in source_root.rglob(f"*{suffix}"):
        if path.relative_to(source_root).parts[0] not in graph:
            raise ToolError(f"Source file has no owning component: {path}")
    return count


def main() -> int:
    try:
        count = check()
        print(f"Component boundaries passed ({count} source files).")
        return 0
    except (ToolError, OSError, KeyError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
