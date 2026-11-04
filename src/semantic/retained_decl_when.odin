package semantic

import "../syntax"

@(private="package", require_results)
retained_when_scope_independent :: proc(input: Retained_Check_Input, expression: syntax.Node_ID) -> (bool, Error) {
	pending, allocation_error := make([dynamic]syntax.Node_ID, 0, 0, input.scratch)
	if allocation_error != nil {return false, .Allocation_Failed}
	defer delete(pending)
	if append(&pending, expression) != 1 {return false, .Allocation_Failed}
	for len(pending) > 0 {
		current := pop(&pending)
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return false, .Invalid_Value}
		#partial switch node.kind {
		case .Literal_Expression, .Operator, .Unary_Expression, .Binary_Expression, .Parenthesized_Expression:
		case:
			return false, .None
		}
		child, child_error := syntax.first_child(input.tree, current)
		if child_error != .None {return false, .Invalid_Value}
		for child != 0 {
			if append(&pending, child) != 1 {return false, .Allocation_Failed}
			child, child_error = syntax.next_sibling(input.tree, child)
			if child_error != .None {return false, .Invalid_Value}
		}
	}
	return true, .None
}

@(private="package", require_results)
retained_when_branch :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (syntax.Node_ID, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return 0, error}
	if node.kind != .When_Statement {return 0, .Invalid_Value}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
	condition, condition_error := syntax.next_sibling(input.tree, operator)
	if condition_error != .None || condition == 0 {return 0, .Invalid_Value}
	body, body_error := syntax.next_sibling(input.tree, condition)
	if body_error != .None || body == 0 {return 0, .Invalid_Value}
	alternative_operator, alternative_error := syntax.next_sibling(input.tree, body)
	if alternative_error != .None {return 0, .Invalid_Value}
	alternative := syntax.Node_ID(0)
	if alternative_operator != 0 {
		alternative, alternative_error = syntax.next_sibling(input.tree, alternative_operator)
		if alternative_error != .None || alternative == 0 {return 0, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, alternative)
		if next_error != .None || next != 0 {return 0, .Invalid_Value}
		alternative_node, alternative_node_error := syntax.node(input.tree, alternative_operator)
		if alternative_node_error != .None || alternative_node.kind != .Operator ||
		   u64(alternative_node.tokens.end) != u64(alternative_node.tokens.start) + 1 {
			return 0, .Invalid_Value
		}
		token, token_error := syntax.token(input.tree, alternative_node.tokens.start)
		if token_error != .None || token.kind != .Kw_Else {return 0, .Invalid_Value}
	}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	condition_node, condition_node_error := syntax.node(input.tree, condition)
	body_node, body_node_error := syntax.node(input.tree, body)
	if operator_node_error != .None || condition_node_error != .None || body_node_error != .None ||
	   operator_node.kind != .Operator || condition_node.kind != .Condition ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return 0, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_When {return 0, .Invalid_Value}
	if body_node.kind != .Block_Statement {return 0, retained_uncovered_node(input, report)}
	expression, expression_error := syntax.first_child(input.tree, condition)
	if expression_error != .None || expression == 0 {return 0, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, expression)
	if next_error != .None || next != 0 {return 0, .Invalid_Value}
	expression_node, expression_node_error := syntax.node(input.tree, expression)
	if expression_node_error != .None {return 0, .Invalid_Value}
	if expression_node.kind == .Value_Region {
		expression, expression_error = syntax.first_child(input.tree, expression)
		if expression_error != .None || expression == 0 {return 0, .Invalid_Value}
		next, next_error = syntax.next_sibling(input.tree, expression)
		if next_error != .None || next != 0 {return 0, .Invalid_Value}
	}
	independent, independent_error := retained_when_scope_independent(input, expression)
	if independent_error != .None {return 0, independent_error}
	if !independent {return 0, retained_uncovered_node(input, report)}
	condition_input := input
	condition_input.node, condition_input.expected_type = expression, 0
	operand, check_error := check_retained_expression(condition_input, report)
	if check_error != .None {return 0, check_error}
	if operand.mode != .Constant {return 0, retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error == .Invalid_Kind {return 0, retained_uncovered_node(input, report)}
	if class_error != .None {return 0, class_error}
	if class != .Bool {return 0, retained_uncovered_node(input, report)}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return 0, .Invalid_Value}
	value := data.values[int(operand.exact) - 1].value
	if value.kind != .Bool {return 0, .Invalid_Value}
	if value.boolean {return body, .None}
	return alternative, .None
}

@(require_results)
retained_collect_when :: proc(input: Retained_Check_Input, declarations: []Collected_Declaration, report: ^Uncovered_Report) -> (int, Error) {
	_, error := retained_check_node(input, report)
	if error != .None {return 0, error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	file := artifact.scopes[int(input.scope) - 1]
	if file.kind != .File || file.parent == 0 || u64(file.parent) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(file.parent) - 1].kind != .Package {return 0, .Invalid_Scope}
	pending, allocation_error := make([dynamic]syntax.Node_ID, 0, 0, input.scratch)
	if allocation_error != nil {return 0, .Allocation_Failed}
	defer delete(pending)
	if append(&pending, input.node) != 1 {return 0, .Allocation_Failed}
	count := 0
	for len(pending) > 0 {
		current := pop(&pending)
		when_input := input
		when_input.node = current
		selected, branch_error := retained_when_branch(when_input, report)
		if branch_error != .None {return count, branch_error}
		if selected == 0 {continue}
		selected_node, selected_error := syntax.node(input.tree, selected)
		if selected_error != .None {return count, .Invalid_Value}
		if selected_node.kind == .When_Statement {
			if append(&pending, selected) != 1 {return count, .Allocation_Failed}
			continue
		}
		if selected_node.kind != .Block_Statement {return count, retained_uncovered_node(when_input, report)}
		collected, collect_error := collect_declaration_items(data.artifact, file.parent, input.scope, input.snapshot, input.tree,
			declarations[count:], input.text_reader, input.foreign_import_paths, selected, true, true, false)
		start := count
		count += collected.count
		if collect_error != .None {return count, collect_error}
		for declaration in declarations[start:count] {
			kind, kind_error := symbol_kind(data.artifact, declaration.symbol)
			if kind_error != .None {return count, kind_error}
			if kind == .Constant || kind == .Procedure {
				if register_error := retained_register_declaration(input.checker, input.scope, declaration); register_error != .None {
					return count, register_error
				}
			}
		}
		if collected.uncovered != 0 {
			uncovered_input := input
			uncovered_input.node = collected.first.id
			return count, retained_uncovered_node(uncovered_input, report)
		}
		first := len(pending)
		child, child_error := syntax.first_child(input.tree, selected)
		if child_error != .None {return count, .Invalid_Value}
		for child != 0 {
			child_node, child_node_error := syntax.node(input.tree, child)
			if child_node_error != .None {return count, .Invalid_Value}
			if child_node.kind == .When_Statement {
				if append(&pending, child) != 1 {return count, .Allocation_Failed}
			}
			child, child_error = syntax.next_sibling(input.tree, child)
			if child_error != .None {return count, .Invalid_Value}
		}
		for left, right := first, len(pending) - 1; left < right; left, right = left + 1, right - 1 {
			pending[left], pending[right] = pending[right], pending[left]
		}
	}
	return count, .None
}
