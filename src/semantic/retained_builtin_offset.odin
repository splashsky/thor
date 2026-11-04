package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_unparen :: proc(tree: syntax.Tree, id: syntax.Node_ID) -> (syntax.Node_ID, syntax.Node, Error) {
	current := id
	for {
		node, error := syntax.node(tree, current)
		if error != .None {return 0, {}, .Invalid_Value}
		if node.kind != .Parenthesized_Expression {return current, node, .None}
		child, child_error := syntax.first_child(tree, current)
		if child_error != .None || child == 0 {return 0, {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, child)
		if next_error != .None || next != 0 {return 0, {}, .Invalid_Value}
		current = child
	}
}

@(private="package")
retained_builtin_offset_of :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID, count: int) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	type: Type_ID
	field: syntax.Node
	if count == 2 {
		nested := input
		nested.node, nested.expected_type = first, 0
		error: Error
		type, error = retained_resolve_type(nested, report)
		if error != .None {return {}, error}
		field_id, field_error := syntax.next_sibling(input.tree, first)
		if field_error != .None || field_id == 0 {return {}, .Invalid_Value}
		field_unparen_error: Error
		_, field, field_unparen_error = retained_builtin_unparen(input.tree, field_id)
		if field_unparen_error != .None {return {}, field_unparen_error}
		if field.kind != .Identifier_Expression {return {}, retained_uncovered_builtin(input, id, report)}
	} else {
		selector_id, selector, selector_error := retained_builtin_unparen(input.tree, first)
		if selector_error != .None {return {}, selector_error}
		if selector.kind != .Selector_Expression {return {}, retained_uncovered_builtin(input, id, report)}
		base_id, base_error := syntax.first_child(input.tree, selector_id)
		if base_error != .None || base_id == 0 {return {}, .Invalid_Value}
		op_id, op_error := syntax.next_sibling(input.tree, base_id)
		if op_error != .None || op_id == 0 {return {}, .Invalid_Value}
		field_id, field_error := syntax.next_sibling(input.tree, op_id)
		if field_error != .None || field_id == 0 {return {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, field_id)
		if next_error != .None || next != 0 {return {}, .Invalid_Value}
		operator, op_node_error := syntax.node(input.tree, op_id)
		if op_node_error != .None || operator.kind != .Operator || u64(operator.tokens.end) != u64(operator.tokens.start) + 1 {
			return {}, .Invalid_Value
		}
		token, token_error := syntax.token(input.tree, operator.tokens.start)
		if token_error != .None || token.kind != .Dot {return {}, .Invalid_Value}
		_, base, unparen_error := retained_builtin_unparen(input.tree, base_id)
		if unparen_error != .None {return {}, unparen_error}
		if base.kind == .Selector_Expression {return {}, retained_uncovered_builtin(input, id, report)}
		field_unparen_error: Error
		_, field, field_unparen_error = retained_builtin_unparen(input.tree, field_id)
		if field_unparen_error != .None {return {}, field_unparen_error}
		if field.kind != .Name {return {}, retained_uncovered_builtin(input, id, report)}
		nested := input
		nested.node, nested.expected_type = base_id, 0
		operand, error := check_retained_expression(nested, report)
		if error != .None {return {}, error}
		#partial switch operand.mode {
		case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
		     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		type = operand.type
		underlying, underlying_error := retained_underlying_type(data.artifact, type)
		if underlying_error != .None {return {}, underlying_error}
		info, info_error := type_info(data.artifact, underlying)
		if info_error != .None {return {}, info_error}
		if info.kind == .Pointer {type = info.elem_a}
	}
	underlying, underlying_error := retained_underlying_type(data.artifact, type)
	if underlying_error != .None {return {}, underlying_error}
	info, info_error := type_info(data.artifact, underlying)
	if info_error != .None {return {}, info_error}
	if info.kind != .Struct {return {}, retained_uncovered_builtin(input, id, report)}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || field.span.end < field.span.start || field.span.end > u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	name := view.text[int(field.span.start):int(field.span.end)]
	if !target.valid_description(input.description) {return {}, .Invalid_Value}
	selection, selection_error := retained_lookup_field(data.artifact, type, name, input.description, input.scratch)
	if selection_error == .Unresolved || selection_error == .Invalid_Kind {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if selection_error != .None {return {}, selection_error}
	defer delete(selection.path, input.scratch)
	if selection.indirect || selection.bit_offset != 0 || selection.offset > u64(max(i64)) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	result, result_error := retained_builtin_integer(input, node, selection.offset)
	if result_error != .None {return {}, result_error}
	result.type, result_error = retained_typed_basic(data.artifact, .Uintptr)
	if result_error != .None {return {}, result_error}
	return result, .None
}

@(private="package")
retained_builtin_offset_by_string :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	nested := input
	nested.node, nested.expected_type = first, 0
	type, error := retained_resolve_type(nested, report)
	if error != .None {return {}, error}
	underlying, underlying_error := retained_underlying_type(data.artifact, type)
	if underlying_error != .None {return {}, underlying_error}
	info, info_error := type_info(data.artifact, underlying)
	if info_error != .None {return {}, info_error}
	if info.kind != .Struct || !info.retained_struct || info.retained_soa {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	field_node_id, field_node, field_node_error := retained_builtin_unparen(input.tree, second)
	if field_node_error != .None {return {}, field_node_error}
	nested.node = field_node_id
	field, field_error := check_retained_expression(nested, report)
	if field_error != .None {return {}, field_error}
	if field.mode != .Constant {
		#partial switch field.mode {
		case .Value, .Variable, .Map_Index, .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
			return retained_builtin_offset_string_invalid(input, id, report, node, field_node)
		}
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if field.exact == 0 || u64(field.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
	value := data.values[int(field.exact) - 1].value
	if value.kind != .String || len(value.string_value) == 0 {
		return retained_builtin_offset_string_invalid(input, id, report, node, field_node)
	}
	if !target.valid_description(input.description) {return {}, .Invalid_Value}
	selection, selection_error := retained_lookup_field(data.artifact, type, value.string_value, input.description, input.scratch)
	if selection_error == .Unresolved || selection_error == .Invalid_Kind {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if selection_error != .None {return {}, selection_error}
	defer delete(selection.path, input.scratch)
	if selection.indirect || selection.bit_offset != 0 || selection.offset > u64(max(i64)) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	result, result_error := retained_builtin_integer(input, node, selection.offset)
	if result_error != .None {return {}, result_error}
	result.type, result_error = retained_typed_basic(data.artifact, .Uintptr)
	if result_error != .None {return {}, result_error}
	return result, .None
}

@(private="package")
retained_builtin_offset_string_invalid :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node, field: syntax.Node) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = field.span, message = "Expected a constant (non-empty) string for field argument"}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}
