package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_mismatch :: proc(input, definition: Retained_Check_Input, pattern: syntax.Node_ID, actual: Type_ID, argument, first: syntax.Node_ID, owner: Symbol_ID, callee_span: source.Span, report: ^Uncovered_Report) -> (bool, Error) {
	if input.diagnostics == nil {return false, .None}
	inner, node, shape_error := retained_builtin_unparen(definition.tree, pattern)
	if shape_error != .None {return false, shape_error}
	constrained := false
	if node.kind == .Polymorphic_Type {
		marker, marker_error := syntax.first_child(definition.tree, inner)
		if marker_error != .None || marker == 0 {return false, .Invalid_Value}
		name, name_error := syntax.next_sibling(definition.tree, marker)
		if name_error != .None || name == 0 {return false, .Invalid_Value}
		slash, slash_error := syntax.next_sibling(definition.tree, name)
		if slash_error != .None {return false, .Invalid_Value}
		if slash != 0 {
			inner, slash_error = syntax.next_sibling(definition.tree, slash)
			if slash_error != .None || inner == 0 {return false, .Invalid_Value}
			constrained = true
		}
	}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	render_input := definition
	render_input.scratch = scratch
	pattern_text, allocation_error := make([dynamic]u8, 0, 64, scratch)
	if allocation_error != nil {return false, .Allocation_Failed}
	if render_error := retained_generic_pattern_render(render_input, inner, &pattern_text, report, 0); render_error == .Uncovered_Construct {
		return false, .None
	} else if render_error != .None {
		return false, render_error
	}
	checker := (^Retained_Checker_Data)(input.checker)
	actual_text, rendered := render_deref_type(checker.artifact, actual, input.description, scratch)
	if !rendered {return false, .None}
	message, message_error := make([dynamic]u8, 0, 64, scratch)
	if message_error != nil {return false, .Allocation_Failed}
	prefix := "Cannot determine polymorphic type from parameter: '"
	middle := "' to '"
	if constrained {
		prefix = "Argument's type '"
		middle = "' does not satisfy the polymorphic constraint '"
	}
	for part in ([?]string{prefix, actual_text, middle, string(pattern_text[:]), "'"}) {
		if error := retained_typeid_append(&message, part); error != .None {return false, error}
	}
	caret: [dynamic]u8
	if constrained {
		caret, allocation_error = make([dynamic]u8, 0, 64, scratch)
		if allocation_error != nil {return false, .Allocation_Failed}
		for part in ([?]string{"'", actual_text, "' is not a '", string(pattern_text[:]), "'"}) {
			if error := retained_typeid_append(&caret, part); error != .None {return false, error}
		}
	}
	argument_node, argument_error := syntax.node(input.tree, argument)
	if argument_error != .None {return false, .Invalid_Value}
	if recheck_error := retained_generic_group_recheck_arguments(input, first, report); recheck_error != .None {
		return false, recheck_error
	}
	if dependency_error := retained_reference_dependency(input, owner, callee_span); dependency_error != .None {
		return false, dependency_error
	}
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM_GENERIC_MISMATCH", severity = .Error, primary = argument_node.span,
		message = string(message[:]), help = string(caret[:]),
	})
	return error == .None, error
}
