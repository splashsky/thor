package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_stmt_using :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	if input.lexical_body == nil || input.enclosing_procedure == 0 || input.diagnostics == nil {
		return retained_uncovered_node(input, report)
	}
	known, known_error := retained_block_local_options_known(input)
	if known_error != .None {return known_error}
	if !known {return retained_uncovered_node(input, report)}
	statement, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return .Invalid_Value}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	operator_node, op_node_error := syntax.node(input.tree, operator)
	if op_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return .Invalid_Value}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_Using || token.span != operator_node.span {return .Invalid_Value}
	list, list_error := syntax.next_sibling(input.tree, operator)
	if list_error != .None || list == 0 {return .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	next, next_error := syntax.next_sibling(input.tree, list)
	if list_node_error != .None || next_error != .None || next != 0 {return .Invalid_Value}
	if list_node.kind != .Expression_List {return retained_uncovered_node(input, report)}
	expression, expression_error := syntax.first_child(input.tree, list)
	if expression_error != .None || expression == 0 {return .Invalid_Value}
	for expression != 0 {
		literal, _, literal_error := retained_builtin_unparen(input.tree, expression)
		if literal_error != .None {return literal_error}
		literal_node, literal_node_error := syntax.node(input.tree, literal)
		if literal_node_error != .None {return .Invalid_Value}
		if literal_node.kind != .Literal_Expression {return retained_uncovered_node(input, report)}
		expression, expression_error = syntax.next_sibling(input.tree, expression)
		if expression_error != .None {return .Invalid_Value}
	}
	notes := [1]string{
		"\tIf you do require it for refactoring purposes or legacy code, it can be enabled on a per-file basis with '#+feature using-stmt'",
	}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = statement.span,
		message = "'using' has been disallowed as it is considered bad practice to use as a statement outside of immediate refactoring",
		notes = notes[:],
	})
}
