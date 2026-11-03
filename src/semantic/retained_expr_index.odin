package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package", require_results)
retained_index_convert :: proc(input: Retained_Check_Input, operand: Retained_Operand) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	basic, basic_error := retained_basic_info(data.artifact, operand.type)
	if basic_error == .Invalid_Kind {return operand, .None}
	if basic_error != .None {return {}, basic_error}
	if basic.untyped == .Invalid {return operand, .None}
	int_type, int_type_error := retained_typed_basic(data.artifact, .Int)
	if int_type_error != .None {return {}, int_type_error}
	return retained_convert_to_typed(input, operand, int_type)
}

@(private="package")
retained_index_bounds_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, index_node: syntax.Node, index_id: syntax.Node_ID, value_text: string, length: u64, negative: bool) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	if index_node.span.end < index_node.span.start || index_node.span.end - index_node.span.start > u64(max(int) - 128) {
		return {}, .Invalid_Value
	}
	spelling_buffer := make([]u8, max(1, int(index_node.span.end - index_node.span.start)), input.scratch)
	if spelling_buffer == nil {return {}, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, index_id, spelling_buffer)
	if spelling_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if spelling_error != .None {return {}, spelling_error}
	length_buffer: [32]u8
	length_text := render_u64(length, length_buffer[:])
	message := make([]u8, len(spelling) + 128, input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, "Index '")
	at += copy(message[at:], spelling)
	if negative {
		at += copy(message[at:], "' cannot be a negative value")
	} else {
		at += copy(message[at:], "' is out of bounds range 0..<")
		at += copy(message[at:], length_text)
	}
	at += copy(message[at:], ", got ")
	at += copy(message[at:], value_text)
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM012", severity = .Error, primary = index_node.span, message = string(message[:at]),
	})
	if error != .None {return {}, error}
	return retained_expr_uncovered(input, report)
}

@(private="package")
retained_expr_index :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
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
	index_id, index_error := syntax.first_child(input.tree, subscript_id)
	if index_error != .None || index_id == 0 {return retained_expr_uncovered(input, report)}
	next, next_error = syntax.next_sibling(input.tree, index_id)
	if next_error != .None || next != 0 {return {}, .Invalid_Value}
	base_input := input
	base_input.node = base_id
	base_input.expected_type = 0
	base, base_check_error := check_retained_expression(base_input, report)
	if base_check_error != .None {return {}, base_check_error}
	if base.mode == .Invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if base.mode != .Constant {
		return retained_runtime_index(input, report, node, base, index_id)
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
	index_input := input
	index_input.node = index_id
	index_input.expected_type = 0
	index_operand, check_error := check_retained_expression(index_input, report)
	if check_error != .None {return {}, check_error}
	if index_operand.mode == .Invalid {return retained_expr_uncovered(input, report)}
	converted_index, convert_index_error := retained_index_convert(input, index_operand)
	if convert_index_error == .Invalid_Kind || convert_index_error == .Invalid_Value ||
	   convert_index_error == .Overflow || convert_index_error == .Truncates {
		return retained_expr_uncovered(input, report)
	}
	if convert_index_error != .None {return {}, convert_index_error}
	index_operand = converted_index
	index, known, count_error := retained_array_count(input, index_operand)
	if count_error != .None {return {}, count_error}
	if !known {
		if index_operand.mode != .Constant || index_operand.exact == 0 ||
		   u64(index_operand.exact) > u64(len(data.values)) {return retained_expr_uncovered(input, report)}
		class, class_error := retained_value_class(data.artifact, index_operand.type)
		if class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
		if class_error != .None {return {}, class_error}
		if class != .Integer {return retained_expr_uncovered(input, report)}
		int_type, int_type_error := retained_exact_destination(input.description, .Int)
		if int_type_error != .None {return {}, int_type_error}
		buffer: [64]u8
		converted, convert_error := exact_convert(data.values[int(index_operand.exact) - 1].value, int_type, buffer[:], input.scratch)
		if convert_error == .Invalid_Value || convert_error == .Overflow || convert_error == .Truncates {
			return retained_expr_uncovered(input, report)
		}
		if convert_error != .None {return {}, convert_error}
		value_text := converted.components[0].text
		if len(value_text) == 0 || value_text[0] != '-' {return retained_expr_uncovered(input, report)}
		index_node, node_error := syntax.node(input.tree, index_id)
		if node_error != .None {return {}, .Invalid_Value}
		return retained_index_bounds_error(input, report, index_node, index_id, value_text, u64(length), true)
	}
	if index >= u64(length) {
		index_node, node_error := syntax.node(input.tree, index_id)
		if node_error != .None {return {}, .Invalid_Value}
		buffer: [32]u8
		return retained_index_bounds_error(input, report, index_node, index_id, render_u64(index, buffer[:]), u64(length), false)
	}
	buffer: [32]u8
	result: Exact_Value
	result_error: Error
	if wide {
		result, result_error = exact_string16_index_value(value, int(index), buffer[:])
	} else {
		result, result_error = exact_rune(rune(value.string_value[int(index)]), buffer[:])
	}
	if result_error != .None {return {}, result_error}
	type_kind := target.Basic_Kind.U8
	if wide {type_kind = .U16}
	type, type_error := retained_typed_basic(data.artifact, type_kind)
	if type_error != .None {return {}, type_error}
	exact, store_error := retained_store_exact(data, 0, result)
	if store_error != .None {return {}, store_error}
	return {mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
}
