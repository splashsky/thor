package linker

import "core:testing"

import "../platform"
import "../target"

@(private="package")
Probe :: struct {
	begun, runs, publications, aborts: int,
	final: string,
	process_error: platform.Process_Error,
	exit_code: i32,
	output_error: platform.Output_Error,
	cleanup_error: platform.Output_Error,
	invalid_counts: bool,
	mode: Mode,
	arguments_ok: bool,
	expect_cancel: bool,
	wrong_name: bool,
	output_request_ok: bool,
	begin_error: platform.Output_Error,
}

@(private="package")
probe_begin :: proc(data: rawptr, request: platform.Output_Request, staged: []u8) -> (platform.Output_Transaction, int, platform.Output_Error) {
	probe := (^Probe)(data)
	probe.begun += 1
	probe.output_request_ok = request.destination == "final.exe" && request.working_directory == "work" && request.linker == "link.exe" && len(request.objects) == 2 && len(request.libraries) == 1 && len(request.library_paths) == 1 && len(request.environment) == 1
	if probe.output_request_ok {
		probe.output_request_ok = request.objects[0] == "a.obj" && request.objects[1] == "b.obj" && request.libraries[0] == "mylib.lib" && request.library_paths[0] == "lib dir" && request.environment[0] == "KEY=VALUE"
	}
	if !probe.output_request_ok {return nil, 0, .Invalid_Path}
	if probe.begin_error != .None {return nil, 0, probe.begin_error}
	path := "private/final.exe"
	if probe.wrong_name {path = "private/staged.exe"}
	if len(staged) < len(path) {return nil, 0, .Capacity}
	copy(staged, path)
	return platform.Output_Transaction(data), len(path), .None
}

@(private="package")
probe_publish :: proc(data: rawptr, transaction: platform.Output_Transaction) -> platform.Output_Error {
	probe := (^Probe)(data)
	if rawptr(transaction) != data {return .IO}
	probe.publications += 1
	if probe.output_error != .None {return probe.output_error}
	probe.final = "new"
	return .None
}

@(private="package")
probe_abort :: proc(data: rawptr, transaction: platform.Output_Transaction) -> platform.Output_Error {
	probe := (^Probe)(data)
	if rawptr(transaction) != data {return .IO}
	probe.aborts += 1
	return probe.cleanup_error
}

@(private="package")
probe_run :: proc(data: rawptr, request: platform.Process_Request, stdout, stderr: []u8) -> (platform.Process_Outcome, platform.Process_Error) {
	probe := (^Probe)(data)
	probe.runs += 1
	command := request.command
	if probe.mode == .Console_Executable {
		expected := [?]string{"link.exe", "/nologo", "/machine:x64", "/nodefaultlib", "/out:private/final.exe", "/subsystem:console", "/entry:entry", "/libpath:lib dir", "a.obj", "b.obj", "mylib.lib", "/export:public_fn"}
		probe.arguments_ok = len(command) == len(expected)
		if probe.arguments_ok {for i in 0..<len(expected) {if command[i] != expected[i] {probe.arguments_ok = false}}}
	} else {
		expected := [?]string{"link.exe", "/nologo", "/machine:x64", "/nodefaultlib", "/out:private/final.exe", "/dll", "/noentry", "/libpath:lib dir", "a.obj", "b.obj", "mylib.lib", "/export:public_fn"}
		probe.arguments_ok = len(command) == len(expected)
		if probe.arguments_ok {for i in 0..<len(expected) {if command[i] != expected[i] {probe.arguments_ok = false}}}
	}
	probe.arguments_ok = probe.arguments_ok && request.working_directory == "work" && len(request.environment) == 1 && request.environment[0] == "KEY=VALUE" && len(request.stdin) == 0 && request.deadline_ns == 123
	if probe.expect_cancel {
		probe.arguments_ok = probe.arguments_ok && request.cancellation.data == data && request.cancellation.is_cancelled != nil
		if request.cancellation.is_cancelled != nil {probe.arguments_ok = probe.arguments_ok && request.cancellation.is_cancelled(request.cancellation.data)}
	} else {
		probe.arguments_ok = probe.arguments_ok && request.cancellation.is_cancelled == nil
	}
	if len(stdout) >= 3 {copy(stdout, "o\x00k")}
	if len(stderr) >= 3 {copy(stderr, "err")}
	if probe.invalid_counts {return {probe.exit_code, len(stdout) + 1, 0}, probe.process_error}
	return {probe.exit_code, 3, 3}, probe.process_error
}

@(private="package")
probe_target :: proc() -> target.Description {
	return {architecture = "amd64", operating_system = "windows", abi = "msvc", object_format = "coff", pointer_bits = 64, byte_order = .Little}
}

@(private="package")
probe_cancelled :: proc(data: rawptr) -> bool {return data != nil}

@(private="package")
Probe_Inputs :: struct {
	environment: [1]string,
	objects: [2]string,
	libraries: [1]string,
	paths: [1]string,
	exports: [1]string,
}

