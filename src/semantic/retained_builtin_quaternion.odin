package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_builtin_quaternion :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return {}, .Invalid_Value}
	operands: [4]Retained_Operand
	assigned: [4]bool
	style := 0
	arg := first
	for i in 0..<4 {
		arg_node, node_error := syntax.node(input.tree, arg)
		if node_error != .None {return {}, .Invalid_Value}
		if arg_node.kind != .Named_Argument {return {}, retained_uncovered_builtin(input, id, report)}
		name_id, name_error := syntax.first_child(input.tree, arg)
		if name_error != .None || name_id == 0 {return {}, .Invalid_Value}
		op_id, op_error := syntax.next_sibling(input.tree, name_id)
		if op_error != .None || op_id == 0 {return {}, .Invalid_Value}
		value_id, value_error := syntax.next_sibling(input.tree, op_id)
		if value_error != .None || value_id == 0 {return {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, value_id)
		if next_error != .None || next != 0 {return {}, .Invalid_Value}
		name_node, name_node_error := syntax.node(input.tree, name_id)
		operator, operator_error := syntax.node(input.tree, op_id)
		value_node, value_node_error := syntax.node(input.tree, value_id)
		if name_node_error != .None || operator_error != .None || value_node_error != .None ||
		   operator.kind != .Operator || u64(operator.tokens.end) != u64(operator.tokens.start) + 1 {
			return {}, .Invalid_Value
		}
		token, token_error := syntax.token(input.tree, operator.tokens.start)
		if token_error != .None || token.kind != .Assign {return {}, .Invalid_Value}
		if name_node.kind != .Identifier_Expression || !retained_is_expression(value_node.kind) {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
			return {}, .Invalid_Value
		}
		name := view.text[int(name_node.span.start):int(name_node.span.end)]
		index, field_style := -1, 0
		switch name {
		case "x": index, field_style = 0, 1
		case "y": index, field_style = 1, 1
		case "z": index, field_style = 2, 1
		case "w": index, field_style = 3, 1
		case "imag": index, field_style = 0, 2
		case "jmag": index, field_style = 1, 2
		case "kmag": index, field_style = 2, 2
		case "real": index, field_style = 3, 2
		}
		if index < 0 {return {}, retained_uncovered_builtin(input, id, report)}
		if assigned[index] {
			if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
			buffer: [128]u8
			at := copy(buffer[:], "Previously assigned field: '")
			at += copy(buffer[at:], name)
			at += copy(buffer[at:], "'")
			finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = name_node.span, message = string(buffer[:at])}
			error := retained_record_diagnostic(input.diagnostics, finding)
			if error != .None {return {}, error}
			return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
		}
		assigned[index] = true
		if style == 0 {style = field_style}
		if style != field_style {style = -1}
		nested := input
		nested.node, nested.expected_type = value_id, 0
		operand, error := check_retained_expression(nested, report)
		if error != .None {return {}, error}
		if operand.mode == .Invalid {
			if i == 0 {return {}, retained_uncovered_builtin(input, id, report)}
			operand.provenance = {input.node, node.span}
			return operand, .None
		}
		#partial switch operand.mode {
		case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
		     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		operands[index] = operand
		arg, next_error = syntax.next_sibling(input.tree, arg)
		if next_error != .None {return {}, .Invalid_Value}
	}
	if style < 0 {return {}, retained_uncovered_builtin(input, id, report)}
	return retained_builtin_numeric_components(input, id, report, node, operands, 4)
}
