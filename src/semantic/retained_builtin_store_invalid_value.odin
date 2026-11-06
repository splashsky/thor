package semantic

import "../diagnostic"
import "../syntax"
import "core:mem"

@(private="package")
retained_builtin_store_invalid_value :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, value: Retained_Operand, destination: Type_ID) -> (Retained_Operand, bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	if value.mode == .Invalid {return {}, false, .None}
	if value.mode != .Type && value.type == 0 {return {}, false, retained_uncovered_builtin(input, id, report)}
	nil_value := false
	if value.mode != .Type {
		basic, basic_error := retained_basic_info(data.artifact, value.type)
		if basic_error == .Invalid_Kind {return {}, false, .None}
		if basic_error != .None {return {}, false, basic_error}
		if basic.untyped != .Nil {return {}, false, .None}
		if value.mode != .Value || value.exact != 0 {return {}, false, retained_uncovered_builtin(input, id, report)}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, false, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, destination, &path, 0) {
			return {}, false, retained_uncovered_builtin(input, id, report)
		}
		nilable, nil_error := retained_nilable(data.artifact, destination)
		if nil_error == .Invalid_Kind {return {}, false, retained_uncovered_builtin(input, id, report)}
		if nil_error != .None {return {}, false, nil_error}
		if nilable {return {}, false, .None}
		nil_value = true
	}
	if input.diagnostics == nil {return {}, false, retained_uncovered_builtin(input, id, report)}
	argument, argument_error := syntax.node(input.tree, value.provenance.id)
	if argument_error != .None || argument.span.end < argument.span.start ||
	   argument.span.end - argument.span.start > u64(max(int)) {return {}, false, .Invalid_Value}
	spelling_buffer := make([]u8, max(1, int(argument.span.end - argument.span.start)), input.scratch)
	if spelling_buffer == nil {return {}, false, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, value.provenance.id, spelling_buffer)
	if spelling_error == .Invalid_Kind {return {}, false, retained_uncovered_builtin(input, id, report)}
	if spelling_error != .None {return {}, false, spelling_error}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	type_name := ""
	if nil_value {
		rendered: bool
		type_name, rendered = render_deref_type(data.artifact, destination, input.description, mem.dynamic_arena_allocator(&arena))
		if !rendered {return {}, false, retained_uncovered_builtin(input, id, report)}
	}
	prefix, middle, suffix := "'", "", "' is not an expression but a type, in this context it is ambiguous"
	if nil_value {prefix, middle, suffix = "Cannot convert untyped value '", "' to '", "' from 'untyped nil'"}
	parts := [?]string{prefix, spelling, middle, type_name, suffix}
	size := 0
	for part in parts {
		if len(part) > max(int) - size {return {}, false, .Too_Large}
		size += len(part)
	}
	text := make([]u8, size, input.scratch)
	if text == nil {return {}, false, .Allocation_Failed}
	defer delete(text, input.scratch)
	at := 0
	for part in parts {at += copy(text[at:], part)}
	if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM016", severity = .Error, primary = argument.span, message = string(text),
	}); error != .None {return {}, false, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, true, .None
}