@(private="package")
probe_request :: proc(mode: Mode, input: ^Probe_Inputs) -> Request {
	input^ = {environment = {"KEY=VALUE"}, objects = {"a.obj", "b.obj"}, libraries = {"mylib.lib"}, paths = {"lib dir"}, exports = {"public_fn"}}
	return {linker = "link.exe", working_directory = "work", environment = input.environment[:], objects = input.objects[:], libraries = input.libraries[:], library_paths = input.paths[:], output = "final.exe", mode = mode, entry = "entry" if mode == .Console_Executable else "", exports = input.exports[:], deadline_ns = 123}
}

@(private="package")
run_probe :: proc(probe: ^Probe, request: Request, arguments: []string, options: []u8, staged: []u8, stdout, stderr: []u8) -> (Outcome, Error) {
	executor := platform.Process_Executor{probe, probe_run}
	publisher := platform.Output_Publisher{probe, probe_begin, probe_publish, probe_abort}
	return link_coff(request, probe_target(), executor, publisher, staged, arguments, options, stdout, stderr)
}

@(test)
coff_link_preserves_roots_arguments_and_streams :: proc(t: ^testing.T) {
	for mode in ([?]Mode{.Console_Executable, .Shared_Library}) {
		probe := Probe{final = "old", mode = mode}
		input: Probe_Inputs
		args: [32]string
		options, staged: [256]u8
		stdout, stderr: [32]u8
		outcome, error := run_probe(&probe, probe_request(mode, &input), args[:], options[:], staged[:], stdout[:], stderr[:])
		testing.expect_value(t, error, Error.None)
		testing.expect(t, probe.arguments_ok)
		testing.expect(t, probe.output_request_ok)
		testing.expect_value(t, probe.runs, 1)
		testing.expect_value(t, probe.publications, 1)
		testing.expect_value(t, probe.aborts, 1)
		testing.expect_value(t, probe.final, "new")
		testing.expect_value(t, outcome.process.exit_code, i32(0))
		testing.expect_value(t, string(stdout[:outcome.process.stdout_bytes]), "o\x00k")
		testing.expect_value(t, string(stderr[:outcome.process.stderr_bytes]), "err")
	}
	probe := Probe{final = "old", mode = .Console_Executable, cleanup_error = .IO}
	input: Probe_Inputs
	args: [32]string
	options, staged: [256]u8
	stdout, stderr: [32]u8
	outcome, error := run_probe(&probe, probe_request(.Console_Executable, &input), args[:], options[:], staged[:], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, probe.final, "new")
	testing.expect_value(t, outcome.cleanup_error, platform.Output_Error.IO)
}

@(test)
coff_link_failures_preserve_destination_and_cleanup_status :: proc(t: ^testing.T) {
	cases := [?]struct {process: platform.Process_Error, code: i32, publish: platform.Output_Error, invalid_counts: bool, expected: Error}{
		{.Launch_Failed, 0, .None, false, .Process_Failed},
		{.Timed_Out, 0, .None, false, .Process_Failed},
		{.Cancelled, 0, .None, false, .Process_Failed},
		{.Abnormal_Exit, 0, .None, false, .Process_Failed},
		{.Output_Too_Large, 0, .None, false, .Process_Failed},
		{.None, 1, .None, false, .Link_Failed},
		{.None, 0, .Missing_Output, false, .Publish_Failed},
		{.None, 0, .None, true, .Invalid_Capability_Result},
	}
	for item in cases {
		probe := Probe{final = "old", mode = .Console_Executable, process_error = item.process, exit_code = item.code, output_error = item.publish, invalid_counts = item.invalid_counts, cleanup_error = .IO}
		input: Probe_Inputs
		args: [32]string
		options, staged: [256]u8
		stdout, stderr: [32]u8
		outcome, error := run_probe(&probe, probe_request(.Console_Executable, &input), args[:], options[:], staged[:], stdout[:], stderr[:])
		testing.expect_value(t, error, item.expected)
		testing.expect_value(t, probe.final, "old")
		testing.expect_value(t, probe.aborts, 1)
		testing.expect_value(t, outcome.cleanup_error, platform.Output_Error.IO)
		if !item.invalid_counts {
			testing.expect_value(t, outcome.process_error, item.process)
			testing.expect_value(t, string(stdout[:outcome.process.stdout_bytes]), "o\x00k")
			testing.expect_value(t, string(stderr[:outcome.process.stderr_bytes]), "err")
		} else {
			testing.expect_value(t, outcome.process.stdout_bytes, 0)
			testing.expect_value(t, outcome.process.stderr_bytes, 0)
		}
	}
	probe := Probe{final = "old", mode = .Console_Executable, process_error = .Cancelled, expect_cancel = true}
	input: Probe_Inputs
	request := probe_request(.Console_Executable, &input)
	request.cancellation = {&probe, probe_cancelled}
	args: [32]string
	options, staged: [256]u8
	stdout, stderr: [32]u8
	outcome, error := run_probe(&probe, request, args[:], options[:], staged[:], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.Process_Failed)
	testing.expect_value(t, outcome.process_error, platform.Process_Error.Cancelled)
	testing.expect(t, probe.arguments_ok)
	testing.expect_value(t, probe.final, "old")
	testing.expect_value(t, probe.aborts, 1)
}

