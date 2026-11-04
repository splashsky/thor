package semantic

import "../diagnostic"
import "../syntax"
import "core:mem"

@(private="package")
retained_assert_invalid_argument :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, argument: syntax.Node_ID, expected: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	spelling_buffer: [4096]u8
	spelling, spelling_error := retained_simple_expression_text(input, argument, spelling_buffer[:])
	if spelling_error == .Invalid_Kind || spelling_error == .Too_Small {return retained_expr_uncovered(input, report)}
	if spelling_error != .None {return {}, spelling_error}
	buffer: [4160]u8
	at := copy(buffer[:], "'")
	at += copy(buffer[at:], spelling)
	at += copy(buffer[at:], "' is not a constant ")
	at += copy(buffer[at:], expected)
	finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = node.span, message = string(buffer[:at])}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_expr_assert :: proc(input: Retained_Check_Input, arguments: syntax.Node_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	condition, condition_error := syntax.first_child(input.tree, arguments)
	if condition_error != .None {return {}, .Invalid_Value}
	if condition == 0 {return retained_expr_uncovered(input, report)}
	message, message_error := syntax.next_sibling(input.tree, condition)
	if message_error != .None {return {}, .Invalid_Value}
	original_message := message
	condition_input := input
	condition_input.node, condition_input.expected_type = condition, 0
	operand, expression_error := check_retained_expression(condition_input, report)
	if expression_error != .None {return {}, expression_error}
	if (operand.mode != .Constant && operand.mode != .Variable && operand.mode != .Value) || operand.type == 0 {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if class_error != .None {return {}, class_error}
	if operand.mode != .Constant || class != .Bool {
		return retained_assert_invalid_argument(input, report, node, condition, "boolean")
	}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
	value := data.values[int(operand.exact) - 1].value
	if value.kind != .Bool {return {}, .Invalid_Value}
	if message != 0 {
		next, next_error := syntax.next_sibling(input.tree, message)
		if next_error != .None {return {}, .Invalid_Value}
		if next != 0 {return retained_expr_uncovered(input, report)}
		message_node, node_error := syntax.node(input.tree, message)
		if node_error != .None {return {}, .Invalid_Value}
		for message_node.kind == .Parenthesized_Expression {
			child, child_error := syntax.first_child(input.tree, message)
			if child_error != .None || child == 0 {return {}, .Invalid_Value}
			after, after_error := syntax.next_sibling(input.tree, child)
			if after_error != .None || after != 0 {return {}, .Invalid_Value}
			message = child
			message_node, node_error = syntax.node(input.tree, message)
			if node_error != .None {return {}, .Invalid_Value}
		}
		if message_node.kind != .Literal_Expression {
			return retained_assert_invalid_argument(input, report, node, message, "string")
		}
		if u64(message_node.tokens.end) != u64(message_node.tokens.start) + 1 {return {}, .Invalid_Value}
		token, token_error := syntax.token(input.tree, message_node.tokens.start)
		if token_error != .None || token.span != message_node.span {return {}, .Invalid_Value}
		if token.kind != .String && token.kind != .Raw_String &&
		   token.kind != .Multiline_String && token.kind != .Multiline_Raw_String {
			return retained_assert_invalid_argument(input, report, node, message, "string")
		}
	}
	if !value.boolean {
		outside, outside_error := retained_proven_outside_procedure(input, node)
		if outside_error != .None {return {}, outside_error}
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		arena: mem.Dynamic_Arena
		mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
		defer mem.dynamic_arena_destroy(&arena)
		notes: [1]string
		note_count := 0
		if !outside {
			note, known, note_error := retained_compile_time_procedure_note(input, node, mem.dynamic_arena_allocator(&arena))
			if note_error != .None {return {}, note_error}
			if !known {return retained_expr_uncovered(input, report)}
			notes[0], note_count = note, 1
		}
		condition_buffer, message_buffer: [4096]u8
		condition_text, condition_text_error := retained_simple_expression_text(input, condition, condition_buffer[:])
		if condition_text_error == .Invalid_Kind || condition_text_error == .Too_Small {
			return retained_expr_uncovered(input, report)
		}
		if condition_text_error != .None {return {}, condition_text_error}
		message_text := ""
		if original_message != 0 {
			message_text_error: Error
			message_text, message_text_error = retained_simple_expression_text(input, original_message, message_buffer[:])
			if message_text_error == .Invalid_Kind || message_text_error == .Too_Small {
				return retained_expr_uncovered(input, report)
			}
			if message_text_error != .None {return {}, message_text_error}
		}
		for byte in condition_text {
			if byte == '\r' || byte == '\n' || byte == 0 {return retained_expr_uncovered(input, report)}
		}
		for byte in message_text {
			if byte == '\r' || byte == '\n' || byte == 0 {return retained_expr_uncovered(input, report)}
		}
		buffer: [8240]u8
		at := copy(buffer[:], "Compile time assertion: ")
		at += copy(buffer[at:], condition_text)
		if original_message != 0 {
			at += copy(buffer[at:], " (")
			at += copy(buffer[at:], message_text)
			at += copy(buffer[at:], ")")
		}
		finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = node.span,
		                              message = string(buffer[:at]), notes = notes[:note_count]}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {
			return {}, record_error
		}
	}
	result_type, type_error := retained_untyped_basic(data.artifact, .Bool)
	if type_error != .None {return {}, type_error}
	return {
		mode = .Constant, type = result_type, exact = operand.exact, provenance = {input.node, node.span},
	}, .None
}
