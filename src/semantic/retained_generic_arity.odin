package semantic

import "../diagnostic"
import "../syntax"

@(private="package", require_results)
retained_generic_record_arity :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, args: syntax.Node_ID, expected: int) -> (Retained_Operand, bool, Error) {
	first, error := syntax.first_child(input.tree, args)
	if error != .None {return {}, false, .Invalid_Value}
	count := 0
	for current := first; current != 0; {
		if count == max(int) {return {}, false, .Too_Large}
		count += 1
		current, error = syntax.next_sibling(input.tree, current)
		if error != .None {return {}, false, .Invalid_Value}
	}
	if count == expected {return {}, false, .None}
	if input.diagnostics == nil {return {}, true, retained_uncovered_node(input, report)}
	start := input.diagnostics.message_count
	if start < 0 || start > len(input.diagnostics.messages) {return {}, true, .Invalid_Value}
	for current := first; current != 0; {
		argument := input
		argument.node, argument.expected_type = current, 0
		operand, argument_error := check_retained_expression(argument, report)
		if argument_error != .None {return {}, true, argument_error}
		if input.diagnostics.message_count != start {
			return {}, true, retained_uncovered_node(argument, report)
		}
		#partial switch operand.mode {
		case .Value, .Variable, .Constant, .Type, .Builtin, .Generic_Record:
		case: return {}, true, retained_uncovered_node(argument, report)
		}
		current, error = syntax.next_sibling(input.tree, current)
		if error != .None {return {}, true, .Invalid_Value}
	}
	if error := retained_generic_record_arity_diagnostic(input, report, expected, count); error != .None {
		return {}, true, error
	}
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return {}, true, .Invalid_Value}
	return {mode = .Invalid, provenance = {input.node, node.span}}, true, .None
}

@(private="package", require_results)
retained_generic_record_arity_diagnostic :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, expected, count: int) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return .Invalid_Value}
	expected_buffer, count_buffer: [24]u8
	expected_text := render_u64(u64(expected), expected_buffer[:])
	count_text := render_u64(u64(count), count_buffer[:])
	prefix := "Too few polymorphic type arguments, expected "
	if count > expected {prefix = "Too many polymorphic type arguments, expected "}
	separator :: ", got "
	size := len(prefix) + len(expected_text) + len(separator) + len(count_text)
	text := make([]u8, size, input.scratch)
	if text == nil {return .Allocation_Failed}
	defer delete(text, input.scratch)
	at := copy(text, prefix)
	at += copy(text[at:], expected_text)
	at += copy(text[at:], separator)
	at += copy(text[at:], count_text)
	finding := diagnostic.Message{"SEM062", .Error, node.span, string(text[:at]), nil, nil, ""}
	return retained_record_diagnostic(input.diagnostics, finding)
}
