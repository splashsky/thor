package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_stmt_defer :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	operator_id, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator_id == 0 {return .Invalid_Value}
	operator_node, node_error := syntax.node(input.tree, operator_id)
	if node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return .Invalid_Value}
	operator, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || operator.kind != .Kw_Defer {return .Invalid_Value}
	child, child_error := syntax.next_sibling(input.tree, operator_id)
	if child_error != .None || child == 0 {return .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, child)
	if next_error != .None || next != 0 {return .Invalid_Value}
	node, statement_error := syntax.node(input.tree, child)
	if statement_error != .None {return .Invalid_Value}
	unwrapped := child
	for node.kind == .Checking_Statement {
		_, body, body_error := retained_checking_statement_parts(input.tree, input.snapshot, unwrapped)
		if body_error == .Uncovered_Construct {return retained_uncovered_node(input, report)}
		if body_error != .None {return body_error}
		unwrapped = body
		node, statement_error = syntax.node(input.tree, unwrapped)
		if statement_error != .None {return .Invalid_Value}
	}
	if node.kind == .Attributed_Declaration {
		declaration, declaration_error := retained_body_attributed_declaration(input.tree, unwrapped)
		if declaration_error != .None {return declaration_error}
		node, statement_error = syntax.node(input.tree, declaration)
		if statement_error != .None {return .Invalid_Value}
	}
	if node.kind == .Local_Declaration {
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error,
			primary = {operator.span.file, operator.span.start, operator.span.start},
			message = "You cannot defer a declaration",
		})
	}
	nested := input
	nested.node = child
	nested.expected_type = 0
	return check_retained_statement(nested, report)
}
