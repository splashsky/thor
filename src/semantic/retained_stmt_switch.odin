package semantic

import "../syntax"

@(private="package")
retained_stmt_switch :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return .Invalid_Value}
	parent, parent_error := syntax.node(input.tree, node.parent)
	if parent_error != .None {return .Invalid_Value}
	if parent.kind != .Block_Statement {return retained_uncovered_node(input, report)}
	known, known_error := retained_block_local_options_known(input)
	if known_error != .None {return known_error}
	if !known {return retained_uncovered_node(input, report)}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	op_node, op_node_error := syntax.node(input.tree, operator)
	if op_node_error != .None || op_node.kind != .Operator ||
	   u64(op_node.tokens.end) != u64(op_node.tokens.start) + 1 {return .Invalid_Value}
	op_token, token_error := syntax.token(input.tree, op_node.tokens.start)
	if token_error != .None || op_token.kind != .Kw_Switch {return .Invalid_Value}
	body, body_error := syntax.next_sibling(input.tree, operator)
	if body_error != .None || body == 0 {return .Invalid_Value}
	body_node, body_node_error := syntax.node(input.tree, body)
	if body_node_error != .None {return .Invalid_Value}
	if body_node.kind != .Switch_Body {return retained_uncovered_node(input, report)}
	extra, extra_error := syntax.next_sibling(input.tree, body)
	if extra_error != .None {return .Invalid_Value}
	if extra != 0 {return retained_uncovered_node(input, report)}
	clause, clause_error := syntax.first_child(input.tree, body)
	if clause_error != .None {return .Invalid_Value}
	if clause == 0 {return retained_uncovered_node(input, report)}
	clause_node, clause_node_error := syntax.node(input.tree, clause)
	if clause_node_error != .None || clause_node.kind != .Case_Clause {return .Invalid_Value}
	extra, extra_error = syntax.next_sibling(input.tree, clause)
	if extra_error != .None {return .Invalid_Value}
	if extra != 0 {return retained_uncovered_node(input, report)}
	case_op, case_error := syntax.first_child(input.tree, clause)
	if case_error != .None || case_op == 0 {return .Invalid_Value}
	case_node, case_node_error := syntax.node(input.tree, case_op)
	if case_node_error != .None || case_node.kind != .Operator ||
	   u64(case_node.tokens.end) != u64(case_node.tokens.start) + 1 {return .Invalid_Value}
	case_token, case_token_error := syntax.token(input.tree, case_node.tokens.start)
	if case_token_error != .None || case_token.kind != .Kw_Case {return .Invalid_Value}
	colon, colon_error := syntax.next_sibling(input.tree, case_op)
	if colon_error != .None || colon == 0 {return .Invalid_Value}
	colon_node, colon_node_error := syntax.node(input.tree, colon)
	if colon_node_error != .None {return .Invalid_Value}
	if colon_node.kind != .Operator {return retained_uncovered_node(input, report)}
	if u64(colon_node.tokens.end) != u64(colon_node.tokens.start) + 1 {return .Invalid_Value}
	colon_token, colon_token_error := syntax.token(input.tree, colon_node.tokens.start)
	if colon_token_error != .None || colon_token.kind != .Colon {return .Invalid_Value}
	statements, statements_error := syntax.next_sibling(input.tree, colon)
	if statements_error != .None {return .Invalid_Value}
	if statements == 0 {return .None}
	statements_node, statements_node_error := syntax.node(input.tree, statements)
	if statements_node_error != .None || statements_node.kind != .Case_Body {return .Invalid_Value}
	extra, extra_error = syntax.next_sibling(input.tree, statements)
	if extra_error != .None || extra != 0 {return .Invalid_Value}
	first, first_error := syntax.first_child(input.tree, statements)
	if first_error != .None {return .Invalid_Value}
	for current := first; current != 0; {
		statement, statement_error := syntax.node(input.tree, current)
		if statement_error != .None {return .Invalid_Value}
		if statement.kind != .Empty_Statement && statement.kind != .Expression_Statement {
			nested := input
			nested.node = current
			return retained_uncovered_node(nested, report)
		}
		current, statement_error = syntax.next_sibling(input.tree, current)
		if statement_error != .None {return .Invalid_Value}
	}
	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	nested := input
	nested.scope, nested.expected_type = scope, 0
	for current := first; current != 0; {
		nested.node = current
		statement, statement_error := syntax.node(input.tree, current)
		if statement_error != .None {return .Invalid_Value}
		before := 0
		if statement.kind == .Expression_Statement {
			if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
			before = input.diagnostics.message_count
		}
		if error := check_retained_statement(nested, report); error != .None {return error}
		if statement.kind == .Expression_Statement {
			after := input.diagnostics.message_count
			if before < 0 || after < before || after > len(input.diagnostics.messages) {return .Invalid_Value}
			has_error := false
			for message in input.diagnostics.messages[before:after] {
				if message.severity == .Error {has_error = true; break}
			}
			if !has_error {return retained_uncovered_node(nested, report)}
		}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return .Invalid_Value}
		current = next
	}
	return .None
}
