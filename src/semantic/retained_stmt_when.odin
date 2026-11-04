package semantic

import "../syntax"

@(private="package", require_results)
retained_body_prepare_when :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, depth: int, prior_names: []string, prior_using: bool) -> Error {
	if depth >= 64 {return retained_uncovered_node(input, report)}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	if body == nil {return .Invalid_Value}
	selected, selection_error := retained_when_branch(input, report)
	if selection_error != .None {return selection_error}
	if body.whens == nil {
		whens, allocation_error := make([dynamic]Retained_Control_Flow_Selection, 0, 0, input.scratch)
		if allocation_error != nil {return .Allocation_Failed}
		body.whens = whens
	}
	if len(body.whens) == max(int) {return .Too_Large}
	if reserve(&body.whens, len(body.whens) + 1) != nil {return .Allocation_Failed}
	append(&body.whens, Retained_Control_Flow_Selection{input.node, selected})
	if selected == 0 {return .None}
	node, node_error := syntax.node(input.tree, selected)
	if node_error != .None {return .Invalid_Value}
	nested := input
	nested.node = selected
	if node.kind == .When_Statement {
		operator, operator_error := syntax.first_child(input.tree, selected)
		if operator_error != .None || operator == 0 {return .Invalid_Value}
		condition, condition_error := syntax.next_sibling(input.tree, operator)
		if condition_error != .None || condition == 0 {return .Invalid_Value}
		depends, depends_error := retained_body_when_depends_on_prior(nested, condition, prior_names, prior_using, 0)
		if depends_error != .None {return depends_error}
		if depends {return retained_uncovered_node(nested, report)}
		return retained_body_prepare_when(nested, report, depth + 1, prior_names, prior_using)
	}
	if node.kind != .Block_Statement {return retained_uncovered_node(nested, report)}
	return retained_body_collect_constants(nested, input.scope, selected, report, depth + 1, prior_names, prior_using)
}

@(private="package", require_results)
retained_body_when_selection :: proc(input: Retained_Check_Input, statement: syntax.Node_ID) -> (syntax.Node_ID, bool) {
	if input.lexical_body == nil {return 0, false}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	for selection in body.whens {
		if selection.node == statement {return selection.selected, true}
	}
	return 0, false
}

@(private="package")
retained_stmt_when :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	if input.lexical_body == nil || input.control_flow == nil {return retained_uncovered_node(input, report)}
	selected, found := retained_body_when_selection(input, input.node)
	if !found {return retained_uncovered_node(input, report)}
	flow := (^Retained_Control_Flow_Data)(input.control_flow)
	if flow.complete {return .Invalid_Value}
	if flow.selections == nil {
		selections, allocation_error := make([dynamic]Retained_Control_Flow_Selection, 0, 0, input.scratch)
		if allocation_error != nil {return .Allocation_Failed}
		flow.selections = selections
	}
	if len(flow.selections) == max(int) {return .Too_Large}
	if reserve(&flow.selections, len(flow.selections) + 1) != nil {return .Allocation_Failed}
	append(&flow.selections, Retained_Control_Flow_Selection{input.node, selected})
	if selected == 0 {return .None}
	nested := input
	nested.node = selected
	selected_node, selected_node_error := syntax.node(input.tree, selected)
	if selected_node_error != .None {return .Invalid_Value}
	if selected_node.kind == .When_Statement {return check_retained_statement(nested, report)}
	if selected_node.kind != .Block_Statement {return retained_uncovered_node(nested, report)}
	child, child_error := syntax.first_child(input.tree, selected)
	if child_error != .None {return .Invalid_Value}
	count := 0
	for current := child; current != 0; {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return .Invalid_Value}
		constant, constant_error := retained_body_constant_statement(nested, current)
		if constant_error != .None {return constant_error}
		if node.kind != .Empty_Statement && !constant {count += 1}
		current, child_error = syntax.next_sibling(input.tree, current)
		if child_error != .None {return .Invalid_Value}
	}
	return retained_check_statement_sequence(nested, report, child, count)
}
