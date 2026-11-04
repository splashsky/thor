package driver

import "../platform"
import "../source"
import "../diagnostic"
import "core:testing"

@(private="package")
graph_test_list :: proc(path: string, entries: []platform.Directory_Entry, pool: []u8) -> (int, platform.File_Error) {
	if path == "/many" {
		name: [13]u8
		copy(name[:], "file0000.odin")
		for i in 0..<4100 {
			if i >= len(entries) || len(name) * (i + 1) > len(pool) {return i, .Too_Many}
			number := i
			for digit := 7; digit >= 4; digit -= 1 {
				name[digit] = u8('0' + number % 10)
				number /= 10
			}
			start := len(name) * i
			copy(pool[start:], name[:])
			entries[i] = {string(pool[start:start + len(name)]), .File}
		}
		return 4100, .None
	}
	names: []string
	switch path {
	case "/libs/base/runtime":
		names = []string{"runtime.odin"}
	case "/project":
		names = []string{"bad_linux.odin", "main.odin"}
	case "/multi":
		names = []string{"a.odin", "b.odin"}
	case "/large", "/huge":
		names = []string{"main.odin"}
	case "/broken":
		names = []string{"main.odin"}
	case "/empty/base/runtime":
		names = nil
	case "/no-sources/base/runtime":
		names = []string{"readme"}
	case "/wrong-target/base/runtime":
		names = []string{"runtime_linux.odin"}
	case "/explicit":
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
	if len(path) >= len("/many/") && path[:len("/many/")] == "/many/" {
		text := "package main\nbad :: )\n"
		if len(out) < len(text) {return 0, .Too_Large}
		copy(out, text)
		return len(text), .None
	}
	if path == "/large/main.odin" || path == "/huge/main.odin" {
		prefix := "package main\n//"
		suffix := "\nmain :: proc() {}\n"
		comment_size := (1 << 20) if path == "/large/main.odin" else (16 << 20) + 1
		size := len(prefix) + comment_size + len(suffix)
		if len(out) < size {return 0, .Too_Large}
		copy(out, prefix)
		for i in len(prefix)..<len(prefix) + comment_size {out[i] = 'x'}
		copy(out[len(prefix) + comment_size:], suffix)
		return size, .None
	}
	text := ""
	switch path {
	case "/libs/base/runtime/runtime.odin":
		text = "package runtime\n"
	case "/project/main.odin":
		text = "package main\nmain :: proc() {}\n"
	case "/project/bad_linux.odin":
		text = "package main\nbad :: )\n"
	case "/multi/a.odin":
		text = "package main\na :: 1\n"
	case "/multi/b.odin":
		text = "package main\na :: 2\n"
	case "/broken/main.odin":
		text = "package main\nimport \"./missing\"\nmain :: proc() {}\n"
	case "/explicit/main.odin":
		text = "package main\nimport \"base:runtime\"\nmain :: proc() {}\n"
	case:
		return 0, .Not_Found
	}

	@(test)
	package_composition_reports_ineligible_roots_once :: proc(t: ^testing.T) {
		tests := [?]struct {root, message: string} {
			{"/empty", "Syntax Error: Empty directory: /empty/base/runtime"},
			{"/no-sources", "Syntax Error: Empty directory that contains no .odin files: /no-sources/base/runtime"},
			{"/wrong-target", "Syntax Error: Directory contains no .odin files for the specified platform: /wrong-target/base/runtime"},
		}
		inputs := [?]string{"/project", "/explicit"}
		for test in tests {
			for input in inputs {
				result := compose_package(graph_test_fs(), platform.Environment{graph_test_environment}, input, ".odin", test.root, Build_Config{"windows", "amd64"}, nil, context.allocator)
				if testing.expect(t, !result.tool_failure && result.has_errors) && testing.expect_value(t, len(result.findings), 1) {
					testing.expect_value(t, result.findings[0].message.message, test.message)
					testing.expect(t, result.findings[0].snapshot == nil)
				}
				destroy_package_result(&result)
			}
		}
	}
	if len(text) > len(out) {return 0, .Too_Large}
	copy(out, text)
	return len(text), .None
}

@(test)
package_graph_can_retain_every_selected_file :: proc(t: ^testing.T) {
	for retain_all in ([?]bool{false, true}) {
		graph := graph_create(graph_test_fs(), context.allocator)
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/multi", nil)
		graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, retain_all)
		if testing.expect(t, !graph.tool_failure) &&
		   testing.expect_value(t, graph.package_count, 2) &&
		   testing.expect_value(t, graph.file_count, 3) {
			for file, i in graph.files[:graph.file_count] {
				retained := file.unit.front_parsed != nil
				testing.expect_value(t, retained, retain_all || i == 0)
				if retained {
					nodes := (^Parsed_Unit_Data)(file.unit.front_parsed).file_nodes
					testing.expect(t, len(nodes) > 0 && nodes[0].kind == .File)
					testing.expect(t, parsed_unit_matches(file.unit.front_parsed, file.unit.snapshot, file.unit.front_input[:file.unit.front_input_count]))
				}
			}
		}
		graph_free(&graph)
	}
}

