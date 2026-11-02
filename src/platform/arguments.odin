package platform

import "core:mem"
import "core:os"

Argument_Error :: enum {
	None,
	Invalid_Allocator,
	Invalid_Encoding,
	Allocation_Failed,
	OS,
}

@(require_results)
current_process_arguments :: proc(allocator: mem.Allocator) -> ([]string, Argument_Error) {
	if allocator.procedure == nil {return nil, .Invalid_Allocator}
	when ODIN_OS == .Windows {
		return windows_current_process_arguments(allocator)
	} else {
		return copy_os_arguments(allocator)
	}
}

@(private="package", require_results)
copy_os_arguments :: proc(allocator: mem.Allocator) -> ([]string, Argument_Error) {
	arguments, allocation_error := make([]string, len(os.args), allocator)
	if allocation_error != nil || len(arguments) != len(os.args) {delete(arguments, allocator); return nil, .Allocation_Failed}
	for value, i in os.args {
		if len(value) == 0 {continue}
		bytes, bytes_error := make([]u8, len(value), allocator)
		if bytes_error != nil || len(bytes) != len(value) {delete(bytes, allocator); destroy_process_arguments(&arguments, allocator); return nil, .Allocation_Failed}
		copy(bytes, value)
		arguments[i] = string(bytes)
	}
	return arguments, .None
}

destroy_process_arguments :: proc(arguments: ^[]string, allocator: mem.Allocator) {
	if arguments == nil {return}
	for value in arguments^ {if len(value) > 0 {delete(value, allocator)}}
	delete(arguments^, allocator)
	arguments^ = nil
}
