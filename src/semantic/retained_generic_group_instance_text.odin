package semantic

import "core:mem"

@(private="package", require_results)
retained_generic_group_instance_text :: proc(input: Retained_Check_Input, procedure: Type_ID, scratch: mem.Allocator) -> (string, Error) {
	artifact := (^Retained_Checker_Data)(input.checker).artifact
	data, data_error := artifact_data(artifact)
	if data_error != .None {return "", data_error}
	info, info_error := type_info(artifact, procedure)
	if info_error != .None {return "", info_error}
	if info.kind != .Proc {return "", .Invalid_Kind}
	convention, convention_ok := conv_canonical(data, info.conv_off, info.conv_len)
	if !convention_ok {return "", .Invalid_Value}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, scratch, scratch)
	defer mem.dynamic_arena_destroy(&arena)
	render_scratch := mem.dynamic_arena_allocator(&arena)
	parameters: [16]string
	count := 0
	result := ""
	for member in data.symbols {
		if member.scope != info.params && member.scope != info.results {continue}
		text, ok := render_member_type(artifact, member.type, input.description, render_scratch)
		if !ok {return "", .Uncovered_Construct}
		if member.scope == info.params {
			if count == len(parameters) {return "", .Uncovered_Construct}
			parameters[count] = text
			count += 1
		} else {
			if result != "" {return "", .Uncovered_Construct}
			result = text
		}
	}
	need := len("proc()")
	if convention != "" {
		if len(convention) > max(int) - need - 4 {return "", .Too_Large}
		need += len(convention) + 4
	}
	for text in parameters[:count] {
		if len(text) > max(int) - need - 2 {return "", .Too_Large}
		need += len(text) + 2
	}
	if result != "" {
		if len(result) > max(int) - need - 4 {return "", .Too_Large}
		need += len(result) + 4
	}
	buffer := make([]u8, need, scratch)
	if buffer == nil {return "", .Allocation_Failed}
	at := copy(buffer, "proc")
	if convention != "" {
		at += copy(buffer[at:], " \"")
		at += copy(buffer[at:], convention)
		at += copy(buffer[at:], "\" ")
	}
	at += copy(buffer[at:], "(")
	for text, index in parameters[:count] {
		if index != 0 {at += copy(buffer[at:], ", ")}
		at += copy(buffer[at:], text)
	}
	at += copy(buffer[at:], ")")
	if result != "" {
		at += copy(buffer[at:], " -> ")
		at += copy(buffer[at:], result)
	}
	return string(buffer[:at]), .None
}
