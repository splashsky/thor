package semantic

import "../source"
import "../diagnostic"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_soa_invalid_element :: proc(input: Retained_Check_Input, directive, array: syntax.Node_ID, element: Type_ID, report: ^Uncovered_Report) -> (bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data := (^Artifact_Data)(checker.artifact)
	base, base_error := retained_underlying_type(checker.artifact, element)
	if base_error != .None {return false, base_error}
	info := data.types[int(base) - 1]
	if info.kind == .Struct || info.kind == .Array && info.count <= 4 {return false, .None}
	uncovered := input
	uncovered.node = directive
	path: [65]Type_ID
	if input.diagnostics == nil || !retained_type_proven(data, element, &path, 0) {
		return false, retained_uncovered_node(uncovered, report)
	}
	current := array
	for {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind != .Parenthesized_Expression {break}
		child, child_error := syntax.first_child(input.tree, current)
		if child_error != .None || child == 0 {return false, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, child)
		if next_error != .None || next != 0 {return false, .Invalid_Value}
		current = child
	}
	node, node_error := syntax.node(input.tree, current)
	if node_error != .None {return false, .Invalid_Value}
	if node.kind != .Array_Type && node.kind != .Slice_Type && node.kind != .Dynamic_Array_Type {
		return false, retained_uncovered_node(uncovered, report)
	}
	parameters, parameters_error := syntax.first_child(input.tree, current)
	if parameters_error != .None || parameters == 0 {return false, .Invalid_Value}
	element_node, element_error := syntax.next_sibling(input.tree, parameters)
	if element_error != .None || element_node == 0 {return false, .Invalid_Value}
	part, part_error := syntax.node(input.tree, element_node)
	if part_error != .None {return false, .Invalid_Value}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	spelling, ok := render_deref_type(checker.artifact, element, input.description, mem.dynamic_arena_allocator(&arena))
	if !ok {return false, retained_uncovered_node(uncovered, report)}
	prefix := "Invalid type for an #soa array, expected a struct or array of length 4 or below, got '"
	if len(spelling) > max(int) - len(prefix) - 1 {return false, .Too_Large}
	message := make([]u8, len(prefix) + len(spelling) + 1, input.scratch)
	if message == nil {return false, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], spelling)
	at += copy(message[at:], "'")
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM066", severity = .Error, primary = part.span, message = string(message[:at]),
	})
	return true, error
}

@(private="package", require_results)
retained_soa_pointer :: proc(artifact: Artifact, element: Type_ID) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	base, base_error := retained_underlying_type(artifact, element)
	if base_error != .None {return 0, base_error}
	info := data.types[int(base) - 1]
	if info.kind != .Struct || !info.retained_soa {return 0, .Invalid_Kind}
	return append_type(data, Type_Info{kind = .SOA_Pointer, elem_a = element})
}

