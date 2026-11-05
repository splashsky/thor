package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_stmt_if :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	op_node, op_node_error := syntax.node(input.tree, operator)
	if op_node_error != .None || op_node.kind != .Operator ||
	   u64(op_node.tokens.end) != u64(op_node.tokens.start) + 1 {return .Invalid_Value}
	op_token, op_token_error := syntax.token(input.tree, op_node.tokens.start)
	if op_token_error != .None || op_token.kind != .Kw_If {return .Invalid_Value}
	condition, condition_error := syntax.next_sibling(input.tree, operator)
	if condition_error != .None || condition == 0 {return .Invalid_Value}
	condition_node, condition_node_error := syntax.node(input.tree, condition)
	if condition_node_error != .None {return .Invalid_Value}
	initializer := syntax.Node_ID(0)
	if condition_node.kind != .Condition && condition_node.kind != .Operator {
		initializer = condition
		condition, condition_error = syntax.next_sibling(input.tree, condition)
		if condition_error != .None || condition == 0 {return .Invalid_Value}
		condition_node, condition_node_error = syntax.node(input.tree, condition)
		if condition_node_error != .None {return .Invalid_Value}
	}
	if condition_node.kind == .Operator {
		if u64(condition_node.tokens.end) != u64(condition_node.tokens.start) + 1 {return .Invalid_Value}
		separator, separator_error := syntax.token(input.tree, condition_node.tokens.start)
		if separator_error != .None || separator.kind != .Semicolon {return .Invalid_Value}
		condition, condition_error = syntax.next_sibling(input.tree, condition)
		if condition_error != .None || condition == 0 {return .Invalid_Value}
		condition_node, condition_node_error = syntax.node(input.tree, condition)
		if condition_node_error != .None {return .Invalid_Value}
	} else if initializer != 0 {
		return .Invalid_Value
	}
	if condition_node.kind != .Condition {return retained_uncovered_node(input, report)}
	expression, expression_error := syntax.first_child(input.tree, condition)
	if expression_error != .None || expression == 0 {return .Invalid_Value}
	extra, extra_error := syntax.next_sibling(input.tree, expression)
	if extra_error != .None || extra != 0 {return .Invalid_Value}
	body, body_error := syntax.next_sibling(input.tree, condition)
	if body_error != .None || body == 0 {return .Invalid_Value}
	body_node, body_node_error := syntax.node(input.tree, body)
	if body_node_error != .None {return .Invalid_Value}
	if body_node.kind != .Block_Statement && body_node.kind != .Do_Body {return retained_uncovered_node(input, report)}
	otherwise, otherwise_error := syntax.next_sibling(input.tree, body)
	if otherwise_error != .None {return .Invalid_Value}
	alternative := syntax.Node_ID(0)
	if otherwise != 0 {
		else_node, else_node_error := syntax.node(input.tree, otherwise)
		if else_node_error != .None || else_node.kind != .Operator ||
		   u64(else_node.tokens.end) != u64(else_node.tokens.start) + 1 {return .Invalid_Value}
		else_token, else_token_error := syntax.token(input.tree, else_node.tokens.start)
		if else_token_error != .None || else_token.kind != .Kw_Else {return .Invalid_Value}
		alternative, otherwise_error = syntax.next_sibling(input.tree, otherwise)
		if otherwise_error != .None || alternative == 0 {return .Invalid_Value}
		alternative_node, alternative_error := syntax.node(input.tree, alternative)
		if alternative_error != .None {return .Invalid_Value}
		if alternative_node.kind != .Block_Statement && alternative_node.kind != .If_Statement &&
		   alternative_node.kind != .Do_Body {
			return retained_uncovered_node(input, report)
		}
		extra, extra_error = syntax.next_sibling(input.tree, alternative)
		if extra_error != .None || extra != 0 {return .Invalid_Value}
	}

	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	if proof_error := retained_body_prepare_lexical_scope(input, scope, input.node, report); proof_error != .None {return proof_error}
	nested := input
	if initializer != 0 {
		nested.scope, nested.node, nested.expected_type = scope, initializer, 0
		if init_error := check_retained_statement(nested, report); init_error != .None {return init_error}
	}
	nested.scope, nested.node, nested.expected_type = scope, expression, 0
	operand, error := check_retained_expression(nested, report)
	if error != .None {return error}
	if operand.mode != .Invalid {
		if operand.mode == .Type || operand.mode == .No_Value || operand.mode == .Builtin ||
		   operand.mode == .Procedure_Group || operand.mode == .Generic_Record {return retained_uncovered_node(input, report)}
		class, class_error := retained_value_class(data.artifact, operand.type)
		if class_error == .Invalid_Kind {return retained_uncovered_node(input, report)}
		if class_error != .None {return class_error}
		if class != .Bool {
			if input.diagnostics == nil {return retained_uncovered_node(input, report)}
			node, node_error := syntax.node(input.tree, expression)
			if node_error != .None {return .Invalid_Value}
			if record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = node.span,
				message = "Non-boolean condition in 'if' statement",
			}); record_error != .None {return record_error}
		}
	}
	nested.node = body
	if body_check_error := retained_check_control_body(nested, report); body_check_error != .None {return body_check_error}
	if alternative != 0 {
		nested.node = alternative
		if alternative_check_error := retained_check_control_body(nested, report); alternative_check_error != .None {return alternative_check_error}
	}
	return .None
}