@(test)
coff_link_stops_if_publisher_cannot_reserve_safely :: proc(t: ^testing.T) {
	probe := Probe{final = "old", mode = .Console_Executable, begin_error = .IO}
	input: Probe_Inputs
	args: [32]string
	options, staged: [256]u8
	stdout, stderr: [32]u8
	result, error := run_probe(&probe, probe_request(.Console_Executable, &input), args[:], options[:], staged[:], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.Begin_Failed)
	testing.expect_value(t, result.output_error, platform.Output_Error.IO)
	testing.expect(t, probe.output_request_ok)
	testing.expect_value(t, probe.begun, 1)
	testing.expect_value(t, probe.runs, 0)
	testing.expect_value(t, probe.publications, 0)
	testing.expect_value(t, probe.aborts, 0)
	testing.expect_value(t, probe.final, "old")
}

@(test)
coff_link_rejects_bad_inputs_and_scratch_exhaustion :: proc(t: ^testing.T) {
	probe := Probe{final = "old", mode = .Console_Executable}
	input: Probe_Inputs
	args: [32]string
	options, staged: [256]u8
	stdout, stderr: [32]u8
	request := probe_request(.Console_Executable, &input)
	request.entry = "entry,other"
	_, error := run_probe(&probe, request, args[:], options[:], staged[:], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.Invalid_Input)
	testing.expect_value(t, probe.begun, 0)
	request = probe_request(.Console_Executable, &input)
	request.objects = {"@response"}
	_, error = run_probe(&probe, request, args[:], options[:], staged[:], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.Invalid_Input)
	testing.expect_value(t, probe.begun, 0)
	request = probe_request(.Console_Executable, &input)
	request.environment = {"MALFORMED"}
	_, error = run_probe(&probe, request, args[:], options[:], staged[:], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.Invalid_Input)
	testing.expect_value(t, probe.begun, 0)
	request = probe_request(.Console_Executable, &input)
	request.cancellation.data = &probe
	_, error = run_probe(&probe, request, args[:], options[:], staged[:], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.Invalid_Input)
	testing.expect_value(t, probe.begun, 0)
	request = probe_request(.Console_Executable, &input)
	request.output = "a.obj"
	_, error = run_probe(&probe, request, args[:], options[:], staged[:], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.Invalid_Input)
	testing.expect_value(t, probe.begun, 0)
	for output in ([?]string{"dir/", "dir\\", "dir/.", "dir/.."}) {
		request = probe_request(.Console_Executable, &input)
		request.output = output
		_, error = run_probe(&probe, request, args[:], options[:], staged[:], stdout[:], stderr[:])
		testing.expect_value(t, error, Error.Invalid_Input)
		testing.expect_value(t, probe.begun, 0)
	}
	request = probe_request(.Shared_Library, &input)
	request.exports = nil
	_, error = run_probe(&probe, request, args[:], options[:], staged[:], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.Invalid_Input)
	testing.expect_value(t, probe.begun, 0)
	request = probe_request(.Console_Executable, &input)
	executor := platform.Process_Executor{&probe, probe_run}
	publisher := platform.Output_Publisher{&probe, probe_begin, probe_publish, probe_abort}
	wrong := probe_target()
	wrong.operating_system = "linux"
	_, error = link_coff(request, wrong, executor, publisher, staged[:], args[:], options[:], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.Invalid_Target)
	testing.expect_value(t, probe.begun, 0)
	_, error = run_probe(&probe, request, args[:], options[:], staged[:1], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.Begin_Failed)
	testing.expect_value(t, probe.runs, 0)
	testing.expect_value(t, probe.aborts, 0)
	request = probe_request(.Console_Executable, &input)
	_, error = run_probe(&probe, request, args[:1], options[:], staged[:], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.Insufficient_Buffer)
	testing.expect_value(t, probe.runs, 0)
	testing.expect_value(t, probe.aborts, 1)
	testing.expect_value(t, probe.final, "old")
}

@(test)
coff_link_rejects_staged_name_mismatch :: proc(t: ^testing.T) {
	probe := Probe{final = "old", mode = .Shared_Library, wrong_name = true, cleanup_error = .IO}
	input: Probe_Inputs
	args: [32]string
	options, staged: [256]u8
	stdout, stderr: [32]u8
	result, error := run_probe(&probe, probe_request(.Shared_Library, &input), args[:], options[:], staged[:], stdout[:], stderr[:])
	testing.expect_value(t, error, Error.Invalid_Capability_Result)
	testing.expect_value(t, probe.runs, 0)
	testing.expect_value(t, probe.publications, 0)
	testing.expect_value(t, probe.aborts, 1)
	testing.expect_value(t, probe.final, "old")
	testing.expect_value(t, result.cleanup_error, platform.Output_Error.IO)
	testing.expect_value(t, file_name("C:\\work\\my file.dll"), "my file.dll")
	testing.expect_value(t, file_name("C:/work/my file.dll"), "my file.dll")
	testing.expect_value(t, file_name("C:\\work/"), "")
}