@(private="package", require_results)
retained_soa_type :: proc(artifact: Artifact, element: Type_ID, count: u64, slice: bool, scratch: mem.Allocator, dynamic_form := false, allocator_type := Type_ID(0)) -> (Type_ID, Error) {
	if scratch.procedure == nil {return 0, .Invalid_Allocator}
	if count > u64(max(i32)) || (slice || dynamic_form) && count != 0 || slice && dynamic_form ||
	   dynamic_form && allocator_type == 0 || !dynamic_form && allocator_type != 0 {return 0, .Invalid_Value}
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if dynamic_form {
		_, allocator_error := type_info(artifact, allocator_type)
		if allocator_error != .None {return 0, allocator_error}
	}
	base, base_error := retained_underlying_type(artifact, element)
	if base_error != .None {return 0, base_error}
	info := data.types[int(base) - 1]
	if info.kind == .Struct {
		if !info.retained_struct {return 0, .Invalid_Kind}
	} else if info.kind != .Array || info.count > 4 {
		return 0, .Invalid_Kind
	}
	initial_symbols := len(data.symbols)
	if info.kind == .Struct {
		for symbol in data.symbols[:initial_symbols] {
			if symbol.scope != info.members {continue}
			if symbol.kind != .Variable || symbol.type == 0 {return 0, .Invalid_Kind}
			name := member_name(data, symbol)
			if name == "Base_Type" || dynamic_form && name == "allocator" && !symbol.soa_metadata {return 0, .Invalid_Value}
		}
	}
	members, scope_error := artifact_scope(artifact, 0, .Block)
	if scope_error != .None {return 0, scope_error}
	if info.kind == .Array {
		coordinates := [?]string{"x", "y", "z", "w"}
		for i in 0..<int(info.count) {
			field_error := retained_soa_add_field(artifact, members, coordinates[i], "", info.elem_a, count, slice || dynamic_form, {}, scratch, false)
			if field_error != .None {return 0, field_error}
		}
	} else {
		for i in 0..<initial_symbols {
			symbol := data.symbols[i]
			if symbol.scope != info.members {continue}
			name := member_name(data, symbol)
			tag := retained_field_tag_text(data, Symbol_ID(i + 1))
			field_error := retained_soa_add_field(artifact, members, name, tag, symbol.type, count, slice || dynamic_form, symbol.span, scratch, symbol.soa_metadata)
			if field_error != .None {return 0, field_error}
		}
	}
	if slice || dynamic_form {
		integer, integer_error := retained_typed_basic(artifact, .Int)
		if integer_error != .None {return 0, integer_error}
		length, symbol_error := artifact_symbol(artifact, "__$len", members, .Variable, integer, false, {})
		if symbol_error != .None {return 0, symbol_error}
		data.symbols[int(length) - 1].soa_metadata = true
		if dynamic_form {
			capacity, capacity_error := artifact_symbol(artifact, "__$cap", members, .Variable, integer, false, {})
			if capacity_error != .None {return 0, capacity_error}
			data.symbols[int(capacity) - 1].soa_metadata = true
			allocator, allocator_error := artifact_symbol(artifact, "allocator", members, .Variable, allocator_type, false, {})
			if allocator_error != .None {return 0, allocator_error}
			data.symbols[int(allocator) - 1].soa_metadata = true
		}
	}
	id, type_error := retained_struct_type(artifact, members)
	if type_error != .None {return 0, type_error}
	data.types[int(id) - 1].retained_soa = true
	data.types[int(id) - 1].retained_soa_slice = slice
	data.types[int(id) - 1].retained_soa_dynamic = dynamic_form
	data.types[int(id) - 1].elem_a = element
	data.types[int(id) - 1].count = count
	return id, .None
}

@(private="package", require_results)
retained_soa_add_field :: proc(artifact: Artifact, members: Scope_ID, name, tag: string, element: Type_ID, count: u64, slice: bool, span: source.Span, scratch: mem.Allocator, metadata: bool) -> Error {
	name_copy, allocation_error := make([]u8, len(name), scratch)
	if allocation_error != nil {return .Allocation_Failed}
	defer delete(name_copy, scratch)
	copy(name_copy, name)
	tag_copy, tag_allocation_error := make([]u8, len(tag), scratch)
	if tag_allocation_error != nil {return .Allocation_Failed}
	defer delete(tag_copy, scratch)
	copy(tag_copy, tag)
	field_type: Type_ID
	type_error: Error
	if slice {
		field_type, type_error = artifact_multi_pointer(artifact, element)
	} else {
		field_type, type_error = artifact_array(artifact, element, count)
	}
	if type_error != .None {return type_error}
	symbol, symbol_error := artifact_symbol(artifact, string(name_copy), members, .Variable, field_type, false, span)
	if symbol_error != .None {return symbol_error}
	data := (^Artifact_Data)(artifact)
	data.symbols[int(symbol) - 1].soa_metadata = metadata
	return retained_field_tag_set(artifact, symbol, string(tag_copy))
}
