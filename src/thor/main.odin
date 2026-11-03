package thor

import "core:os"

import "../driver"
import "../platform"

// The command wires injected capabilities and renders driver results.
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
		case .Max_Error_Missing:
			os.write_string(os.stderr, "Flag missing for 'max-error-count'\n")
			return EXIT_FAILURE
		case .Max_Error_Integer:
			os.write_string(os.stderr, "max-error-count expected an integer, got ")
			os.write_string(os.stderr, parsed.max_error_value)
			os.write_string(os.stderr, "\n")
			return EXIT_FAILURE
		case .Max_Error_Duplicate:
			os.write_string(os.stderr, "Previous flag set: 'max-error-count'\n")
			return EXIT_FAILURE
		case .Max_Error_Nonpositive:
			os.write_string(os.stderr, "-max-error-count must be greater than 0")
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
		case .Collection_Underscore:
			os.write_string(os.stderr, "Library collection name cannot be an underscore\n")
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
	validation := driver.validate_collections(system, platform.default_environment(), LIBRARY_ROOT, parsed.flags, context.allocator)
	defer driver.destroy_package_result(&validation)
	if validation.tool_failure {
		os.write_string(os.stderr, validation.tool_message if validation.tool_message != "" else "thor: check pipeline failed\n")
		return EXIT_FAILURE
	}
	host_os, host_arch := host_build_words()
	bundle, read_error := driver.compose_source_file(system, parsed.path, context.allocator, driver.Build_Config{host_os, host_arch}, error_limit = parsed.max_errors, environment = platform.default_environment(), build_root = LIBRARY_ROOT, flags = parsed.flags)
	defer driver.destroy_source_result(&bundle)
	if read_error != .None {
		message := "thor: out of memory reading input\n" if read_error == .Out_Of_Memory else "thor: cannot read input\n"
		os.write_string(os.stderr, message)
		return EXIT_FAILURE
	}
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
	host_os, host_arch := host_build_words()
	result := driver.compose_package(fs, environment, parsed.path, SOURCE_SUFFIX, LIBRARY_ROOT, driver.Build_Config{host_os, host_arch}, parsed.flags, context.allocator, parsed.max_errors)
	defer driver.destroy_package_result(&result)
	if result.tool_failure {
		os.write_string(os.stderr, result.tool_message if result.tool_message != "" else "thor: check pipeline failed\n")
		return EXIT_FAILURE
	}
	output: []u8
	rendered := false
	if parsed.json_errors {
		output, rendered = render_json_output(result.findings, context.allocator)
	} else {
		output, rendered = render_text_output(result.findings, result.semantic_mode, context.allocator)
	}
	defer if output != nil {delete(output, context.allocator)}
	if !rendered {
		os.write_string(os.stderr, "thor: cannot render findings\n")
		return EXIT_FAILURE
	}
	if len(output) > 0 {os.write(os.stderr, output)}
	if result.has_errors || !result.complete {return EXIT_FAILURE}
	return EXIT_CLEAN
}
