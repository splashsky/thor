package semantic

import "../source"
import "../syntax"

@(private="package")
retained_arrow_call_callee :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, callee_id: syntax.Node_ID) -> (bool, Retained_Operand, Retained_Operand, Error) {
	selector_id, selector, unparen_error := retained_builtin_unparen(input.tree, callee_id)
	if unparen_error != .None {return false, {}, {}, unparen_error}
	if selector.kind != .Selector_Expression {return false, {}, {}, .None}
	base_id, base_error := syntax.first_child(input.tree, selector_id)
	if base_error != .None || base_id == 0 {return false, {}, {}, .Invalid_Value}
	op_id, op_error := syntax.next_sibling(input.tree, base_id)
	if op_error != .None || op_id == 0 {return false, {}, {}, .Invalid_Value}
	operator, operator_error := syntax.node(input.tree, op_id)
	if operator_error != .None || operator.kind != .Operator || u64(operator.tokens.end) != u64(operator.tokens.start) + 1 {
		return false, {}, {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator.tokens.start)
	if token_error != .None || token.span != operator.span {return false, {}, {}, .Invalid_Value}
	if token.kind != .Arrow {return false, {}, {}, .None}
	member_id, member_error := syntax.next_sibling(input.tree, op_id)
	if member_error != .None || member_id == 0 {return true, {}, {}, .Invalid_Value}
	member, member_node_error := syntax.node(input.tree, member_id)
	next, next_error := syntax.next_sibling(input.tree, member_id)
	view, view_error := source.view(input.snapshot)
	if member_node_error != .None || member.kind != .Name || next_error != .None || next != 0 ||
	   view_error != .None || member.span.file != view.file || member.span.end < member.span.start ||
	   member.span.end > u64(len(view.text)) {
		return true, {}, {}, .Invalid_Value
	}
	base_input := input
	base_input.node = base_id
	base_input.expected_type = 0
	base, check_error := check_retained_expression(base_input, report)
	if check_error != .None {return true, {}, {}, check_error}
	if base.mode != .Value && base.mode != .Variable {return true, {}, {}, .Uncovered_Construct}
	selector_input := input
	selector_input.node = selector_id
	selector_input.expected_type = 0
	callee, select_error := retained_struct_selector_value(selector_input, report, selector, base_id, view.text[int(member.span.start):int(member.span.end)], base)
	return true, callee, base, select_error
}
