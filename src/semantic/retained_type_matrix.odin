package semantic

import "../target"
import "../syntax"

@(private="package", require_results)
retained_matrix_scalar :: proc "contextless" (kind: target.Basic_Kind) -> bool {
	return kind >= .I8 && kind <= .Uintptr ||
	       kind >= .F16 && kind <= .Complex128 ||
	       kind >= .I16le && kind <= .U128be ||
	       kind >= .F16le && kind <= .F64be
}

@(private="package", require_results)
retained_matrix_element_proven :: proc "contextless" (data: ^Artifact_Data, element: Type_ID) -> bool {
	current := element
	for _ in 0..=len(data.types) {
		canonical, valid := canonical_id(data, current)
		if !valid {return false}
		info := data.types[int(canonical) - 1]
		if info.kind != .Distinct {return retained_matrix_scalar(retained_legacy_basic(info))}
		current = info.elem_a
	}
	return false
}

@(private="package", require_results)
retained_matrix_type :: proc(artifact: Artifact, element: Type_ID, rows, columns: u64, row_major: bool) -> (Type_ID, Error) {
	if rows == 0 || columns == 0 || rows > 64 || columns > 64 || rows * columns > 64 {
		return 0, .Invalid_Value
	}

	underlying, error := retained_underlying_type(artifact, element)
	if error != .None {return 0, error}
	info, info_error := type_info(artifact, underlying)
	if info_error != .None {return 0, info_error}
	kind := retained_legacy_basic(info)
	if !retained_matrix_scalar(kind) {
		return 0, .Invalid_Kind
	}
	data, data_error := artifact_writable(artifact)
	if data_error != .None {return 0, data_error}
	return append_type(data, Type_Info{
		kind = .Matrix, elem_a = element, rows = rows, cols = columns,
		matrix_row_major = row_major, retained_matrix = true,
	})
}

@(private="package", require_results)
retained_matrix_dimensions :: proc(input: Retained_Check_Input, parameters: syntax.Node_ID, report: ^Uncovered_Report) -> (u64, u64, Error) {
	row, row_error := syntax.first_child(input.tree, parameters)
	if row_error != .None || row == 0 {return 0, 0, .Invalid_Value}
	separator, separator_error := syntax.next_sibling(input.tree, row)
	if separator_error != .None || separator == 0 {return 0, 0, .Invalid_Value}
	separator_node, separator_node_error := syntax.node(input.tree, separator)
	column, column_error := syntax.next_sibling(input.tree, separator)
	if separator_node_error != .None || separator_node.kind != .Operator || column_error != .None || column == 0 {
		return 0, 0, .Invalid_Value
	}
	after, after_error := syntax.next_sibling(input.tree, column)
	if after_error != .None || after != 0 {return 0, 0, .Invalid_Value}
	values: [2]u64
	for node, i in ([2]syntax.Node_ID{row, column}) {
		dimension_input := input
		dimension_input.node = node
		dimension_input.expected_type = 0
		operand, operand_error := check_retained_expression(dimension_input, report)
		if operand_error != .None {return 0, 0, operand_error}
		count, covered, count_error := retained_array_count(dimension_input, operand)
		if count_error != .None {return 0, 0, count_error}
		if !covered {return 0, 0, retained_uncovered_node(dimension_input, report)}
		values[i] = count
	}
	if values[0] == 0 || values[1] == 0 || values[0] > 64 || values[1] > 64 || values[0] * values[1] > 64 {
		return 0, 0, retained_uncovered_node(input, report)
	}
	return values[0], values[1], .None
}
