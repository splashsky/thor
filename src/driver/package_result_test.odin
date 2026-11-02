package driver

import "../platform"
import "../source"
import "core:testing"

@(private="package")
graph_test_list :: proc(path: string, entries: []platform.Directory_Entry, pool: []u8) -> (int, platform.File_Error) {
	names: []string
	switch path {
	case "/libs/base/runtime":
		names = []string{"runtime.odin"}
	case "/project":
		names = []string{"bad_linux.odin", "main.odin"}
	case "/broken":
		names = []string{"main.odin"}
	case:
		return 0, .Not_Found
	}
	used := 0
	for name, i in names {
		if i >= len(entries) || used + len(name) > len(pool) {return i, .Too_Many}
		copy(pool[used:], name)
		entries[i] = {string(pool[used:used + len(name)]), .File}
		used += len(name)
	}
	return len(names), .None
}

@(private="package")
graph_test_read :: proc(path: string, out: []u8) -> (int, platform.File_Error) {
	text := ""
	switch path {
	case "/libs/base/runtime/runtime.odin":
		text = "package runtime\n"
	case "/project/main.odin":
		text = "package main\nmain :: proc() {}\n"
	case "/project/bad_linux.odin":
		text = "package main\nbad :: )\n"
	case "/broken/main.odin":
		text = "package main\nimport \"./missing\"\nmain :: proc() {}\n"
	case:
		return 0, .Not_Found
	}
	if len(text) > len(out) {return 0, .Too_Large}
	copy(out, text)
	return len(text), .None
}

@(private="package")
graph_test_canonical :: proc(path: string, out: []u8) -> (int, platform.File_Error) {
	if len(path) > len(out) {return 0, .Too_Large}
	copy(out, path)
	return len(path), .None
}

@(private="package")
graph_test_environment :: proc(name: string, out: []u8) -> (int, platform.File_Error) {
	return 0, .Not_Found
}

@(private="package")
graph_test_fs :: proc() -> platform.File_System {
	return {graph_test_list, graph_test_read, graph_test_canonical, platform.hash_bytes}
}

@(test)
package_composition_uses_injected_target_and_owns_results :: proc(t: ^testing.T) {
	fs := graph_test_fs()
	env := platform.Environment{graph_test_environment}
	windows := compose_package(fs, env, "/project", ".odin", "/libs", Build_Config{"windows", "amd64"}, nil, context.allocator)
	defer destroy_package_result(&windows)
	testing.expect(t, !windows.tool_failure)
	testing.expect(t, windows.complete && !windows.has_errors)
	testing.expect_value(t, windows.root_files, 1)
	testing.expect_value(t, len(windows.findings), 0)

	linux := compose_package(fs, env, "/project", ".odin", "/libs", Build_Config{"linux", "amd64"}, nil, context.allocator)
	defer destroy_package_result(&linux)
	testing.expect(t, !linux.tool_failure && linux.has_errors)
	testing.expect_value(t, linux.root_files, 2)
	if testing.expect(t, len(linux.findings) > 0) {
		view, err := source.view(linux.findings[0].snapshot)
		testing.expect_value(t, err, source.Error.None)
		testing.expect_value(t, view.name, "/project/bad_linux.odin")
	}
}

@(test)
package_composition_keeps_import_findings_and_snapshot :: proc(t: ^testing.T) {
	result := compose_package(graph_test_fs(), platform.Environment{graph_test_environment}, "/broken", ".odin", "/libs", Build_Config{"windows", "amd64"}, nil, context.allocator)
	defer destroy_package_result(&result)
	testing.expect(t, !result.tool_failure && result.has_errors)
	testing.expect_value(t, result.root_files, 1)
	testing.expect_value(t, result.root_imports, 1)
	if testing.expect_value(t, len(result.findings), 1) {
		testing.expect_value(t, result.findings[0].message.message, "Syntax Error: Path does not exist: ./missing")
		view, err := source.view(result.findings[0].snapshot)
		testing.expect_value(t, err, source.Error.None)
		testing.expect_value(t, view.name, "/broken/main.odin")
	}
}
