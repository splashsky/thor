package semantic

import "../diagnostic"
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
		if !covered || !retained_array_count_proven(count) {
			return 0, 0, retained_uncovered_node(dimension_input, report)
		}
		values[i] = count
	}
	for node, i in ([2]syntax.Node_ID{row, column}) {
		if values[i] != 0 {continue}
		dimension_input := input
		dimension_input.node = node
		if input.diagnostics == nil {return 0, 0, retained_uncovered_node(dimension_input, report)}
		part, part_error := syntax.node(input.tree, node)
		if part_error != .None || part.span.end < part.span.start ||
		   part.span.end - part.span.start > u64(max(int)) {return 0, 0, .Invalid_Value}
		buffer := make([]u8, int(part.span.end - part.span.start), input.scratch)
		if buffer == nil {return 0, 0, .Allocation_Failed}
		spelling, spelling_error := retained_simple_expression_text(input, node, buffer)
		if spelling_error != .None {
			delete(buffer, input.scratch)
			if spelling_error == .Invalid_Kind || spelling_error == .Too_Small {
				return 0, 0, retained_uncovered_node(dimension_input, report)
			}
			return 0, 0, spelling_error
		}
		prefix := "Invalid matrix row count, expected 1+ rows, got " if i == 0 else "Invalid matrix column count, expected 1+ columns, got "
		if len(spelling) > max(int) - len(prefix) {
			delete(buffer, input.scratch)
			return 0, 0, .Too_Large
		}
		message := make([]u8, len(prefix) + len(spelling), input.scratch)
		if message == nil {
			delete(buffer, input.scratch)
			return 0, 0, .Allocation_Failed
		}
		at := copy(message, prefix)
		at += copy(message[at:], spelling)
		record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM065", severity = .Error, primary = part.span, message = string(message[:at]),
		})
		delete(message, input.scratch)
		delete(buffer, input.scratch)
		if record_error != .None {return 0, 0, record_error}
	}
	if values[0] > 64 || values[1] > 64 || values[0] * values[1] > 64 {
		if input.diagnostics == nil {return 0, 0, retained_uncovered_node(input, report)}
		matrix_node, matrix_error := syntax.node(input.tree, input.node)
		if matrix_error != .None {return 0, 0, .Invalid_Value}
		buffer: [192]u8
		at := copy(buffer[:], "Matrix types are limited to a maximum of 64 elements, got ")
		at += write_digits(buffer[at:], values[0], decimal_digits(values[0]))
		at += copy(buffer[at:], " by ")
		at += write_digits(buffer[at:], values[1], decimal_digits(values[1]))
		product := values[0] * values[1]
		at += copy(buffer[at:], " (")
		at += write_digits(buffer[at:], product, decimal_digits(product))
		at += copy(buffer[at:], " elements)")
		record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM065", severity = .Error, primary = matrix_node.span, message = string(buffer[:at]),
		})
		if record_error != .None {return 0, 0, record_error}
	}
	return values[0], values[1], .None
}
