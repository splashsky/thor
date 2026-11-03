package thor

import "core:testing"

import "../platform"

@(private="package")
Console_Test_State :: struct {
	bytes: [1024]u8,
	count: int,
	streams: [16]platform.Console_Stream,
	writes: int,
}

@(private="package")
console_test_write :: proc(data: rawptr, stream: platform.Console_Stream, bytes: []u8) {
	state := (^Console_Test_State)(data)
	state.streams[state.writes] = stream
	state.writes += 1
	state.count += copy(state.bytes[state.count:], bytes)
}

@(private="package")
console_test_exit :: proc(data: rawptr, code: int) {
	_ = data
	_ = code
}

@(private="package")
console_test_environment_failure :: proc(name: string, out: []u8) -> (int, platform.File_Error) {
	_ = name
	_ = out
	return 0, .IO
}

@(test)
command_routes_exact_bytes_and_failures_to_injected_console :: proc(t: ^testing.T) {
	state: Console_Test_State
	console := platform.Console{&state, console_test_write, console_test_exit}
	code := run([]string{"thor", "version"}, console)
	testing.expect_value(t, code, EXIT_CLEAN)
	testing.expect_value(t, state.streams[0], platform.Console_Stream.Stdout)
	testing.expect_value(t, string(state.bytes[:state.count]), VERSION_LINE)

	state = {}
	code = run([]string{"thor", "check", "input", "-thread-count:abc"}, console)
	testing.expect_value(t, code, EXIT_FAILURE)
	testing.expect_value(t, state.writes, 3)
	for stream in state.streams[:state.writes] {
		testing.expect_value(t, stream, platform.Console_Stream.Stderr)
	}
	testing.expect_value(t, string(state.bytes[:state.count]), "thread-count expected an integer, got abc\n")

	state = {}
	code = run_directory(Arguments{path = "input"}, {}, platform.Environment{read = console_test_environment_failure}, console)
	testing.expect_value(t, code, EXIT_FAILURE)
	testing.expect_value(t, state.streams[0], platform.Console_Stream.Stderr)
	testing.expect_value(t, string(state.bytes[:state.count]), "thor: check pipeline failed\n")
}
