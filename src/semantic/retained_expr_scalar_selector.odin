package semantic

import "../diagnostic"
import "../syntax"
import "core:mem"

@(private="package")
retained_scalar_selector_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base_id: syntax.Node_ID, base: Retained_Operand, source_type: Type_ID, member: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	info, info_error := type_info(data.artifact, source_type)
	if info_error != .None {return {}, info_error}
	if info.kind != .Basic || info.basic.untyped != .Invalid {return retained_expr_uncovered(input, report)}
	class, class_error := retained_value_class(data.artifact, source_type)
	if class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if class_error != .None {return {}, class_error}
	if class != .Bool && class != .Integer && class != .Float && class != .String {
		return retained_expr_uncovered(input, report)
	}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, base.type, &path, 0) {return retained_expr_uncovered(input, report)}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	type_name, rendered := render_member_type(data.artifact, base.type, input.description, mem.dynamic_arena_allocator(&arena))
	if !rendered {return retained_expr_uncovered(input, report)}
	return retained_value_selector_error(input, report, node, base_id, type_name, member, "SEM010")
}

@(private="package")
retained_value_selector_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base_id: syntax.Node_ID, type_name, member, code: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	base_node, base_error := syntax.node(input.tree, base_id)
	if base_error != .None {return {}, .Invalid_Value}
	if base_node.span.end < base_node.span.start || base_node.span.end - base_node.span.start > u64(max(int)) {
		return {}, .Invalid_Value
	}
	buffer := make([]u8, max(1, int(base_node.span.end - base_node.span.start)), input.scratch)
	if buffer == nil {return {}, .Allocation_Failed}
	defer delete(buffer, input.scratch)
	name, name_error := retained_simple_expression_text(input, base_id, buffer)
	if name_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if name_error != .None {return {}, name_error}
	constant_bytes := len("'") + len("' of type '") + len("' has no field '") + len("'")
	if len(name) > max(int) - constant_bytes ||
	   len(type_name) > max(int) - constant_bytes - len(name) ||
	   len(member) > max(int) - constant_bytes - len(name) - len(type_name) {
		return {}, .Too_Large
	}
	message := make([]u8, constant_bytes + len(name) + len(type_name) + len(member), input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, "'")
	at += copy(message[at:], name)
	at += copy(message[at:], "' of type '")
	at += copy(message[at:], type_name)
	at += copy(message[at:], "' has no field '")
	at += copy(message[at:], member)
	at += copy(message[at:], "'")
	finding := diagnostic.Message{code = code, severity = .Error, primary = base_node.span, message = string(message[:at])}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
