package platform

import win32 "core:sys/windows"

@(private="package", require_results)
windows_directory_error :: proc(path: string, check_enumeration: bool) -> File_Error {
	if len(path) == 0 {return .Invalid_Path}
	if len(path) >= int(max(i32)) {return .IO}
	wide := make([]u16, len(path) + 1, context.allocator)
	if wide == nil {return .IO}
	defer delete(wide, context.allocator)
	size := win32.MultiByteToWideChar(win32.CP_UTF8, win32.MB_ERR_INVALID_CHARS, raw_data(path), i32(len(path)), raw_data(wide), i32(len(path)))
	if size <= 0 {return .IO}
	wide[size] = 0
	required := win32.GetFullPathNameW(win32.wstring(raw_data(wide)), 0, nil, nil)
	if required == 0 {return .Invalid_Path}
	full := make([]u16, int(required) + 2, context.allocator)
	if full == nil {return .IO}
	defer delete(full, context.allocator)
	length := win32.GetFullPathNameW(win32.wstring(raw_data(wide)), required, win32.wstring(raw_data(full)), nil)
	if length == 0 || length >= required {return .Invalid_Path}
	attributes := win32.GetFileAttributesW(win32.wstring(raw_data(full)))
	if attributes == win32.INVALID_FILE_ATTRIBUTES {
		switch win32.GetLastError() {
		case win32.ERROR_FILE_NOT_FOUND: return .Not_Found
		case win32.ERROR_ACCESS_DENIED: return .Not_Directory
		case: return .Invalid_Path
		}
	}
	if attributes & win32.FILE_ATTRIBUTE_DIRECTORY == 0 {return .Not_Directory}
	if check_enumeration {
		full[length] = '/'
		full[length + 1] = '*'
		full[length + 2] = 0
		found: win32.WIN32_FIND_DATAW
		handle := win32.FindFirstFileW(win32.wstring(raw_data(full)), &found)
		if handle == win32.INVALID_HANDLE_VALUE {return .Directory_Unreadable}
		if !win32.FindClose(handle) {return .IO}
	}
	return .None
}
