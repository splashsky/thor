package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_value_array_mismatch :: proc(input, definition: Retained_Check_Input, pattern: syntax.Node_ID, actual: Type_ID, argument, first: syntax.Node_ID, bindings: []Retained_Polymorphic_Syntax_Binding, owner: Symbol_ID, callee_span: source.Span, report: ^Uncovered_Report) -> (bool, Error) {
	if input.diagnostics == nil {return false, .None}
	inner, node, shape_error := retained_builtin_unparen(definition.tree, pattern)
	if shape_error != .None {return false, shape_error}
	if node.kind != .Array_Type {return false, .None}
	parameters, parameters_error := syntax.first_child(definition.tree, inner)
	if parameters_error != .None || parameters == 0 {return false, .Invalid_Value}
	element, element_error := syntax.next_sibling(definition.tree, parameters)
	dimension, dimension_error := syntax.first_child(definition.tree, parameters)
	if element_error != .None || element == 0 || dimension_error != .None || dimension == 0 {return false, .Invalid_Value}
	dimension_node: syntax.Node
	dimension, dimension_node, shape_error = retained_builtin_unparen(definition.tree, dimension)
	if shape_error != .None {return false, shape_error}
	if dimension_node.kind != .Identifier_Expression {return false, .None}
	name, name_error := retained_generic_syntax_identifier(definition, dimension)
	if name_error != .None {return false, name_error}
	element_node: syntax.Node
	element_shape_error: Error
	element, element_node, element_shape_error = retained_builtin_unparen(definition.tree, element)
	if element_shape_error != .None {return false, element_shape_error}
	if element_node.kind != .Polymorphic_Type {return false, .None}
	element_name, _, element_name_error := retained_generic_syntax_name(definition, element)
	if element_name_error == .Uncovered_Construct {return false, .None}
	if element_name_error != .None {return false, element_name_error}
	expected: u64
	found := false
	for binding in bindings {
		if binding.name == element_name {return false, .None}
		if binding.name != name || binding.kind != .Value {continue}
		value, known, count_error := retained_array_count(definition, binding.value)
		if count_error != .None {return false, count_error}
		if !known || !retained_array_count_proven(value) {return false, .None}
		expected, found = value, true
	}
	if !found {return false, .None}
	checker := (^Retained_Checker_Data)(input.checker)
	base, base_error := type_identity(checker.artifact, actual)
	if base_error != .None {return false, base_error}
	info, info_error := type_info(checker.artifact, base)
	if info_error != .None {return false, info_error}
	if info.kind != .Array || info.count == expected {return false, .None}
	argument_node, argument_error := syntax.node(input.tree, argument)
	if argument_error != .None {return false, .Invalid_Value}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	actual_text, rendered := render_deref_type(checker.artifact, actual, input.description, scratch)
	if !rendered {return false, .None}
	count_buffer: [32]u8
	count_text := render_u64(expected, count_buffer[:])
	prefix := "Cannot determine polymorphic type from parameter: '"
	middle := "' to '["
	suffix := "]$"
	if len(actual_text) > max(int) - len(prefix) - len(middle) - len(suffix) - len(count_text) - len(element_name) - 1 {
		return false, .Too_Large
	}
	message := make([]u8, len(prefix) + len(actual_text) + len(middle) + len(count_text) + len(suffix) + len(element_name) + 1, scratch)
	if message == nil {return false, .Allocation_Failed}
	at := copy(message, prefix)
	at += copy(message[at:], actual_text)
	at += copy(message[at:], middle)
	at += copy(message[at:], count_text)
	at += copy(message[at:], suffix)
	at += copy(message[at:], element_name)
	copy(message[at:], "'")
	if recheck_error := retained_generic_group_recheck_arguments(input, first, report); recheck_error != .None {
		return false, recheck_error
	}
	if dependency_error := retained_reference_dependency(input, owner, callee_span); dependency_error != .None {
		return false, dependency_error
	}
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM015", severity = .Error, primary = argument_node.span, message = string(message),
	})
	return error == .None, error
}
