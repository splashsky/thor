package thor

import "core:os"

import "../platform"

// Command entry point. All language work happens in `check_text`;
// `run` only wires injected capabilities: arguments, the file
// system, the standard streams, and the exit code.
main :: proc() {
	os.exit(run(os.args))
}

// Runs one command invocation to an exit code. File input flows
// through the injected platform file system and every finding
// flows to stderr; standard output carries nothing.
@(private="package", require_results)
run :: proc(args: []string) -> int {
	parsed, argument_error := parse_arguments(args)
	if argument_error != .None {
		os.write_string(os.stderr, USAGE)
		return EXIT_USAGE
	}
	system := platform.default_file_system()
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
	rendered, render_ok := render_findings(&bundle, context.allocator)
	defer if rendered != nil {
		delete(rendered, context.allocator)
	}
	if !render_ok {
		os.write_string(os.stderr, "thor: cannot render findings\n")
		return EXIT_FAILURE
	}
	if len(rendered) > 0 {
		os.write(os.stderr, rendered)
	}
	return exit_for(&bundle)
}
