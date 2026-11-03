package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_expr_type_assertion :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	operand_id, operand_error := syntax.first_child(input.tree, input.node)
	if operand_error != .None || operand_id == 0 {return {}, .Invalid_Value}
	dot_id, dot_error := syntax.next_sibling(input.tree, operand_id)
	if dot_error != .None || dot_id == 0 {return {}, .Invalid_Value}
	type_id, type_error := syntax.next_sibling(input.tree, dot_id)
	if type_error != .None || type_id == 0 {return {}, .Invalid_Value}
	after, after_error := syntax.next_sibling(input.tree, type_id)
	child, child_error := syntax.node(input.tree, operand_id)
	dot, dot_node_error := syntax.node(input.tree, dot_id)
	type_node, type_node_error := syntax.node(input.tree, type_id)
	if after_error != .None || after != 0 || child_error != .None || dot_node_error != .None ||
	   type_node_error != .None || dot.kind != .Operator ||
	   u64(dot.tokens.end) != u64(dot.tokens.start) + 1 ||
	   type_node.kind != .Operator && type_node.kind != .Type_Argument {
		return {}, .Invalid_Value
	}
	dot_token, dot_token_error := syntax.token(input.tree, dot.tokens.start)
	if dot_token_error != .None || dot_token.kind != .Dot || dot_token.span != dot.span {
		return {}, .Invalid_Value
	}
	if type_node.kind == .Operator {
		if u64(type_node.tokens.end) != u64(type_node.tokens.start) + 1 {return {}, .Invalid_Value}
		question, question_error := syntax.token(input.tree, type_node.tokens.start)
		if question_error != .None || question.kind != .Question || question.span != type_node.span {
			return {}, .Invalid_Value
		}
	} else {
		type_child, type_child_error := syntax.first_child(input.tree, type_id)
		if type_child_error != .None || type_child == 0 {return {}, .Invalid_Value}
		type_after, type_after_error := syntax.next_sibling(input.tree, type_child)
		if type_after_error != .None || type_after != 0 {return {}, .Invalid_Value}
	}
	child_input := input
	child_input.node, child_input.expected_type = operand_id, 0
	operand, check_error := check_retained_expression(child_input, report)
	if check_error != .None {return {}, check_error}
	if operand.mode == .Invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if operand.type == 0 {return retained_expr_uncovered(input, report)}
	prefix := ""
	if operand.mode == .Constant {
		prefix = "A type assertion cannot be applied to a constant expression: '"
	} else if operand.mode == .Value || operand.mode == .Variable {
		data := (^Retained_Checker_Data)(input.checker)
		basic, basic_error := retained_basic_info(data.artifact, operand.type)
		if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
		if basic_error == .None && basic.untyped != .Invalid {
			prefix = "A type assertion cannot be applied to an untyped expression: '"
		}
	}
	if prefix == "" || input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	if child.span.end < child.span.start || child.span.end - child.span.start > u64(max(int) - len(prefix) - 1) {
		return {}, .Invalid_Value
	}
	size := int(child.span.end - child.span.start)
	spelling_buffer := make([]u8, max(1, size), input.scratch)
	if spelling_buffer == nil {return {}, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, operand_id, spelling_buffer)
	if spelling_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if spelling_error != .None {return {}, spelling_error}
	message := make([]u8, len(prefix) + len(spelling) + 1, input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], spelling)
	at += copy(message[at:], "'")
	record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = child.span, message = string(message[:at]),
	})
	if record_error != .None {return {}, record_error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