@(test)
bedrock_graph_removes_default_core_and_vendor_collections :: proc(t: ^testing.T) {
	for enabled in ([?]bool{false, true}) {
		graph := graph_create(graph_test_fs(), context.allocator)
		graph.options.bedrock = enabled
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/project", nil)
		testing.expect(t, !graph.tool_failure)
		found_base, found_core, found_vendor, found_shared := false, false, false, false
		for collection in graph.collections[:graph.collection_count] {
			switch collection.name {
			case "base": found_base = true
			case "core": found_core = true
			case "vendor": found_vendor = true
			case "shared": found_shared = true
			}
		}
		testing.expect(t, found_base && found_shared && found_core != enabled && found_vendor != enabled)
		graph_free(&graph)
	}
}

@(test)
package_composition_accepts_large_source :: proc(t: ^testing.T) {
	for path in ([?]string{"/large", "/huge"}) {
		result := compose_package(graph_test_fs(), platform.Environment{graph_test_environment}, path, ".odin", "/libs", Build_Config{"windows", "amd64"}, nil, context.allocator)
		testing.expect(t, !result.tool_failure && result.complete && !result.has_errors)
		testing.expect_value(t, result.root_files, 1)
		destroy_package_result(&result)
	}
}

@(test)
package_checker_options_fail_closed_after_clean_parse :: proc(t: ^testing.T) {
	result := compose_package(graph_test_fs(), platform.Environment{graph_test_environment}, "/project", ".odin", "/libs", Build_Config{"windows", "amd64"}, nil, context.allocator, options = {no_entry_point = true})
	defer destroy_package_result(&result)
	testing.expect(t, result.tool_failure)
	testing.expect_value(t, result.tool_message, "Requested checking options could not be evaluated.\n")
}

@(test)
package_composition_discovers_many_files_and_findings :: proc(t: ^testing.T) {
	result := compose_package(graph_test_fs(), platform.Environment{graph_test_environment}, "/many", ".odin", "/libs", Build_Config{"windows", "amd64"}, nil, context.allocator, 5000)
	defer destroy_package_result(&result)
	testing.expect(t, !result.tool_failure && result.has_errors)
	testing.expect_value(t, result.root_files, 4100)
	testing.expect_value(t, len(result.findings), 4100)
}

