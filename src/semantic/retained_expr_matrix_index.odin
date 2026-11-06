package semantic

import "../syntax"

@(private="package")
retained_expr_matrix_index :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	base_id, base_error := syntax.first_child(input.tree, input.node)
	if base_error != .None || base_id == 0 {return {}, .Invalid_Value}
	subscript, subscript_error := syntax.next_sibling(input.tree, base_id)
	if subscript_error != .None || subscript == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, subscript)
	subscript_node, node_error := syntax.node(input.tree, subscript)
	if next_error != .None || next != 0 || node_error != .None || subscript_node.kind != .Subscript {
		return {}, .Invalid_Value
	}
	row, row_error := syntax.first_child(input.tree, subscript)
	if row_error != .None {return {}, .Invalid_Value}
	if row == 0 {return retained_expr_uncovered(input, report)}
	separator, separator_error := syntax.next_sibling(input.tree, row)
	if separator_error != .None || separator == 0 {return {}, .Invalid_Value}
	column, column_error := syntax.next_sibling(input.tree, separator)
	if column_error != .None {return {}, .Invalid_Value}
	if column == 0 {return retained_expr_uncovered(input, report)}
	next, next_error = syntax.next_sibling(input.tree, column)
	separator_node, separator_node_error := syntax.node(input.tree, separator)
	if next_error != .None || next != 0 || separator_node_error != .None ||
	   separator_node.kind != .Operator || u64(separator_node.tokens.end) != u64(separator_node.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	comma, comma_error := syntax.token(input.tree, separator_node.tokens.start)
	if comma_error != .None || comma.kind != .Comma || comma.span != separator_node.span {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = base_id, 0
	base, check_error := check_retained_expression(nested, report)
	if check_error != .None {return {}, check_error}
	if base.mode == .Invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if base.mode != .Value && base.mode != .Variable || base.type == 0 {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, base.type, &path, 0) {return retained_expr_uncovered(input, report)}
	type, type_error := retained_underlying_type(data.artifact, base.type)
	if type_error != .None {return {}, type_error}
	info, info_error := type_info(data.artifact, type)
	if info_error != .None {return {}, info_error}
	indirect := info.kind == .Pointer
	if indirect {
		type, type_error = retained_underlying_type(data.artifact, info.elem_a)
		if type_error != .None {return {}, type_error}
		info, info_error = type_info(data.artifact, type)
		if info_error != .None {return {}, info_error}
	}
	if info.kind != .Matrix || !info.retained_matrix {return retained_expr_uncovered(input, report)}
	row_value, row_known, row_check_error := retained_runtime_bound(input, report, row)
	if row_check_error != .None {return {}, row_check_error}
	column_value, column_known, column_check_error := retained_runtime_bound(input, report, column)
	if column_check_error != .None {return {}, column_check_error}
	if row_known && row_value >= info.rows || column_known && column_value >= info.cols {
		return retained_expr_uncovered(input, report)
	}
	mode := Addressing_Mode.Variable if indirect || base.mode == .Variable else Addressing_Mode.Value
	return {mode = mode, type = info.elem_a, provenance = {input.node, node.span}}, .None
}
