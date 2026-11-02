package platform

import "core:mem"
import win32 "core:sys/windows"

@(private="package", require_results)
windows_current_process_arguments :: proc(allocator: mem.Allocator) -> ([]string, Argument_Error) {
	command := win32.GetCommandLineW()
	if command == nil {return nil, .OS}
	count: i32
	wide := win32.CommandLineToArgvW(win32.wstring(command), &count)
	if wide == nil {return nil, .OS}
	arguments, error := windows_copy_arguments(wide, int(count), allocator)
	if win32.LocalFree(rawptr(wide)) != nil {destroy_process_arguments(&arguments, allocator); return nil, .OS}
	return arguments, error
}

@(private="package", require_results)
windows_copy_arguments :: proc(wide: [^]win32.wstring, count: int, allocator: mem.Allocator) -> ([]string, Argument_Error) {
	if wide == nil || count <= 0 {return nil, .OS}
	arguments, allocation_error := make([]string, int(count), allocator)
	if allocation_error != nil || len(arguments) != int(count) {delete(arguments, allocator); return nil, .Allocation_Failed}
	for i in 0..<count {
		argument, error := windows_copy_argument(wide[i], allocator)
		if error != .None {destroy_process_arguments(&arguments, allocator); return nil, error}
		arguments[i] = argument
	}
	return arguments, .None
}

@(private="package", require_results)
windows_copy_argument :: proc(wide: win32.wstring, allocator: mem.Allocator) -> (string, Argument_Error) {
	if wide == nil {return "", .OS}
	characters := cast([^]u16)wide
	length := 0
	for characters[length] != 0 {
		length += 1
		if length > 32767 {return "", .Invalid_Encoding}
	}
	if length == 0 {return "", .None}
	needed := win32.WideCharToMultiByte(win32.CP_UTF8, win32.WC_ERR_INVALID_CHARS, wide, i32(length), nil, 0, nil, nil)
	if needed <= 0 {return "", .Invalid_Encoding}
	bytes, bytes_error := make([]u8, int(needed), allocator)
	if bytes_error != nil || len(bytes) != int(needed) {delete(bytes, allocator); return "", .Allocation_Failed}
	written := win32.WideCharToMultiByte(win32.CP_UTF8, win32.WC_ERR_INVALID_CHARS, wide, i32(length), raw_data(bytes), needed, nil, nil)
	if written != needed {delete(bytes, allocator); return "", .Invalid_Encoding}
	return string(bytes), .None
}
