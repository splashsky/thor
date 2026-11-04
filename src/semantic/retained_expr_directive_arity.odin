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
