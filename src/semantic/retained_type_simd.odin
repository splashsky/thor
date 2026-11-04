package semantic

import "../diagnostic"
import "../syntax"
import "../target"
import "core:mem"

@(private="package", require_results)
retained_simd_element_valid :: proc(artifact: Artifact, element: Type_ID) -> (bool, Error) {
	underlying, error := retained_underlying_type(artifact, element)
	if error != .None {return false, error}
	info, info_error := type_info(artifact, underlying)
	if info_error != .None {return false, info_error}
	kind := retained_legacy_basic(info)
	return kind >= target.Basic_Kind.Bool && kind <= .B64 ||
	       kind >= .I8 && kind <= .U64 ||
	       kind >= .Rune && kind <= .F64 || kind == .Rawptr, .None
}

@(private="package", require_results)
retained_simd_type :: proc(artifact: Artifact, element: Type_ID, count: u64) -> (Type_ID, Error) {
	if count == 0 || count > 64 || count & (count - 1) != 0 {return 0, .Invalid_Value}
	valid, error := retained_simd_element_valid(artifact, element)
	if error != .None {return 0, error}
	if !valid {return 0, .Invalid_Kind}
	data, data_error := artifact_writable(artifact)
	if data_error != .None {return 0, data_error}
	return append_type(data, Type_Info{kind = .SIMD, elem_a = element, count = count})
}

@(private="package", require_results)
retained_simd_element_diagnostic :: proc(input: Retained_Check_Input, directive, array: syntax.Node_ID, element: Type_ID, report: ^Uncovered_Report) -> Error {
	uncovered := input
	uncovered.node = directive
	array_node, node, node_error := retained_builtin_unparen(input.tree, array)
	if node_error != .None {return .Invalid_Value}
	if node.kind != .Array_Type || input.diagnostics == nil {return retained_uncovered_node(uncovered, report)}
	parameters, parameters_error := syntax.first_child(input.tree, array_node)
	if parameters_error != .None || parameters == 0 {return .Invalid_Value}
	element_node, element_error := syntax.next_sibling(input.tree, parameters)
	if element_error != .None || element_node == 0 {return .Invalid_Value}
	part, part_error := syntax.node(input.tree, element_node)
	if part_error != .None {return .Invalid_Value}
	checker := (^Retained_Checker_Data)(input.checker)
	data := (^Artifact_Data)(checker.artifact)
	path: [65]Type_ID
	if !retained_type_proven(data, element, &path, 0) {return retained_uncovered_node(uncovered, report)}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	spelling, ok := render_deref_type(checker.artifact, element, input.description, mem.dynamic_arena_allocator(&arena))
	if !ok {return retained_uncovered_node(uncovered, report)}
	prefix := "Invalid element type for #simd, expected an integer, float, boolean, or 'rawptr' with no specific endianness, got '"
	if len(spelling) > max(int) - len(prefix) - 1 {return .Too_Large}
	text := make([]u8, len(prefix) + len(spelling) + 1, input.scratch)
	if text == nil {return .Allocation_Failed}
	defer delete(text, input.scratch)
	at := copy(text, prefix)
	at += copy(text[at:], spelling)
	at += copy(text[at:], "'")
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM064", severity = .Error, primary = part.span, message = string(text[:at]),
	})
}

@(private="package", require_results)
retained_simd_count_diagnostic :: proc(input: Retained_Check_Input, directive, array: syntax.Node_ID, count: u64, limit: bool, report: ^Uncovered_Report) -> Error {
	uncovered := input
	uncovered.node = directive
	array_node, node, node_error := retained_builtin_unparen(input.tree, array)
	if node_error != .None {return .Invalid_Value}
	if node.kind != .Array_Type || input.diagnostics == nil {return retained_uncovered_node(uncovered, report)}
	parameters, parameters_error := syntax.first_child(input.tree, array_node)
	if parameters_error != .None || parameters == 0 {return .Invalid_Value}
	count_node, count_error := syntax.first_child(input.tree, parameters)
	if count_error != .None || count_node == 0 {return .Invalid_Value}
	part, part_error := syntax.node(input.tree, count_node)
	if part_error != .None {return .Invalid_Value}
	digits: [32]u8
	number := render_u64(count, digits[:])
	prefix := "#simd support a maximum element count of 64, got " if limit else "Invalid length for #simd, expected a power of two length, got '"
	text: [96]u8
	at := copy(text[:], prefix)
	at += copy(text[at:], number)
	if !limit {at += copy(text[at:], "'")}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM064", severity = .Error, primary = part.span, message = string(text[:at]),
	})
}
