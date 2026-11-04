package thor

import "core:testing"
import "../platform"

@(private="package")
Retained_Options_Output :: struct {
	bytes: [32768]u8,
	count: int,
	overflow: bool,
}

@(private="package")
retained_options_write :: proc(data: rawptr, stream: platform.Console_Stream, bytes: []u8) {
	output := (^Retained_Options_Output)(data)
	if stream != .Stderr || len(bytes) > len(output.bytes) - output.count {
		output.overflow = true
		return
	}
	copy(output.bytes[output.count:], bytes)
	output.count += len(bytes)
}

@(private="package")
retained_options_exit :: proc(data: rawptr, code: int) {
	_ = data
	_ = code
}

@(private="package", require_results)
retained_options_rejection :: proc(args: []string, output: ^Retained_Options_Output) -> (rejected, ok: bool) {
	parsed, error := parse_arguments(args)
	defer destroy_arguments(&parsed)
	if error == .None {
		if parsed.thread_warning {
			console := platform.Console{output, retained_options_write, retained_options_exit}
			write_error(console, "thread-count expected a positive non-zero number, got ")
			write_error(console, parsed.thread_value)
			write_error(console, "\n")
		}
		return false, !output.overflow
	}
	if error == .Extra_Arguments || error == .Missing_Command ||
	   error == .Missing_Path || error == .Unknown_Command {
		return false, true
	}
	if error == .Allocation {return false, false}
	console := platform.Console{output, retained_options_write, retained_options_exit}
	code := report_argument_error(parsed, error, console)
	if code != EXIT_FAILURE {return false, true}
	report_remaining_argument_errors(args, parsed, error, console)
	return true, !output.overflow
}

@(test)
retained_options_rejection_reports_only_argument_errors :: proc(t: ^testing.T) {
	output: Retained_Options_Output
	rejected, ok := retained_options_rejection(
		[]string{"thor", "check", "input", "-vet", "--vet"}, &output,
	)
	testing.expect(t, rejected && ok)
	testing.expect_value(t, string(output.bytes[:output.count]), "Previous flag set: 'vet'\n")
	output = {}
	rejected, ok = retained_options_rejection([]string{"thor", "check", "input", "-bedrock"}, &output)
	testing.expect(t, !rejected && ok && output.count == 0)
	output = {}
	rejected, ok = retained_options_rejection([]string{"thor", "check", "input", "-thread-count:0"}, &output)
	testing.expect(t, !rejected && ok)
	testing.expect_value(t, string(output.bytes[:output.count]), "thread-count expected a positive non-zero number, got 0\n")
}

when #config(THOR_M3_COVERAGE, false) {
	@(test)
	retained_options_development :: proc(t: ^testing.T) {
		storage: [32768]u8
		size, error := platform.default_environment().read("THOR_M3_CLI_FLAGS", storage[:])
		if !testing.expect(t, error == .None) {return}
		args: [dynamic]string
		defer delete(args)
		if !testing.expect(t, append(&args, "thor", "check", "input") == 3) {return}
		start := 0
		for i := 0; i <= size; i += 1 {
			if i != size && storage[i] != '\n' {continue}
			if !testing.expect(t, append(&args, string(storage[start:i])) == 1) {return}
			start = i + 1
		}
		output: Retained_Options_Output
		rejected, ok := retained_options_rejection(args[:], &output)
		if !testing.expect(t, ok) {return}
		console := platform.default_console()
		if rejected {
			console.write(console.data, .Stdout, []u8{'1'})
			console.write(console.data, .Stdout, output.bytes[:output.count])
		} else if output.count > 0 {
			console.write(console.data, .Stdout, []u8{'2'})
			console.write(console.data, .Stdout, output.bytes[:output.count])
		} else {
			console.write(console.data, .Stdout, []u8{'0'})
		}
	}
}
