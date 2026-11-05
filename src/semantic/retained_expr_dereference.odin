package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_dereference_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, outer, child: syntax.Node, child_id: syntax.Node_ID, type_name: string, is_type: bool) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	if child.span.end < child.span.start || child.span.end - child.span.start > u64(max(int) - 128) {
		return {}, .Invalid_Value
	}
	spelling_buffer := make([]u8, max(1, int(child.span.end - child.span.start)), input.scratch)
	if spelling_buffer == nil {return {}, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, child_id, spelling_buffer)
	if spelling_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if spelling_error != .None {return {}, spelling_error}
	message := make([]u8, len(spelling) + len(type_name) + 128, input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, "Cannot dereference '")
	at += copy(message[at:], spelling)
	if is_type {
		at += copy(message[at:], "' because it is a type")
	} else {
		at += copy(message[at:], "' of type '")
		at += copy(message[at:], type_name)
		at += copy(message[at:], "'")
	}
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = child.span, message = string(message[:at]),
	})
	if error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, outer.span}}, .None
}

@(private="package")
retained_expr_dereference :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	child_id, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None || child_id == 0 {return {}, .Invalid_Value}
	op_id, op_error := syntax.next_sibling(input.tree, child_id)
	if op_error != .None || op_id == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, op_id)
	child, child_node_error := syntax.node(input.tree, child_id)
	operator, operator_error := syntax.node(input.tree, op_id)
	if next_error != .None || next != 0 || child_node_error != .None || operator_error != .None ||
	   operator.kind != .Operator || u64(operator.tokens.end) != u64(operator.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator.tokens.start)
	if token_error != .None || token.span != operator.span {return {}, .Invalid_Value}
	if token.kind != .Pointer {return retained_expr_uncovered(input, report)}
	child_input := input
	child_input.node = child_id
	child_input.expected_type = 0
	operand, child_check_error := check_retained_expression(child_input, report)
	if child_check_error != .None {return {}, child_check_error}
	if operand.mode == .Invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if operand.mode == .Type {
		return retained_dereference_error(input, report, node, child, child_id, "", true)
	}
	if operand.type == 0 {return retained_expr_uncovered(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	base, base_error := retained_underlying_type(data.artifact, operand.type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	if info.kind == .Pointer {
		element, element_error := retained_underlying_type(data.artifact, info.elem_a)
		if element_error != .None {return {}, element_error}
		element_info, element_info_error := type_info(data.artifact, element)
		if element_info_error != .None {return {}, element_info_error}
		if element_info.kind == .Union {return retained_expr_uncovered(input, report)}
		return {mode = .Variable, type = info.elem_a, provenance = {input.node, node.span}, writable_indirect = true}, .None
	}
	basic, basic_error := retained_basic_info(data.artifact, operand.type)
	if basic_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if basic_error != .None {return {}, basic_error}
	name := retained_basic_spelling(basic)
	if name == "" {return retained_expr_uncovered(input, report)}
	return retained_dereference_error(input, report, node, child, child_id, name, false)
}
