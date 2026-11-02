package main

import "core:fmt"
import "core:os"

import "seam:linker"
import "seam:platform"
import "seam:target"

Probe_IO :: struct {
	output: string,
	workspace: string,
	staged: string,
	active: bool,
}

begin_output :: proc(data: rawptr, request: platform.Output_Request, staged: []u8) -> (platform.Output_Transaction, int, platform.Output_Error) {
	io := (^Probe_IO)(data)
	destination := request.destination
	if io.active || destination != io.output || len(io.workspace) == 0 {return nil, 0, .Invalid_Path}
	_, filename := os.split_path(destination)
	if filename == "" || filename == "." || filename == ".." {return nil, 0, .Invalid_Path}
	if len(io.workspace) + 1 + len(filename) > len(staged) {return nil, 0, .Capacity}
	if os.make_directory(io.workspace) != nil {return nil, 0, .IO}
	used := copy(staged, io.workspace)
	used += copy(staged[used:], "/")
	used += copy(staged[used:], filename)
	io.staged = string(staged[:used])
	io.active = true
	return platform.Output_Transaction(data), used, .None
}

publish_output :: proc(data: rawptr, transaction: platform.Output_Transaction) -> platform.Output_Error {
	io := (^Probe_IO)(data)
	if rawptr(transaction) != data || !io.active {return .Invalid_Path}
	info, error := os.lstat(io.staged, context.allocator)
	if error != nil {return .Missing_Output}
	defer os.file_info_delete(info, context.allocator)
	if info.type != .Regular {return .Missing_Output}
	if os.rename(io.staged, io.output) != nil {return .IO}
	return .None
}

remove_if_present :: proc(path: string) -> bool {
	error := os.remove(path)
	if error == nil {return true}
	if general, is_general := error.(os.General_Error); is_general && general == .Not_Exist {return true}
	return false
}

release_output :: proc(data: rawptr, transaction: platform.Output_Transaction) -> platform.Output_Error {
	io := (^Probe_IO)(data)
	if rawptr(transaction) != data || !io.active {return .Invalid_Path}
	io.active = false
	staged_ok := remove_if_present(io.staged)
	_, filename := os.split_path(io.staged)
	stem := filename
	for i in 0..<len(filename) {if filename[i] == '.' {stem = filename[:i]}}
	lib_ok := remove_if_present(fmt.tprintf("%s/%s.lib", io.workspace, stem))
	exp_ok := remove_if_present(fmt.tprintf("%s/%s.exp", io.workspace, stem))
	if !staged_ok || !lib_ok || !exp_ok || os.remove(io.workspace) != nil {return .IO}
	return .None
}

main :: proc() {os.exit(run())}

run :: proc() -> int {
	if len(os.args) < 7 || len(os.args) > 62 {return 2}
	working_directory, directory_error := os.get_working_directory(context.allocator)
	if directory_error != nil {return 14}
	defer delete(working_directory, context.allocator)
	environment, env_error := os.environ(context.allocator)
	if env_error != nil {return 14}
	defer {
		for value in environment {delete(value, context.allocator)}
		delete(environment, context.allocator)
	}
	input: [56]string
	input[0] = os.args[4]
	for path, i in os.args[7:] {input[i + 1] = path}
	exports: [1]string
	mode: linker.Mode
	entry := ""
	switch os.args[6] {
	case "exe": mode = .Console_Executable; entry = os.args[5]
	case "dll": mode = .Shared_Library; exports[0] = os.args[5]
	case: return 2
	}
	request := linker.Request{linker = os.args[1], working_directory = working_directory, environment = environment, objects = input[:len(os.args) - 6], output = os.args[2], mode = mode, entry = entry}
	if mode == .Shared_Library {request.exports = exports[:]}
	description := target.Description{architecture = "amd64", operating_system = "windows", abi = "msvc", object_format = "coff", pointer_bits = 64, byte_order = .Little}
	io := Probe_IO{output = os.args[2], workspace = os.args[3]}
	executor := platform.windows_unlimited_process_executor()
	publisher := platform.Output_Publisher{&io, begin_output, publish_output, release_output}
	staged, options: [8192]u8
	arguments: [64]string
	stdout, stderr: [32768]u8
	result, error := linker.link_coff(request, description, executor, publisher, staged[:], arguments[:], options[:], stdout[:], stderr[:])
	os.write(os.stdout, stdout[:result.process.stdout_bytes])
	os.write(os.stderr, stderr[:result.process.stderr_bytes])
	if result.cleanup_error != .None {return 13}
	if error == .Process_Failed && result.process_error == .Launch_Failed {return 15}
	#partial switch error {
	case .None: return 0
	case .Link_Failed: return 10
	case .Publish_Failed: return 11
	case .Process_Failed: return 12
	case: return 14
	}
}
