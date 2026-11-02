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
		os.write_string(os.stderr, USAGE)
		return EXIT_USAGE
	}
	if parsed.command == "version" {
		os.write_string(os.stdout, VERSION_LINE)
		return EXIT_CLEAN
	}
	system := platform.default_file_system()
	buffer := make([]u8, MAX_FILE_BYTES, context.allocator)
	if buffer == nil {
		os.write_string(os.stderr, "thor: out of memory reading input\n")
		return EXIT_FAILURE
	}
	defer delete(buffer, context.allocator)
	name := parsed.path
	size := 0
	package_suffix := ""
	identities: [8192]u8
	package_result := Package_Input_Result.Not_Directory
	if !parsed.file_mode {
		package_result, name, size = package_source(system, parsed.path, SOURCE_SUFFIX, buffer, identities[:])
	}
	if package_result == .Failed {
		os.write_string(os.stderr, "thor: cannot read input\n")
		return EXIT_FAILURE
	}
	if package_result == .Found {
		package_suffix = SOURCE_SUFFIX
	} else {
		name = parsed.path
		read_error: platform.File_Error
		size, read_error = system.read_file(parsed.path, buffer)
		if read_error != .None {
			os.write_string(os.stderr, "thor: cannot read input\n")
			return EXIT_FAILURE
		}
	}
	bundle := check_text(name, string(buffer[:size]), context.allocator, package_suffix)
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
