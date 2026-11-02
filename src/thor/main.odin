package thor

import "core:os"

import "../platform"

// Command entry point. All language work happens in `check_text`;
// `run` only wires injected capabilities: arguments, the file
// system, the standard streams, and the exit code.
main :: proc() {
	arguments, error := platform.current_process_arguments(context.allocator)
	if error != .None {
		os.write_string(os.stderr, "Cannot read command-line arguments.\n")
		os.exit(EXIT_FAILURE)
	}
	code := run(arguments)
	platform.destroy_process_arguments(&arguments, context.allocator)
	os.exit(code)
}

// Runs one command invocation to an exit code. The version
// command writes its line to standard output without touching
// the file system. Input flows through the injected
// platform file system and every finding flows to stderr;
// standard output carries nothing else.
@(private="package", require_results)
run :: proc(args: []string) -> int {
	parsed, argument_error := parse_arguments(args)
	if argument_error != .None {
		#partial switch argument_error {
		case .Thread_Missing:
			os.write_string(os.stderr, "Flag missing for 'thread-count'\n")
			return EXIT_FAILURE
		case .Thread_Integer:
			os.write_string(os.stderr, "thread-count expected an integer, got ")
			os.write_string(os.stderr, parsed.thread_value)
			os.write_string(os.stderr, "\n")
			return EXIT_FAILURE
		case .Thread_Duplicate:
			os.write_string(os.stderr, "Previous flag set: 'thread-count'\n")
			return EXIT_FAILURE
		case .Collection_Missing:
			os.write_string(os.stderr, "Flag missing for 'collection'\n")
			return EXIT_FAILURE
		case .Collection_Syntax:
			os.write_string(os.stderr, "Expected 'name=path', got '")
			os.write_string(os.stderr, parsed.collection_value)
			os.write_string(os.stderr, "'\n")
			return EXIT_FAILURE
		case .Collection_Identifier:
			os.write_string(os.stderr, "Library collection name '")
			os.write_string(os.stderr, parsed.collection_value)
			os.write_string(os.stderr, "' must be a valid identifier\n")
			return EXIT_FAILURE
		case:
			os.write_string(os.stderr, USAGE)
		}
		return EXIT_USAGE
	}
	if parsed.command == "version" {
		os.write_string(os.stdout, VERSION_LINE)
		return EXIT_CLEAN
	}
	if parsed.thread_warning {
		os.write_string(os.stderr, "thread-count expected a positive non-zero number, got ")
		os.write_string(os.stderr, parsed.thread_value)
		os.write_string(os.stderr, "\n")
	}
	system := platform.default_file_system()
	if !parsed.file_mode {
		probe: [1]platform.Directory_Entry
		names: [4096]u8
		_, directory_error := system.list_directory(parsed.path, probe[:], names[:])
		if directory_error == .None || directory_error == .Too_Many {
			return run_directory(parsed, system, platform.default_environment())
		}
	}
	buffer := make([]u8, MAX_FILE_BYTES, context.allocator)
	if buffer == nil {
		os.write_string(os.stderr, "thor: out of memory reading input\n")
		return EXIT_FAILURE
	}
	defer delete(buffer, context.allocator)
	size, read_error := system.read_file(parsed.path, buffer)
	if read_error != .None {
		os.write_string(os.stderr, "thor: cannot read input\n")
		return EXIT_FAILURE
	}
	bundle := check_text(parsed.path, string(buffer[:size]), context.allocator)
	defer check_free(&bundle)
	if bundle.tool_failure != "" {
		os.write_string(os.stderr, "thor: check pipeline failed\n")
		return EXIT_FAILURE
	}
	output: []u8
	rendered := false
	if parsed.json_errors {
		output, rendered = encode_json_errors(&bundle, context.allocator)
	} else {
		output, rendered = render_findings(&bundle, context.allocator)
	}
	defer if output != nil {
		delete(output, context.allocator)
	}
	if !rendered {
		os.write_string(os.stderr, "thor: cannot render findings\n")
		return EXIT_FAILURE
	}
	if len(output) > 0 {
		os.write(os.stderr, output)
	}
	return exit_for(&bundle)
}

@(private="package", require_results)
run_directory :: proc(parsed: Arguments, fs: platform.File_System, environment: platform.Environment) -> int {
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph_prepare(&graph, environment, LIBRARY_ROOT, parsed.path, parsed.flags)
	if !graph.tool_failure {graph_load(&graph, SOURCE_SUFFIX)}
	if graph.tool_failure {
		os.write_string(os.stderr, graph.tool_message if graph.tool_message != "" else "thor: check pipeline failed\n")
		return EXIT_FAILURE
	}
	has_errors := false
	for finding in graph.findings[:graph.finding_count] {
		if finding.message.severity == .Error {has_errors = true; break}
	}
	if has_errors {
		if !graph_sort_findings(&graph) {
			os.write_string(os.stderr, "thor: cannot render findings\n")
			return EXIT_FAILURE
		}
		output: []u8
		rendered := false
		if parsed.json_errors {
			output, rendered = graph_json(&graph, context.allocator)
		} else {
			output, rendered = graph_text_output(&graph, context.allocator)
		}
		defer if output != nil {delete(output, context.allocator)}
		if !rendered {
			os.write_string(os.stderr, "thor: cannot render findings\n")
			return EXIT_FAILURE
		}
		if len(output) > 0 {os.write(os.stderr, output)}
		return EXIT_FAILURE
	}
	if graph.root_files != 1 || graph.root_imports != 0 {
		os.write_string(os.stderr, "thor: check pipeline failed\n")
		return EXIT_FAILURE
	}
	for i in 0..<graph.file_count {
		item := &graph.files[i]
		if item.package_index != 0 || item.unit.excluded {continue}
		check_retained(&item.unit, SOURCE_SUFFIX)
		if item.unit.tool_failure != "" {
			os.write_string(os.stderr, "thor: check pipeline failed\n")
			return EXIT_FAILURE
		}
		output: []u8
		rendered := false
		if parsed.json_errors {
			output, rendered = encode_json_errors(&item.unit, context.allocator)
		} else {
			output, rendered = render_findings(&item.unit, context.allocator)
		}
		defer if output != nil {delete(output, context.allocator)}
		if !rendered {
			os.write_string(os.stderr, "thor: cannot render findings\n")
			return EXIT_FAILURE
		}
		if len(output) > 0 {os.write(os.stderr, output)}
		return exit_for(&item.unit)
	}
	os.write_string(os.stderr, "thor: check pipeline failed\n")
	return EXIT_FAILURE
}