@(test)
package_graph_storage_grows_without_invalidating_values :: proc(t: ^testing.T) {
	graph := graph_create(graph_test_fs(), context.allocator)
	defer graph_free(&graph)
	path: [11]u8
	copy(path[:], "/pkg/000000")
	for i in 0..<4100 {
		number := i
		for digit := len(path) - 1; digit >= 5; digit -= 1 {
			path[digit] = u8('0' + number % 10)
			number /= 10
		}
		testing.expect_value(t, graph_package(&graph, string(path[:])), i)
	}
	early_path := graph.packages[0].path
	early_notes := graph_note_space(&graph, 1)
	early_notes[0] = "first note"
	for _ in 0..<9000 {
		notes := graph_note_space(&graph, 1)
		if graph.tool_failure {break}
		notes[0] = "later note"
	}
	for _ in 0..<2200 {
		graph_add_finding(&graph, {code = "T", severity = .Error, message = early_path, notes = early_notes}, nil)
	}
	large := make([]u8, (8 << 20) + 1, context.allocator)
	defer delete(large, context.allocator)
	_ = graph_text(&graph, []string{string(large)})
	testing.expect(t, !graph.tool_failure)
	testing.expect_value(t, graph.package_count, 4100)
	testing.expect_value(t, graph.finding_count, 2200)
	testing.expect_value(t, graph.findings[0].message.message, "/pkg/000000")
	testing.expect_value(t, graph.findings[0].message.notes[0], "first note")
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

@(private="package")
graph_import_error_list :: proc(path: string, entries: []platform.Directory_Entry, pool: []u8) -> (int, platform.File_Error) {
	switch path {
	case "/project/missing": return 0, .Not_Found
	case "/project/invalid": return 0, .Invalid_Path
	case "/project/file": return 0, .Not_Directory
	case "/project/unreadable": return 0, .Directory_Unreadable
	case: return 0, .IO
	}
}

@(test)
package_import_maps_classified_directory_failures :: proc(t: ^testing.T) {
	fs := graph_test_fs()
	fs.list_directory = graph_import_error_list
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	index := graph_package(&graph, "/project")
	input := Import_Context{graph = &graph, package_index = index}
	for item in ([?]struct {path, message: string}{
		{"missing", "Syntax Error: Path does not exist: missing"},
		{"invalid", "Syntax Error: Invalid path: invalid"},
		{"file", "Syntax Error: Expected a directory for a package, got a file: file"},
		{"unreadable", "Syntax Error: Unknown error whilst reading path unreadable"},
	}) {
		finding, found, _, failed := graph_import_resolution(&input, item.path, source.Span{start = 7, end = 12}, source.Span{start = 14, end = 20})
		testing.expect(t, found && !failed)
		testing.expect_value(t, finding.message, item.message)
		testing.expect_value(t, finding.primary.start, u64(7))
		testing.expect_value(t, finding.primary.end, u64(7))
	}
	_, found, _, failed := graph_import_resolution(&input, "io", source.Span{}, source.Span{})
	testing.expect(t, !found && failed)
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
	testing.expect(t, linux.tool_failure && !linux.complete)
	testing.expect_value(t, linux.root_files, 0)
	testing.expect_value(t, len(linux.findings), 0)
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

	@(test)
	package_findings_merge_equal_positions_without_losing_notes :: proc(t: ^testing.T) {
		first, first_error := source.create_snapshot(1, "a", "abc", context.allocator)
		second, second_error := source.create_snapshot(2, "b", "abc", context.allocator)
		if !testing.expect_value(t, first_error, source.Error.None) || !testing.expect_value(t, second_error, source.Error.None) {return}
		defer source.destroy_snapshot(&first)
		defer source.destroy_snapshot(&second)
		graph := graph_create(graph_test_fs(), context.allocator)
		defer graph_free(&graph)
		notes1 := [?]string{"note one"}
		notes2 := [?]string{"note one", "note two"}
		graph_add_finding(&graph, {code = "A", severity = .Error, primary = {1, 1, 1}, message = "first", notes = notes1[:]}, first)
		graph_add_finding(&graph, {code = "B", severity = .Error, primary = {2, 1, 1}, message = "other file"}, second)
		graph_add_finding(&graph, {code = "C", severity = .Error, primary = {1, 1, 2}, message = "second", notes = notes2[:]}, first)
		testing.expect(t, package_sort_findings(&graph))
		if testing.expect_value(t, graph.finding_count, 2) {
			testing.expect_value(t, graph.findings[0].message.message, "first")
			testing.expect_value(t, graph.findings[1].message.message, "other file")
			notes := graph.findings[0].message.notes
			if testing.expect_value(t, len(notes), 2) {
				testing.expect_value(t, notes[0], "note one")
				testing.expect_value(t, notes[1], "note two")
			}

			@(test)
			package_findings_mark_only_parse_phase_eof_points :: proc(t: ^testing.T) {
				snapshot, error := source.create_snapshot(1, "a", "abc", context.allocator)
				if !testing.expect_value(t, error, source.Error.None) {return}
				defer source.destroy_snapshot(&snapshot)
				graph := graph_create(graph_test_fs(), context.allocator)
				defer graph_free(&graph)
				graph_add_finding(&graph, {code = "A", severity = .Error, primary = {1, 3, 3}, message = "at EOF"}, snapshot)
				graph_add_finding(&graph, {code = "B", severity = .Error, primary = {1, 3, 3}, message = "semantic"}, snapshot, false)
				graph_add_finding(&graph, {code = "C", severity = .Error, primary = {1, 2, 2}, message = "inside"}, snapshot)
				testing.expect(t, graph.findings[0].eof_point)
				testing.expect(t, !graph.findings[1].eof_point && !graph.findings[2].eof_point)
			}
		}
	}
}
