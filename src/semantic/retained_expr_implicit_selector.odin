package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package")
retained_is_implicit_selector :: proc(tree: syntax.Tree, id: syntax.Node_ID) -> (bool, Error) {
	current := id
	for {
		node, error := syntax.node(tree, current)
		if error != .None {return false, .Invalid_Value}
		if node.kind != .Parenthesized_Expression {return node.kind == .Implicit_Selector_Expression, .None}
		child, child_error := syntax.first_child(tree, current)
		if child_error != .None || child == 0 {return false, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, child)
		if next_error != .None || next != 0 {return false, .Invalid_Value}
		current = child
	}
}

@(private="package")
retained_complete_enum_operand :: proc(artifact: Artifact, operand: Retained_Operand) -> (bool, Error) {
	if operand.mode != .Constant && operand.mode != .Value &&
	   operand.mode != .Variable && operand.mode != .Context {return false, .None}
	if operand.type == 0 {return false, .None}
	type, error := retained_underlying_type(artifact, operand.type)
	if error != .None {return false, error}
	info, info_error := type_info(artifact, type)
	if info_error != .None {return false, info_error}
	return info.kind == .Enum && info.retained_enum && info.enum_complete, .None
}

@(private="package")
retained_selector_underlying :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, type: Type_ID) -> (Type_ID, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data, error := artifact_data(checker.artifact)
	if error != .None {return 0, error}
	current := type
	for _ in 0..=len(data.types) {
		base, base_error := type_identity(checker.artifact, current)
		if base_error != .None {return 0, base_error}
		info, info_error := type_info(checker.artifact, base)
		if info_error != .None {return 0, info_error}
		if info.kind != .Distinct {return base, .None}
		if info.elem_a == 0 {return 0, retained_uncovered_node(input, report)}
		current = info.elem_a
	}
	return 0, .Dangling_Reference
}

