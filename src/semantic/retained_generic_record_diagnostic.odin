package semantic

import "../diagnostic"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_record_type_argument_error :: proc(input: Retained_Check_Input, name: string, report: ^Uncovered_Report) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None || node.span.end < node.span.start || node.span.end - node.span.start > u64(max(int)) {
		return .Invalid_Value
	}

	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	buffer := make([]u8, max(1, int(node.span.end - node.span.start)), scratch)
	if buffer == nil {return .Allocation_Failed}
	spelling, spelling_error := retained_simple_expression_text(input, input.node, buffer)
	if spelling_error == .Invalid_Kind {return retained_uncovered_node(input, report)}
	if spelling_error != .None {return spelling_error}
	message, allocation_error := make([dynamic]u8, 0, 64, scratch)
	if allocation_error != nil {return .Allocation_Failed}
	for part in ([?]string{"Expected a type for the argument '", name, "', got ", spelling}) {
		if error := retained_typeid_append(&message, part); error != .None {return error}
	}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM_RECORD_ARGUMENT", severity = .Error, primary = node.span, message = string(message[:]),
	})
}

@(private="package", require_results)
retained_generic_record_constant_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	node, error := syntax.node(input.tree, input.node)
	if error != .None {return .Invalid_Value}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM_RECORD_ARGUMENT", severity = .Error, primary = node.span,
		message = "Expected a constant value for this polymorphic type argument",
	})
}
