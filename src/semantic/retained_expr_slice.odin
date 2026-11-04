package semantic

import "../syntax"

@(private="package")
retained_expr_slice :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	base_id, base_error := syntax.first_child(input.tree, input.node)
	if base_error != .None || base_id == 0 {return {}, .Invalid_Value}
	subscript_id, subscript_error := syntax.next_sibling(input.tree, base_id)
	if subscript_error != .None || subscript_id == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, subscript_id)
	subscript, subscript_node_error := syntax.node(input.tree, subscript_id)
	if next_error != .None || next != 0 || subscript_node_error != .None || subscript.kind != .Subscript {
		return {}, .Invalid_Value
	}
	lower, upper: syntax.Node_ID
	separator := false
	child, child_error := syntax.first_child(input.tree, subscript_id)
	if child_error != .None {return {}, .Invalid_Value}
	for child != 0 {
		part, part_error := syntax.node(input.tree, child)
		if part_error != .None {return {}, .Invalid_Value}
		if part.kind == .Operator {
			if separator || u64(part.tokens.end) != u64(part.tokens.start) + 1 {return {}, .Invalid_Value}
			token, token_error := syntax.token(input.tree, part.tokens.start)
			if token_error != .None || token.span != part.span {return {}, .Invalid_Value}
			if token.kind != .Colon {return retained_expr_uncovered(input, report)}
			separator = true
		} else if !separator && lower == 0 {
			lower = child
		} else if separator && upper == 0 {
			upper = child
		} else {
			return {}, .Invalid_Value
		}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return {}, .Invalid_Value}
	}
	if !separator {return {}, .Invalid_Value}
	base_input := input
	base_input.node = base_id
	base_input.expected_type = 0
	base, base_check_error := check_retained_expression(base_input, report)
	if base_check_error != .None {return {}, base_check_error}
	if base.mode == .Invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if base.mode != .Constant {
		return retained_runtime_slice(input, report, node, base, lower, upper)
	}
	if base.exact == 0 {return retained_expr_uncovered(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	if u64(base.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
	basic, basic_error := retained_underlying_basic(data.artifact, base.type)
	if basic_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if basic_error != .None {return {}, basic_error}
	wide := basic.typed == .String16
	if basic.untyped != .String && basic.typed != .String && !wide {
		return retained_expr_uncovered(input, report)
	}
	value := data.values[int(base.exact) - 1].value
	length := len(value.string_value)
	if wide {
		length_error: Error
		length, length_error = exact_string16_len(value)
		if length_error != .None {return {}, length_error}
	} else if value.kind != .String {return {}, .Invalid_Value}
	bounds := [2]u64{0, u64(length)}
	for id, i in ([2]syntax.Node_ID{lower, upper}) {
		if id == 0 {continue}
		bound_input := input
		bound_input.node = id
		bound_input.expected_type = 0
		operand, bound_error := check_retained_expression(bound_input, report)
		if bound_error != .None {return {}, bound_error}
		if operand.mode == .Invalid {return retained_expr_uncovered(input, report)}
		converted, convert_error := retained_index_convert(input, operand)
		if convert_error == .Invalid_Kind || convert_error == .Invalid_Value ||
		   convert_error == .Overflow || convert_error == .Truncates {
			return retained_expr_uncovered(input, report)
		}
		if convert_error != .None {return {}, convert_error}
		bound, known, count_error := retained_array_count(input, converted)
		if count_error != .None {return {}, count_error}
		if !known {return retained_expr_uncovered(input, report)}
		bounds[i] = bound
	}
	if bounds[0] > u64(length) || bounds[1] > u64(length) || bounds[0] > bounds[1] {
		return retained_slice_bounds_errors(input, report, lower, upper, bounds, u64(length))
	}
	sliced: Exact_Value
	if wide {
		slice_error: Error
		sliced, slice_error = exact_string16_slice(value, int(bounds[0]), int(bounds[1]))
		if slice_error != .None {return {}, slice_error}
	} else {
		sliced = exact_string(value.string_value[int(bounds[0]):int(bounds[1])])
	}
	type, type_error := retained_underlying_type(data.artifact, base.type)
	if type_error != .None {return {}, type_error}
	exact, store_error := retained_store_exact(data, 0, sliced)
	if store_error != .None {return {}, store_error}
	return {mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
}