@(private="package")
retained_enum_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, enum_type: Type_ID, spelling: string) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	type, type_error := retained_selector_underlying(input, report, enum_type)
	if type_error != .None {return {}, type_error}
	info, info_error := type_info(data.artifact, type)
	if info_error != .None {return {}, info_error}
	if info.kind != .Enum || !info.retained_enum || !info.enum_complete {
		return retained_expr_uncovered(input, report)
	}
	symbol, member_error := retained_enum_member(data.artifact, enum_type, spelling)
	if member_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if member_error != .None {return {}, member_error}
	value_type, value_type_error := symbol_type(data.artifact, symbol)
	if value_type_error != .None {return {}, value_type_error}
	same_type, same_type_error := types_equal(data.artifact, value_type, enum_type)
	if same_type_error != .None {return {}, same_type_error}
	if !same_type && enum_type == type {
		value_base, base_error := retained_selector_underlying(input, report, value_type)
		if base_error != .None {return {}, base_error}
		same_type, same_type_error = types_equal(data.artifact, value_base, type)
		if same_type_error != .None {return {}, same_type_error}
	}
	if !same_type {return retained_expr_uncovered(input, report)}
	exact, exact_error := retained_enum_member_exact(input.checker, enum_type, symbol)
	if exact_error != .None {return {}, exact_error}
	if dependency_error := retained_reference_dependency(input, symbol, node.span); dependency_error != .None {
		return {}, dependency_error
	}
	return {mode = .Constant, type = value_type, symbol = symbol, exact = exact, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_missing_implicit_enum :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node, name: syntax.Node, info: Type_Info, spelling: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return {}, artifact_error}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	type_name, named := render_member_nominal(checker.artifact, input.expected_type, scratch)
	if !named {
		type_name, named = render_member_type(checker.artifact, input.expected_type, input.description, scratch)
	}
	if !named {return retained_expr_uncovered(input, report)}
	for byte in spelling {if byte >= 128 {return retained_expr_uncovered(input, report)}}
	close := 0
	size := 256
	if len(spelling) > max(int) - size || len(type_name) > max(int) - size - len(spelling) {return {}, .Too_Large}
	size += len(spelling) + len(type_name)
	for member in artifact.symbols {
		if member.scope != info.members || member.kind == .Import_Name {continue}
		member_name := member_name(artifact, member)
		if len(member_name) == 0 || member_name == "_" {continue}
		for byte in member_name {if byte >= 128 {return retained_expr_uncovered(input, report)}}
		distance, ok := offset_field_distance(spelling, member_name, scratch)
		if !ok {return {}, .Allocation_Failed}
		if distance <= 2 {close += 1}
		if close > 1 {return retained_expr_uncovered(input, report)}
		if len(member_name) > max(int) - size - 2 {return {}, .Too_Large}
		size += len(member_name) + 2
	}
	text := make([]u8, size, scratch)
	if text == nil {return {}, .Allocation_Failed}
	messages: [1]diagnostic.Message
	_, count, error := check_implicit_enum_selector(
		checker.artifact, input.expected_type, type_name, spelling, name.span, scratch, messages[:], nil, text,
	)
	if error != .None {return {}, error}
	if count != 1 {return retained_expr_uncovered(input, report)}
	if error = retained_record_diagnostic(input.diagnostics, messages[0]); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_implicit_bit_set_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node, name: syntax.Node, spelling: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	type_name, rendered := render_member_type(checker.artifact, input.expected_type, input.description, scratch)
	if !rendered {return retained_expr_uncovered(input, report)}
	if len(spelling) > max(int) - len(type_name) - 128 {return {}, .Too_Large}
	message := make([]u8, len(type_name) + 32, scratch)
	note := make([]u8, len(spelling) + 48, scratch)
	if message == nil || note == nil {return {}, .Allocation_Failed}
	at := copy(message, "Cannot convert enum value to '")
	at += copy(message[at:], type_name)
	at += copy(message[at:], "'")
	next := copy(note, "\tSuggestion: Did you mean '{ .")
	next += copy(note[next:], spelling)
	next += copy(note[next:], " }'?")
	notes := [1]string{string(note[:next])}
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = name.span, message = string(message[:at]), notes = notes[:],
	})
	if error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_invalid_implicit_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node, name: syntax.Node, spelling, type_name: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	if len(spelling) > max(int) - len(type_name) - 64 {return {}, .Too_Large}
	message := make([]u8, len(spelling) + len(type_name) + 64, input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, "Invalid type '")
	at += copy(message[at:], type_name)
	at += copy(message[at:], "' for implicit selector expression '.")
	at += copy(message[at:], spelling)
	at += copy(message[at:], "'")
	record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = name.span, message = string(message[:at]),
	})
	if record_error != .None {return {}, record_error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_expr_implicit_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	operator_id, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator_id == 0 {return {}, .Invalid_Value}
	name_id, name_error := syntax.next_sibling(input.tree, operator_id)
	if name_error != .None || name_id == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, name_id)
	operator, operator_node_error := syntax.node(input.tree, operator_id)
	name, name_node_error := syntax.node(input.tree, name_id)
	if next_error != .None || next != 0 || operator_node_error != .None || name_node_error != .None ||
	   operator.kind != .Operator || name.kind != .Name ||
	   u64(operator.tokens.end) != u64(operator.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator.tokens.start)
	if token_error != .None || token.span != operator.span || token.kind != .Dot {return {}, .Invalid_Value}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || name.span.end < name.span.start || name.span.end > u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	spelling := view.text[int(name.span.start):int(name.span.end)]
	if input.expected_type == 0 {
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		if len(spelling) > max(int) - 80 {return {}, .Too_Large}
		message := make([]u8, len(spelling) + 80, input.scratch)
		if message == nil {return {}, .Allocation_Failed}
		defer delete(message, input.scratch)
		at := copy(message, "Cannot determine type for implicit selector expression '.")
		at += copy(message[at:], spelling)
		at += copy(message[at:], "'")
		record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = name.span, message = string(message[:at]),
		})
		if record_error != .None {return {}, record_error}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	data := (^Retained_Checker_Data)(input.checker)
	basic, basic_error := retained_basic_info(data.artifact, input.expected_type)
	if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
	if basic_error == .None && basic.untyped == .Invalid && basic.typed != .Invalid {
		type_name := retained_basic_spelling(basic)
		if len(type_name) == 0 {return retained_expr_uncovered(input, report)}
		return retained_invalid_implicit_selector(input, report, node, name, spelling, type_name)
	}
	base, base_error := retained_selector_underlying(input, report, input.expected_type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	if info.kind == .Bit_Set && info.retained_bit_set && !info.retained_bit_set_range {
		identity, identity_error := type_identity(data.artifact, input.expected_type)
		if identity_error != .None {return {}, identity_error}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if identity == base {
			if retained_type_proven(artifact, input.expected_type, &path, 0) {
				return retained_implicit_bit_set_error(input, report, node, name, spelling)
			}
			return retained_expr_uncovered(input, report)
		}
	}
	if info.kind == .Union {
		return retained_implicit_union_selector(input, report, node, name, base, info, spelling)
	}
	if info.kind == .Enum && info.retained_enum && info.enum_complete {
		_, member_error := retained_enum_member(data.artifact, input.expected_type, spelling)
		if member_error == .Unresolved {return retained_missing_implicit_enum(input, report, node, name, info, spelling)}
		if member_error != .None {return {}, member_error}
	}
	if info.kind == .Enum {return retained_enum_selector(input, report, node, input.expected_type, spelling)}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, input.expected_type, &path, 0) {return retained_expr_uncovered(input, report)}
	identity, identity_error := type_identity(data.artifact, input.expected_type)
	if identity_error != .None {return {}, identity_error}
	identity_info, identity_info_error := type_info(data.artifact, identity)
	if identity_info_error != .None {return {}, identity_info_error}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	type_name: string
	rendered := false
	#partial switch identity_info.kind {
	case .Distinct, .Struct:
		type_name, rendered = render_member_nominal(data.artifact, identity, scratch)
	case .Pointer, .Multi_Pointer, .Array, .Slice, .Dynamic_Array, .Fixed_Dynamic_Array, .Map:
		if retained_collection_spelling_proven(data.artifact, identity, scratch, 0) {
			type_name, rendered = render_member_type(data.artifact, identity, input.description, scratch)
		}
	}
	if !rendered {return retained_expr_uncovered(input, report)}
	return retained_invalid_implicit_selector(input, report, node, name, spelling, type_name)
}
