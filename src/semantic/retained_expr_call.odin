package semantic

import "../syntax"

@(private="package")
retained_expr_call :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	callee_id, callee_error := syntax.first_child(input.tree, input.node)
	if callee_error != .None || callee_id == 0 {return {}, .Invalid_Value}
	args_id, args_error := syntax.next_sibling(input.tree, callee_id)
	if args_error != .None || args_id == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, args_id)
	args, args_node_error := syntax.node(input.tree, args_id)
	if next_error != .None || next != 0 || args_node_error != .None || args.kind != .Argument_List {
		return {}, .Invalid_Value
	}
	callee_input := input
	callee_input.node = callee_id
	callee_input.expected_type = 0
	callee, check_error := check_retained_expression(callee_input, report)
	if check_error != .None {return {}, check_error}
	if callee.mode == .Invalid {
		callee.provenance = {input.node, node.span}
		return callee, .None
	}
	if callee.mode == .Builtin {
		if callee.builtin == 0 {return {}, .Invalid_Value}
		return check_retained_builtin(input, callee.builtin, report)
	}
	return retained_expr_uncovered(input, report)
}
