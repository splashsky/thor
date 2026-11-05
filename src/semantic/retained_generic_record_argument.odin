package semantic

import "../diagnostic"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_record_value_type_argument_error :: proc(input: Retained_Check_Input, argument: syntax.Node_ID, type: Type_ID, report: ^Uncovered_Report) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	node, node_error := syntax.node(input.tree, argument)
	if node_error != .None {return .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	name, named := render_deref_type(data.artifact, type, input.description, scratch)
	if !named {return retained_uncovered_node(input, report)}
	prefix, suffix := "Cannot assign '", "', a type, to a polymorphic type argument"
	if len(name) > max(int) - len(prefix) - len(suffix) {return .Too_Large}
	text := make([]u8, len(prefix) + len(name) + len(suffix), scratch)
	if text == nil {return .Allocation_Failed}
	at := copy(text, prefix)
	at += copy(text[at:], name)
	copy(text[at:], suffix)
	if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM015", severity = .Error, primary = node.span, message = string(text),
	}); error != .None {return error}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM015", severity = .Error, primary = node.span,
		message = "Expected a constant value for this polymorphic type argument",
	})
}
