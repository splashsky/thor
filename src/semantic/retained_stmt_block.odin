package semantic

import "../diagnostic"
import "../syntax"

@(private="package", require_results)
retained_block_local_options_known :: proc(input: Retained_Check_Input) -> (bool, Error) {
	if input.options.vet != {} || input.options.strict_style {return false, .None}
	child, child_error := syntax.first_child(input.tree, 1)
	if child_error != .None {return false, .Invalid_Value}
	for child != 0 {
		node, node_error := syntax.node(input.tree, child)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .File_Tag {return false, .None}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return false, .Invalid_Value}
	}
	return true, .None
}

@(private="package")
retained_stmt_block :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None {return .Invalid_Value}
	nonempty_count := 0
	for current := child; current != 0; {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return .Invalid_Value}
		if node.kind != .Empty_Statement {nonempty_count += 1}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return .Invalid_Value}
		current = next
	}
	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	nested := input
	nested.scope = scope
	nested.expected_type = 0
	return retained_check_statement_sequence(nested, report, child, nonempty_count)
}

@(private="package", require_results)
retained_check_statement_sequence :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, child: syntax.Node_ID, nonempty_count: int) -> Error {
	nested := input
	in_defer := false
	block, block_error := syntax.node(input.tree, input.node)
	if block_error != .None {return .Invalid_Value}
	for parent := block.parent; parent != 0; {
		ancestor, ancestor_error := syntax.node(input.tree, parent)
		if ancestor_error != .None {return .Invalid_Value}
		if ancestor.kind == .Procedure_Expression {break}
		if ancestor.kind == .Defer_Statement {in_defer = true}
		parent = ancestor.parent
	}
	remaining := nonempty_count
	for current := child; current != 0; {
		nested.node = current
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return .Invalid_Value}
		if node.kind != .Empty_Statement {remaining -= 1}
		if node.kind == .Return_Statement && remaining > 0 && !in_defer {
			if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
			if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = node.span,
				message = "Statements after this 'return' are never executed",
			}); error != .None {return error}
		}
		before := 0
		if input.diagnostics != nil {before = input.diagnostics.message_count}
		if error := check_retained_statement(nested, report); error != .None {return error}
		if node.kind == .Branch_Statement && remaining > 0 &&
		   (input.diagnostics == nil || input.diagnostics.message_count == before) {
			if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator ||
			   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return .Invalid_Value}
			token, token_error := syntax.token(input.tree, operator_node.tokens.start)
			if token_error != .None {return .Invalid_Value}
			message := "Statements after this 'break' are never executed"
			if token.kind == .Kw_Continue {message = "Statements after this 'continue' are never executed"}
			if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = node.span, message = message,
			}); error != .None {return error}
		}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return .Invalid_Value}
		current = next
	}
	return .None
}
