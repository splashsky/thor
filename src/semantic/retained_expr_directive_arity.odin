package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_directive_arity :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, arguments: syntax.Node_ID, name: string, minimum, maximum: u64) -> (bool, Retained_Operand, Error) {
	first, first_error := syntax.first_child(input.tree, arguments)
	if first_error != .None {return false, {}, .Invalid_Value}
	count: u64
	for argument := first; argument != 0; {
		if count == max(u64) {return false, {}, .Too_Large}
		count += 1
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return false, {}, .Invalid_Value}
		argument = next
	}
	if count >= minimum && count <= maximum {return false, {}, .None}
	if input.diagnostics == nil {return true, {}, retained_uncovered_node(input, report)}
	if name == "assert" && first != 0 {
		first_input := input
		first_input.node, first_input.expected_type = first, 0
		operand, error := check_retained_expression(first_input, report)
		if error != .None {return true, {}, error}
		if (operand.mode != .Constant && operand.mode != .Variable && operand.mode != .Value) || operand.type == 0 {
			return true, {}, retained_uncovered_node(input, report)
		}
	}
	digits: [32]u8
	number := render_u64(count, digits[:])
	buffer: [128]u8
	at := copy(buffer[:], "'#")
	at += copy(buffer[at:], name)
	at += copy(buffer[at:], "' expects ")
	if minimum != maximum {
		at += copy(buffer[at:], "either 1 or 2 arguments, got ")
	} else {
		at += copy(buffer[at:], "1 argument, got " if minimum == 1 else "2 arguments, got ")
	}
	at += copy(buffer[at:], number)
	finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = node.span, message = string(buffer[:at])}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return true, {}, error}
	return true, {mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_defined_context :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, arguments: syntax.Node_ID) -> (Retained_Operand, Error) {
	argument, argument_error := syntax.first_child(input.tree, arguments)
	if argument_error != .None || argument == 0 {return {}, .Invalid_Value}
	current, node_error := syntax.node(input.tree, argument)
	if node_error != .None {return {}, .Invalid_Value}
	for current.kind == .Parenthesized_Expression {
		child, child_error := syntax.first_child(input.tree, argument)
		if child_error != .None || child == 0 {return {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, child)
		if next_error != .None || next != 0 {return {}, .Invalid_Value}
		argument = child
		current, node_error = syntax.node(input.tree, argument)
		if node_error != .None {return {}, .Invalid_Value}
	}
	if current.kind != .Identifier_Expression && current.kind != .Selector_Expression {
		return retained_expr_uncovered(input, report)
	}
	outside, outside_error := retained_proven_outside_procedure(input, node)
	if outside_error != .None {return {}, outside_error}
	if !outside || input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	finding := diagnostic.Message{
		code = "SEM010", severity = .Error, primary = node.span,
		message = "'#defined' is only allowed within a procedure, prefer the replacement '#config(NAME, default_value)'",
	}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
