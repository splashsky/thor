package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_expr_asm_argument :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	current := input.node
	parent := node.parent
	for parent != 0 {
		wrapper, wrapper_error := syntax.node(input.tree, parent)
		if wrapper_error != .None {return {}, .Invalid_Value}
		if wrapper.kind != .Parenthesized_Expression {break}
		child, child_error := syntax.first_child(input.tree, parent)
		next, next_error := syntax.next_sibling(input.tree, current)
		if child_error != .None || next_error != .None || child != current || next != 0 {
			return {}, .Invalid_Value
		}
		current, parent = parent, wrapper.parent
	}
	if parent == 0 {return retained_expr_uncovered(input, report)}
	arguments, arguments_error := syntax.node(input.tree, parent)
	if arguments_error != .None {return {}, .Invalid_Value}
	if arguments.kind == .Expression_Statement {
		child, child_error := syntax.first_child(input.tree, parent)
		next, next_error := syntax.next_sibling(input.tree, current)
		if child_error != .None || next_error != .None || child != current || next != 0 {
			return {}, .Invalid_Value
		}
	} else {
		if arguments.kind == .Named_Argument {
			_, value, named_error := retained_named_call_argument(input, parent)
			if named_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
			if named_error != .None {return {}, named_error}
			if value != current || arguments.parent == 0 {return retained_expr_uncovered(input, report)}
			parent = arguments.parent
			arguments, arguments_error = syntax.node(input.tree, parent)
			if arguments_error != .None {return {}, .Invalid_Value}
		}
		if arguments.kind != .Argument_List || arguments.parent == 0 {return retained_expr_uncovered(input, report)}
		call, call_error := syntax.node(input.tree, arguments.parent)
		if call_error != .None {return {}, .Invalid_Value}
		if call.kind != .Call_Expression {return retained_expr_uncovered(input, report)}
		callee, callee_error := syntax.first_child(input.tree, arguments.parent)
		if callee_error != .None || callee == 0 {return {}, .Invalid_Value}
		list, list_error := syntax.next_sibling(input.tree, callee)
		if list_error != .None {return {}, .Invalid_Value}
		if list != parent {return retained_expr_uncovered(input, report)}
	}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_Asm || token.span != operator_node.span {
		return {}, .Invalid_Value
	}
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	message := "Illegal use of a asm group"
	mode := Addressing_Mode.Invalid
	if node.kind == .Asm_Template {
		message = "'asm' templates must either be defined as a declaration or within a procedure call directly"
		mode = .No_Value
	}
	finding := diagnostic.Message{code = "SEM160", severity = .Error, primary = node.span, message = message}
	if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {
		return {}, diagnostic_error
	}
	return {mode = mode, provenance = {input.node, node.span}}, .None
}
