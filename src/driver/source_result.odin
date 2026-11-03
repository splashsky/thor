package driver

import "core:mem"

import "../diagnostic"
import "../platform"
import "../source"

Source_Owner :: distinct rawptr

Source_Result :: struct {
	snapshot: source.Snapshot,
	messages: []diagnostic.Message,
	finding_count: int,
	has_errors: bool,
	parse_phase: bool,
	complete: bool,
	tool_failure: string,
	owner: Source_Owner,
}

Source_Read_Error :: enum {
	None,
	Out_Of_Memory,
	Cannot_Read,
}

@(require_results)
compose_source_file :: proc(fs: platform.File_System, path: string, allocator: mem.Allocator, config: Build_Config, package_suffix := "") -> (Source_Result, Source_Read_Error) {
	if fs.read_file == nil {return {}, .Cannot_Read}
	buffer: []u8
	defer if buffer != nil {delete(buffer, allocator)}
	capacity := 65536
	for {
		buffer = make([]u8, capacity, allocator)
		if buffer == nil {return {}, .Out_Of_Memory}
		size, error := fs.read_file(path, buffer)
		if error == .None {
			if size < 0 || size > len(buffer) {return {}, .Cannot_Read}
			return compose_source(path, string(buffer[:size]), allocator, config, package_suffix), .None
		}
		if error != .Too_Large || capacity > max(int) / 2 {return {}, .Cannot_Read}
		delete(buffer, allocator)
		buffer = nil
		capacity *= 2
	}
}

@(require_results)
compose_source :: proc(name, text: string, allocator: mem.Allocator, config: Build_Config, package_suffix := "") -> Source_Result {
	owner, err := new(Check_Bundle, allocator)
	if err != nil || owner == nil {return Source_Result{tool_failure = "allocate"}}
	owner^ = check_text(name, text, allocator, config, package_suffix)
	return Source_Result{
		snapshot = owner.snapshot,
		messages = owner.messages[:owner.finding_count],
		finding_count = owner.finding_count,
		has_errors = owner.has_errors,
		parse_phase = owner.parse_phase,
		complete = owner.complete,
		tool_failure = owner.tool_failure,
		owner = Source_Owner(owner),
	}
}

destroy_source_result :: proc(result: ^Source_Result) {
	if result == nil {return}
	if result.owner != nil {
		owner := (^Check_Bundle)(result.owner)
		allocator := owner.allocator
		check_free(owner)
		free(owner, allocator)
	}
	result^ = {}
}
