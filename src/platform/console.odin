package platform

import "core:os"

Console_Stream :: enum {
	Stdout,
	Stderr,
}

Console :: struct {
	data: rawptr,
	write: proc(data: rawptr, stream: Console_Stream, bytes: []u8),
	exit: proc(data: rawptr, code: int),
}

@(require_results)
default_console :: proc() -> Console {
	return {nil, console_write, console_exit}
}

@(private="package")
console_write :: proc(data: rawptr, stream: Console_Stream, bytes: []u8) {
	_ = data
	file := os.stdout if stream == .Stdout else os.stderr
	os.write(file, bytes)
}

@(private="package")
console_exit :: proc(data: rawptr, code: int) {
	_ = data
	os.exit(code)
}
