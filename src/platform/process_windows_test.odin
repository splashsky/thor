package platform

import "core:mem"
import "core:os"
import "core:testing"
import win32 "core:sys/windows"

when ODIN_OS == .Windows {
	@(private="package")
	Win_Test_Failure_Allocator :: struct {
		backing: mem.Allocator,
		remaining: int,
	}

	@(private="package")
	win_test_failure_allocator :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old_memory: rawptr, old_size: int, loc := #caller_location) -> ([]byte, mem.Allocator_Error) {
		state := (^Win_Test_Failure_Allocator)(data)
		if mode == .Alloc || mode == .Alloc_Non_Zeroed {
			if state.remaining == 0 {return nil, .Out_Of_Memory}
			state.remaining -= 1
		}
		return state.backing.procedure(state.backing.data, mode, size, alignment, old_memory, old_size, loc)
	}

	@(test)
	windows_process_arguments_and_environment_are_exact :: proc(t: ^testing.T) {
		tracker: mem.Tracking_Allocator
		mem.tracking_allocator_init(&tracker, context.allocator)
		defer mem.tracking_allocator_destroy(&tracker)
		context.allocator = mem.tracking_allocator(&tracker)
		command := [5]string{"C:\\tool.exe", "", "a b", "x\"y", "tail\\"}
		bytes, count, error := win_command_line(command[:])
		testing.expect_value(t, error, Process_Error.None)
		testing.expect_value(t, string(bytes[:count]), `"C:\tool.exe" "" "a b" "x\"y" "tail\\"`)
		delete(bytes, context.allocator)
		env := [3]string{"Z=last", "a=first", "C=\u03bb"}
		block, env_error := win_environment(env[:])
		testing.expect_value(t, env_error, Process_Error.None)
		testing.expect_value(t, string(block), "a=first\x00C=\u03bb\x00Z=last\x00")
		delete(block, context.allocator)
		wide, count16, wide_error := win_wide("a\u03bb")
		testing.expect_value(t, wide_error, Process_Error.None)
		testing.expect_value(t, count16, 2)
		testing.expect_value(t, wide[2], u16(0))
		delete(wide, context.allocator)
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}

	@(test)
	windows_process_rejects_unrepresentable_requests :: proc(t: ^testing.T) {
		duplicate := [2]string{"KEY=one", "key=two"}
		_, duplicate_error := win_environment(duplicate[:])
		testing.expect_value(t, duplicate_error, Process_Error.Invalid_Request)
		malformed := [1]string{"NO_SEPARATOR"}
		_, malformed_error := win_environment(malformed[:])
		testing.expect_value(t, malformed_error, Process_Error.Invalid_Request)
		unicode_key := [1]string{"\u03bb=value"}
		_, unicode_error := win_environment(unicode_key[:])
		testing.expect_value(t, unicode_error, Process_Error.Invalid_Request)
		embedded_nul := [1]string{"A=x\x00y"}
		_, nul_error := win_environment(embedded_nul[:])
		testing.expect_value(t, nul_error, Process_Error.Invalid_Request)
		invalid_utf8 := [1]u8{0xff}
		_, _, wide_error := win_wide(string(invalid_utf8[:]))
		testing.expect_value(t, wide_error, Process_Error.Invalid_Request)
		executor := windows_unlimited_process_executor()
		command := [1]string{"relative.exe"}
		environment := [1]string{"A=B"}
		request := Process_Request{command = command[:], working_directory = "C:\\", environment = environment[:]}
		_, request_error := executor.run(executor.data, request, nil, nil)
		testing.expect_value(t, request_error, Process_Error.Invalid_Request)
		request.deadline_ns = 1
		_, request_error = executor.run(executor.data, request, nil, nil)
		testing.expect_value(t, request_error, Process_Error.Invalid_Request)
	}

	@(test)
	windows_process_reports_handle_cleanup_failure :: proc(t: ^testing.T) {
		handle := win32.CreateEventW(nil, true, false, nil)
		if !testing.expect(t, handle != nil) {return}
		if !testing.expect(t, win32.SetHandleInformation(handle, win32.HANDLE_FLAG_PROTECT_FROM_CLOSE, win32.HANDLE_FLAG_PROTECT_FROM_CLOSE) == true) {
			_ = win32.CloseHandle(handle)
			return
		}
		resources := Win_Process_Resources{null_input = handle}
		_, error := win_finish(&resources, {}, .Launch_Failed)
		testing.expect_value(t, error, Process_Error.IO)
		testing.expect(t, resources.null_input == handle)
		testing.expect(t, win32.SetHandleInformation(handle, win32.HANDLE_FLAG_PROTECT_FROM_CLOSE, 0) == true)
		testing.expect(t, win_close(&resources.null_input))
	}

	@(test)
	windows_process_releases_prelaunch_allocations :: proc(t: ^testing.T) {
		base := context.allocator
		defer context.allocator = base
		working, directory_error := os.get_working_directory(base)
		if !testing.expect(t, directory_error == nil) {return}
		defer delete(working, base)
		path: [32768]u8
		if !testing.expect(t, len(working) + len("/__missing_process_test__.exe") <= len(path)) {return}
		used := copy(path[:], working)
		used += copy(path[used:], "/__missing_process_test__.exe")
		info, stat_error := os.lstat(string(path[:used]), base)
		if stat_error == nil {os.file_info_delete(info, base); testing.expect(t, false, "test executable path already exists"); return}
		if missing, is_general := stat_error.(os.General_Error); !is_general || missing != .Not_Exist {testing.expect(t, false, "cannot establish that the test path is absent"); return}
		command := [1]string{string(path[:used])}
		environment := [1]string{"A=B"}
		request := Process_Request{command = command[:], working_directory = working, environment = environment[:]}
		tracker: mem.Tracking_Allocator
		mem.tracking_allocator_init(&tracker, base)
		defer mem.tracking_allocator_destroy(&tracker)
		executor := windows_unlimited_process_executor()
		complete := false
		for limit in 0..<32 {
			state := Win_Test_Failure_Allocator{mem.tracking_allocator(&tracker), limit}
			context.allocator = mem.Allocator{win_test_failure_allocator, &state}
			_, error := executor.run(executor.data, request, nil, nil)
			if error == .Launch_Failed {complete = true} else {testing.expect_value(t, error, Process_Error.IO)}
			testing.expect_value(t, len(tracker.allocation_map), 0)
			if complete {break}
		}
		testing.expect(t, complete)
	}

	@(test)
	windows_arguments_copy_utf16_and_release_failures :: proc(t: ^testing.T) {
		first := [3]u16{'a', 'b', 0}
		empty := [1]u16{0}
		unicode := [3]u16{0xd83e, 0xdd8a, 0}
		invalid := [2]u16{0xd800, 0}
		wide := [3]win32.wstring{win32.wstring(&first[0]), win32.wstring(&empty[0]), win32.wstring(&unicode[0])}
		tracker: mem.Tracking_Allocator
		mem.tracking_allocator_init(&tracker, context.allocator)
		defer mem.tracking_allocator_destroy(&tracker)
		allocator := mem.tracking_allocator(&tracker)
		for limit in 0..<3 {
			state := Win_Test_Failure_Allocator{allocator, limit}
			arguments, error := windows_copy_arguments(&wide[0], len(wide), mem.Allocator{win_test_failure_allocator, &state})
			testing.expect_value(t, error, Argument_Error.Allocation_Failed)
			testing.expect(t, arguments == nil)
			testing.expect_value(t, len(tracker.allocation_map), 0)
		}
		arguments, error := windows_copy_arguments(&wide[0], len(wide), allocator)
		if testing.expect_value(t, error, Argument_Error.None) {
			testing.expect_value(t, arguments[0], "ab")
			testing.expect_value(t, arguments[1], "")
			testing.expect_value(t, arguments[2], "\U0001f98a")
			destroy_process_arguments(&arguments, allocator)
			testing.expect(t, arguments == nil)
		}
		wide[2] = win32.wstring(&invalid[0])
		arguments, error = windows_copy_arguments(&wide[0], len(wide), allocator)
		testing.expect_value(t, error, Argument_Error.Invalid_Encoding)
		testing.expect(t, arguments == nil)
		testing.expect_value(t, len(tracker.allocation_map), 0)
		_, error = current_process_arguments(mem.nil_allocator())
		testing.expect_value(t, error, Argument_Error.Allocation_Failed)
	}
} else {
	@(test)
	windows_process_is_unavailable_without_allocation :: proc(t: ^testing.T) {
		context.allocator = mem.nil_allocator()
		executor := windows_unlimited_process_executor()
		command := [1]string{os.args[0]}
		_, error := executor.run(executor.data, Process_Request{command = command[:], deadline_ns = u64(win32.INFINITE)}, nil, nil)
		testing.expect_value(t, error, Process_Error.Invalid_Request)
	}
}
