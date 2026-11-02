package platform

import "core:os"
import win32 "core:sys/windows"

when ODIN_OS == .Windows {
	@(private="package")
	Win_Startup_Ex :: struct {
		startup: win32.STARTUPINFOW,
		attributes: rawptr,
	}

	@(private="package")
	Win_Init_Attributes :: #type proc "system" (rawptr, u32, u32, ^uintptr) -> win32.BOOL
	@(private="package")
	Win_Update_Attributes :: #type proc "system" (rawptr, u32, uintptr, rawptr, uintptr, rawptr, ^uintptr) -> win32.BOOL
	@(private="package")
	Win_Delete_Attributes :: #type proc "system" (rawptr)

	@(private="package")
	Win_Pipe_Reader :: struct {
		handle: win32.HANDLE,
		output: []u8,
		count: int,
		overflow: bool,
		failed: bool,
	}

	@(private="package")
	Win_Process_Resources :: struct {
		out_read, out_write, err_read, err_write: win32.HANDLE,
		null_input: win32.HANDLE,
		out_thread, err_thread: win32.HANDLE,
		out_reader, err_reader: ^Win_Pipe_Reader,
		process: win32.PROCESS_INFORMATION,
	}

	@(private="package", require_results)
	win_close :: proc(handle: ^win32.HANDLE) -> bool {
		if handle^ == nil || handle^ == win32.INVALID_HANDLE_VALUE {handle^ = nil; return true}
		if !win32.CloseHandle(handle^) {return false}
		handle^ = nil
		return true
	}

	@(private="package", require_results)
	win_cleanup :: proc(resources: ^Win_Process_Resources) -> bool {
		ok := true
		if !win_close(&resources.out_write) {ok = false}
		if !win_close(&resources.err_write) {ok = false}
		if !win_close(&resources.null_input) {ok = false}
		if resources.out_thread != nil {
			if win32.WaitForSingleObject(resources.out_thread, win32.INFINITE) != win32.WAIT_OBJECT_0 {ok = false}
			if !win_close(&resources.out_thread) {ok = false}
			if resources.out_reader.failed {ok = false}
			if !win_close(&resources.out_reader.handle) {ok = false}
		} else if !win_close(&resources.out_read) {ok = false}
		if resources.err_thread != nil {
			if win32.WaitForSingleObject(resources.err_thread, win32.INFINITE) != win32.WAIT_OBJECT_0 {ok = false}
			if !win_close(&resources.err_thread) {ok = false}
			if resources.err_reader.failed {ok = false}
			if !win_close(&resources.err_reader.handle) {ok = false}
		} else if !win_close(&resources.err_read) {ok = false}
		if !win_close(&resources.process.hThread) {ok = false}
		if !win_close(&resources.process.hProcess) {ok = false}
		return ok
	}

	@(private="package", require_results)
	win_finish :: proc(resources: ^Win_Process_Resources, outcome: Process_Outcome, error: Process_Error) -> (Process_Outcome, Process_Error) {
		if !win_cleanup(resources) {return outcome, .IO}
		return outcome, error
	}

	@(private="package")
	win_pipe_read :: proc "system" (data: rawptr) -> u32 {
		reader := (^Win_Pipe_Reader)(data)
		buffer: [4096]u8
		for {
			read: u32
			ok := win32.ReadFile(reader.handle, &buffer[0], u32(len(buffer)), &read, nil)
			if read > 0 {
				copied := copy(reader.output[reader.count:], buffer[:int(read)])
				reader.count += copied
				if copied != int(read) {reader.overflow = true}
			}
			if !ok {
				if win32.GetLastError() != win32.ERROR_BROKEN_PIPE {reader.failed = true}
				break
			}
			// A successful zero-byte pipe read is not end-of-file on Windows.
			if read == 0 {continue}
		}
		if !win32.CloseHandle(reader.handle) {reader.failed = true} else {reader.handle = nil}
		return 0
	}

	@(private="package", require_results)
	win_no_nul :: proc(value: string) -> bool {
		for byte in value {if byte == 0 {return false}}
		return true
	}

	@(private="package", require_results)
	win_ascii_env_key :: proc(value: string) -> (string, bool) {
		for i in 0..<len(value) {
			if value[i] == 0 {return "", false}
			if value[i] == '=' {return value[:i], i > 0}
			if value[i] >= 0x80 {return "", false}
		}
		return "", false
	}

	@(private="package", require_results)
	win_env_compare :: proc(a, b: string) -> int {
		for i in 0..<min(len(a), len(b)) {
			x, y := a[i], b[i]
			if x >= 'a' && x <= 'z' {x -= 'a' - 'A'}
			if y >= 'a' && y <= 'z' {y -= 'a' - 'A'}
			if x < y {return -1}
			if x > y {return 1}
		}
		if len(a) < len(b) {return -1}
		if len(a) > len(b) {return 1}
		return 0
	}

	@(private="package", require_results)
	win_environment :: proc(items: []string) -> ([]u8, Process_Error) {
		if len(items) == 0 {return nil, .Invalid_Request}
		order, order_error := make([]int, len(items), context.allocator)
		if order_error != nil || len(order) != len(items) {delete(order, context.allocator); return nil, .IO}
		defer delete(order, context.allocator)
		total: u64 = 0
		for item, i in items {
			_, valid := win_ascii_env_key(item)
			if !valid || !win_no_nul(item) {return nil, .Invalid_Request}
			if u64(len(item)) + 1 > u64(max(i32)) - total {return nil, .Invalid_Request}
			total += u64(len(item)) + 1
			order[i] = i
		}
		for i in 1..<len(order) {
			j := i
			for j > 0 {
				left, _ := win_ascii_env_key(items[order[j - 1]])
				right, _ := win_ascii_env_key(items[order[j]])
				if win_env_compare(left, right) <= 0 {break}
				order[j - 1], order[j] = order[j], order[j - 1]
				j -= 1
			}
		}
		for i in 1..<len(order) {
			left, _ := win_ascii_env_key(items[order[i - 1]])
			right, _ := win_ascii_env_key(items[order[i]])
			if win_env_compare(left, right) == 0 {return nil, .Invalid_Request}
		}
		bytes, bytes_error := make([]u8, int(total), context.allocator)
		if bytes_error != nil || len(bytes) != int(total) {delete(bytes, context.allocator); return nil, .IO}
		at := 0
		for index in order {
			at += copy(bytes[at:], items[index])
			bytes[at] = 0
			at += 1
		}
		return bytes, .None
	}

	@(private="package", require_results)
	win_command_line :: proc(command: []string) -> ([]u8, int, Process_Error) {
		if len(command) == 0 || len(command[0]) == 0 {return nil, 0, .Invalid_Request}
		total: u64 = 0
		for item in command {
			if !win_no_nul(item) || total > u64(max(i32)) - 3 || u64(len(item)) > (u64(max(i32)) - total - 3) / 2 {return nil, 0, .Invalid_Request}
			total += u64(len(item)) * 2 + 3
		}
		for byte in command[0] {if byte == '"' {return nil, 0, .Invalid_Request}}
		bytes, bytes_error := make([]u8, int(total), context.allocator)
		if bytes_error != nil || len(bytes) != int(total) {delete(bytes, context.allocator); return nil, 0, .IO}
		at := 0
		for arg, index in command {
			if index > 0 {bytes[at] = ' '; at += 1}
			bytes[at] = '"'; at += 1
			i := 0
			for i < len(arg) {
				slashes := 0
				for i < len(arg) && arg[i] == '\\' {slashes += 1; i += 1}
				if i == len(arg) {
					for _ in 0..<slashes * 2 {bytes[at] = '\\'; at += 1}
					break
				}
				if arg[i] == '"' {
					for _ in 0..<slashes * 2 + 1 {bytes[at] = '\\'; at += 1}
				} else {
					for _ in 0..<slashes {bytes[at] = '\\'; at += 1}
				}
				bytes[at] = arg[i]; at += 1; i += 1
			}
			bytes[at] = '"'; at += 1
		}
		return bytes, at, .None
	}

	@(private="package", require_results)
	win_wide :: proc(input: string) -> ([]u16, int, Process_Error) {
		if len(input) == 0 || len(input) >= int(max(i32)) {return nil, 0, .Invalid_Request}
		buffer, buffer_error := make([]u16, len(input) + 1, context.allocator)
		if buffer_error != nil || len(buffer) != len(input) + 1 {delete(buffer, context.allocator); return nil, 0, .IO}
		converted := win32.utf8_to_utf16(buffer, input)
		if converted == nil {delete(buffer, context.allocator); return nil, 0, .Invalid_Request}
		return buffer, len(converted), .None
	}

	@(private="package")
	windows_unlimited_process_run :: proc(data: rawptr, request: Process_Request, stdout, stderr: []u8) -> (Process_Outcome, Process_Error) {
		_ = data
		if request.deadline_ns != 0 || request.cancellation.is_cancelled != nil || request.cancellation.data != nil || len(request.stdin) != 0 || len(request.command) == 0 || !os.is_absolute_path(request.command[0]) || !os.is_absolute_path(request.working_directory) || !win_no_nul(request.working_directory) {return {}, .Invalid_Request}
		command, command_size, command_error := win_command_line(request.command)
		if command_error != .None {return {}, command_error}
		defer delete(command, context.allocator)
		environment, environment_error := win_environment(request.environment)
		if environment_error != .None {return {}, environment_error}
		defer delete(environment, context.allocator)
		application, _, application_error := win_wide(request.command[0])
		if application_error != .None {return {}, application_error}
		defer delete(application, context.allocator)
		working, _, working_error := win_wide(request.working_directory)
		if working_error != .None {return {}, working_error}
		defer delete(working, context.allocator)
		command_wide, command_units, command_wide_error := win_wide(string(command[:command_size]))
		if command_wide_error != .None {return {}, command_wide_error}
		defer delete(command_wide, context.allocator)
		environment_wide, _, environment_wide_error := win_wide(string(environment))
		if environment_wide_error != .None {return {}, environment_wide_error}
		defer delete(environment_wide, context.allocator)
		// CreateProcessW limits the complete command line, including NUL, to 32767 UTF-16 units.
		if command_units > 32766 {return {}, .Invalid_Request}
		module := win32.GetModuleHandleW(win32.L("kernel32.dll"))
		if module == nil {return {}, .IO}
		initialize := cast(Win_Init_Attributes) win32.GetProcAddress(module, "InitializeProcThreadAttributeList")
		update := cast(Win_Update_Attributes) win32.GetProcAddress(module, "UpdateProcThreadAttribute")
		remove := cast(Win_Delete_Attributes) win32.GetProcAddress(module, "DeleteProcThreadAttributeList")
		if initialize == nil || update == nil || remove == nil {return {}, .IO}
		attribute_size: uintptr
		_ = initialize(nil, 1, 0, &attribute_size)
		if attribute_size == 0 || attribute_size > uintptr(max(int)) - uintptr(size_of(uintptr)) {return {}, .IO}
		attribute_words := (int(attribute_size) + size_of(uintptr) - 1) / size_of(uintptr)
		storage, storage_error := make([]uintptr, attribute_words, context.allocator)
		if storage_error != nil || len(storage) != attribute_words {delete(storage, context.allocator); return {}, .IO}
		defer delete(storage, context.allocator)
		attributes := rawptr(raw_data(storage))
		if !initialize(attributes, 1, 0, &attribute_size) {return {}, .IO}
		defer remove(attributes)
		security := win32.SECURITY_ATTRIBUTES{nLength = u32(size_of(win32.SECURITY_ATTRIBUTES)), bInheritHandle = true}
		resources: Win_Process_Resources
		out_reader := Win_Pipe_Reader{output = stdout}
		err_reader := Win_Pipe_Reader{output = stderr}
		if !win32.CreatePipe(&resources.out_read, &resources.out_write, &security, 0) || !win32.SetHandleInformation(resources.out_read, win32.HANDLE_FLAG_INHERIT, 0) {return win_finish(&resources, {}, .IO)}
		if !win32.CreatePipe(&resources.err_read, &resources.err_write, &security, 0) || !win32.SetHandleInformation(resources.err_read, win32.HANDLE_FLAG_INHERIT, 0) {return win_finish(&resources, {}, .IO)}
		resources.null_input = win32.CreateFileW(win32.L("NUL"), win32.GENERIC_READ, win32.FILE_SHARE_READ | win32.FILE_SHARE_WRITE, &security, win32.OPEN_EXISTING, win32.FILE_ATTRIBUTE_NORMAL, nil)
		if resources.null_input == nil || resources.null_input == win32.INVALID_HANDLE_VALUE {return win_finish(&resources, {}, .IO)}
		out_reader.handle = resources.out_read
		err_reader.handle = resources.err_read
		resources.out_thread = win32.CreateThread(nil, 0, win_pipe_read, &out_reader, 0, nil)
		if resources.out_thread == nil {return win_finish(&resources, {}, .IO)}
		resources.out_reader = &out_reader
		resources.out_read = nil
		resources.err_thread = win32.CreateThread(nil, 0, win_pipe_read, &err_reader, 0, nil)
		if resources.err_thread == nil {return win_finish(&resources, {}, .IO)}
		resources.err_reader = &err_reader
		resources.err_read = nil
		inherited := [3]win32.HANDLE{resources.null_input, resources.out_write, resources.err_write}
		if !update(attributes, 0, 0x00020002, &inherited[0], uintptr(size_of(inherited)), nil, nil) {return win_finish(&resources, {}, .IO)}
		startup := Win_Startup_Ex{startup = {cb = u32(size_of(Win_Startup_Ex)), dwFlags = win32.STARTF_USESTDHANDLES, hStdInput = resources.null_input, hStdOutput = resources.out_write, hStdError = resources.err_write}, attributes = attributes}
		if !win32.CreateProcessW(win32.LPCWSTR(raw_data(application)), win32.LPCWSTR(raw_data(command_wide)), nil, nil, true, win32.EXTENDED_STARTUPINFO_PRESENT | win32.CREATE_UNICODE_ENVIRONMENT, rawptr(raw_data(environment_wide)), win32.LPCWSTR(raw_data(working)), &startup.startup, &resources.process) {return win_finish(&resources, {}, .Launch_Failed)}
		closed_out := win_close(&resources.out_write)
		closed_err := win_close(&resources.err_write)
		closed_input := win_close(&resources.null_input)
		if !closed_out || !closed_err || !closed_input {
			_ = win32.TerminateProcess(resources.process.hProcess, 9)
			_ = win32.WaitForSingleObject(resources.process.hProcess, win32.INFINITE)
			return win_finish(&resources, {}, .IO)
		}
		out_done, err_done := false, false
		for {
			handles: [3]win32.HANDLE
			handles[0] = resources.process.hProcess
			handle_count := 1
			out_index, err_index := -1, -1
			if !out_done {out_index = handle_count; handles[handle_count] = resources.out_thread; handle_count += 1}
			if !err_done {err_index = handle_count; handles[handle_count] = resources.err_thread; handle_count += 1}
			wait := win32.WaitForMultipleObjects(u32(handle_count), &handles[0], false, win32.INFINITE)
			if wait == win32.WAIT_OBJECT_0 {break}
			failed := false
			if out_index >= 0 && wait == win32.WAIT_OBJECT_0 + u32(out_index) {
				out_done = true
				failed = out_reader.failed
			} else if err_index >= 0 && wait == win32.WAIT_OBJECT_0 + u32(err_index) {
				err_done = true
				failed = err_reader.failed
			} else {failed = true}
			if failed {
				_ = win32.TerminateProcess(resources.process.hProcess, 9)
				_ = win32.WaitForSingleObject(resources.process.hProcess, win32.INFINITE)
				return win_finish(&resources, {}, .IO)
			}
		}
		exit_code: u32
		if !win32.GetExitCodeProcess(resources.process.hProcess, &exit_code) {return win_finish(&resources, {}, .IO)}
		if win32.WaitForSingleObject(resources.out_thread, win32.INFINITE) != win32.WAIT_OBJECT_0 || win32.WaitForSingleObject(resources.err_thread, win32.INFINITE) != win32.WAIT_OBJECT_0 {return win_finish(&resources, {}, .IO)}
		result := Process_Outcome{stdout_bytes = out_reader.count, stderr_bytes = err_reader.count}
		if out_reader.failed || err_reader.failed {return win_finish(&resources, result, .IO)}
		if exit_code > u32(max(i32)) {return win_finish(&resources, result, .Abnormal_Exit)}
		result.exit_code = i32(exit_code)
		if out_reader.overflow || err_reader.overflow {return win_finish(&resources, result, .Output_Too_Large)}
		return win_finish(&resources, result, .None)
	}
}
