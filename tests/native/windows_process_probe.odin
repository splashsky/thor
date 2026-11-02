package main

import "core:fmt"
import "core:os"
import "core:strings"
import "core:thread"
import win32 "core:sys/windows"

import "seam:platform"

cancelled :: proc(data: rawptr) -> bool {_ = data; return true}

Parallel_Process :: struct {
	request: platform.Process_Request,
	passed: bool,
}

parallel_process :: proc(worker: ^thread.Thread) {
	state := (^Parallel_Process)(worker.data)
	stdout := make([]u8, 262144, context.allocator)
	stderr := make([]u8, 262144, context.allocator)
	defer delete(stdout, context.allocator)
	defer delete(stderr, context.allocator)
	if stdout == nil || stderr == nil {return}
	executor := platform.windows_unlimited_process_executor()
	result, error := executor.run(executor.data, state.request, stdout, stderr)
	state.passed = error == .None && result.exit_code == 23 && result.stdout_bytes > 180000 && result.stderr_bytes == 180004 && strings.contains(string(stdout[:result.stdout_bytes]), `"leaked":false`)
}

write_all :: proc(file: ^os.File, bytes: []u8) -> bool {
	remaining := bytes
	for len(remaining) > 0 {
		count, error := os.write(file, remaining)
		if error != nil || count <= 0 {return false}
		remaining = remaining[count:]
	}
	return true
}

main :: proc() {os.exit(run())}

run :: proc() -> int {
	if len(os.args) < 5 {return 2}
	working_directory, directory_error := os.get_working_directory(context.allocator)
	if directory_error != nil {return 70}
	defer delete(working_directory, context.allocator)
	system_root, exists := os.lookup_env("SystemRoot", context.allocator)
	if !exists {return 70}
	defer delete(system_root, context.allocator)
	secret_path := os.args[2]
	if secret_path == "__local_secret__" {secret_path = fmt.tprintf("%s/private handle", working_directory)}
	path_wide: [32768]u16
	if win32.utf8_to_utf16(path_wide[:], secret_path) == nil {return 70}
	security := win32.SECURITY_ATTRIBUTES{nLength = u32(size_of(win32.SECURITY_ATTRIBUTES)), bInheritHandle = true}
	private_handle := win32.CreateFileW(win32.LPCWSTR(&path_wide[0]), win32.GENERIC_READ, win32.FILE_SHARE_READ | win32.FILE_SHARE_WRITE, &security, win32.OPEN_EXISTING, win32.FILE_ATTRIBUTE_NORMAL, nil)
	if private_handle == nil || private_handle == win32.INVALID_HANDLE_VALUE {return 70}
	defer win32.CloseHandle(private_handle)
	command := make([]string, len(os.args) - 3 + 1, context.allocator)
	if command == nil {return 70}
	defer delete(command, context.allocator)
	copy(command, os.args[3:])
	for &argument in command {
		if argument == "__unicode__" {argument = "\u03bb"}
		if argument == "__local_marker__" {argument = fmt.tprintf("%s/started", working_directory)}
		if argument == "__local_executable__" {argument = fmt.tprintf("%s/child_\u03bb.exe", working_directory)}
	}
	command[len(command) - 1] = fmt.tprintf("%d", uintptr(private_handle))
	environment := [2]string{fmt.tprintf("SystemRoot=%s", system_root), "PROBE_VALUE=explicit_\u03bb"}
	request := platform.Process_Request{command = command, working_directory = working_directory, environment = environment[:]}
	stdout := make([]u8, 262144, context.allocator)
	stderr := make([]u8, 262144, context.allocator)
	if stdout == nil || stderr == nil {delete(stdout, context.allocator); delete(stderr, context.allocator); return 70}
	defer delete(stdout, context.allocator)
	defer delete(stderr, context.allocator)
	out_view, err_view := stdout, stderr
	switch os.args[1] {
	case "overflow": out_view = stdout[:32]; err_view = stderr[:32]
	case "deadline": request.deadline_ns = 1
	case "cancel": request.cancellation = {nil, cancelled}
	case "stdin": request.stdin = []u8{1}
	case "duplicate": request.environment = []string{"A=one", "a=two"}
	case "empty_environment": request.environment = nil
	case "relative": request.command[0] = "relative.exe"
	case:
	}
	executor := platform.windows_unlimited_process_executor()
	if os.args[1] == "parallel" {
		first_command := make([]string, len(command), context.allocator)
		second_command := make([]string, len(command), context.allocator)
		if first_command == nil || second_command == nil {delete(first_command, context.allocator); delete(second_command, context.allocator); return 70}
		defer delete(first_command, context.allocator)
		defer delete(second_command, context.allocator)
		copy(first_command, command)
		copy(second_command, command)
		first_command[2] = fmt.tprintf("%s.0", command[2])
		second_command[2] = fmt.tprintf("%s.1", command[2])
		first := Parallel_Process{request = request}
		second := Parallel_Process{request = request}
		first.request.command = first_command
		second.request.command = second_command
		first_thread := thread.create(parallel_process)
		if first_thread == nil {return 70}
		first_thread.data = &first
		thread.start(first_thread)
		second_thread := thread.create(parallel_process)
		if second_thread == nil {thread.join(first_thread); thread.destroy(first_thread); return 70}
		second_thread.data = &second
		thread.start(second_thread)
		thread.join(first_thread)
		thread.join(second_thread)
		thread.destroy(first_thread)
		thread.destroy(second_thread)
		if !first.passed || !second.passed {return 70}
		os.write_string(os.stdout, "parallel complete\n")
		return 0
	}
	if os.args[1] == "handles" {
		get_handle_count := cast(proc "system" (win32.HANDLE, ^u32) -> win32.BOOL) win32.GetProcAddress(win32.GetModuleHandleW(win32.L("kernel32.dll")), "GetProcessHandleCount")
		if get_handle_count == nil {return 70}
		warm, warm_error := executor.run(executor.data, request, out_view, err_view)
		if warm_error != .None || warm.exit_code != 23 {return 70}
		before, after: u32
		if !get_handle_count(win32.GetCurrentProcess(), &before) {return 70}
		for _ in 0..<12 {
			result, error := executor.run(executor.data, request, out_view, err_view)
			if error != .None || result.exit_code != 23 {return 70}
		}
		if !get_handle_count(win32.GetCurrentProcess(), &after) || after != before {return 70}
		os.write_string(os.stdout, "handles stable\n")
		return 0
	}
	result, error := executor.run(executor.data, request, out_view, err_view)
	if !write_all(os.stdout, out_view[:result.stdout_bytes]) || !write_all(os.stderr, err_view[:result.stderr_bytes]) {return 70}
	#partial switch error {
	case .None: return int(result.exit_code)
	case .Output_Too_Large: return 61
	case .Invalid_Request: return 62
	case .Launch_Failed: return 63
	case .Abnormal_Exit: return 64
	case .IO: return 65
	}
	return 66
}
