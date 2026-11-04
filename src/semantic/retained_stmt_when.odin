package semantic

import "../syntax"

@(private="package", require_results)
retained_body_when_bindings_sequential :: proc(tree: syntax.Tree, statement: syntax.Node_ID, depth: int) -> (bool, Error) {
	if depth >= 64 {return false, .None}
	node, node_error := syntax.node(tree, statement)
	if node_error != .None || node.kind != .When_Statement {return false, .Invalid_Value}
	operator, error := syntax.first_child(tree, statement)
	if error != .None || operator == 0 {return false, .Invalid_Value}
	condition, condition_error := syntax.next_sibling(tree, operator)
	if condition_error != .None || condition == 0 {return false, .Invalid_Value}
	body, body_error := syntax.next_sibling(tree, condition)
	if body_error != .None || body == 0 {return false, .Invalid_Value}
	alternative_operator, alternative_error := syntax.next_sibling(tree, body)
	if alternative_error != .None {return false, .Invalid_Value}
	alternative := syntax.Node_ID(0)
	if alternative_operator != 0 {
		alternative, alternative_error = syntax.next_sibling(tree, alternative_operator)
		if alternative_error != .None || alternative == 0 {return false, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, alternative)
		if next_error != .None || next != 0 {return false, .Invalid_Value}
	}
	for branch in ([?]syntax.Node_ID{body, alternative}) {
		if branch == 0 {continue}
		branch_node, branch_error := syntax.node(tree, branch)
		if branch_error != .None {return false, .Invalid_Value}
		if branch_node.kind == .When_Statement {
			sequential, nested_error := retained_body_when_bindings_sequential(tree, branch, depth + 1)
			if nested_error != .None || !sequential {return false, nested_error}
			continue
		}
		if branch_node.kind != .Block_Statement {return false, .None}
		child, child_error := syntax.first_child(tree, branch)
		if child_error != .None {return false, .Invalid_Value}
		for child != 0 {
			child_node, child_node_error := syntax.node(tree, child)
			if child_node_error != .None {return false, .Invalid_Value}
			#partial switch child_node.kind {
			case .Empty_Statement, .Block_Statement, .Expression_Statement, .Assignment_Statement,
			     .Return_Statement, .Branch_Statement, .Defer_Statement, .If_Statement,
			     .For_Statement, .Range_For_Statement, .Switch_Statement, .Type_Switch_Statement:
			case .When_Statement:
				sequential, nested_error := retained_body_when_bindings_sequential(tree, child, depth + 1)
				if nested_error != .None || !sequential {return false, nested_error}
			case .Local_Declaration:
				_, _, constant, known, local_error := retained_body_local_binding(tree, child)
				if local_error != .None {return false, local_error}
				if !known || constant {return false, .None}
			case:
				return false, .None
			}
			child, child_error = syntax.next_sibling(tree, child)
			if child_error != .None {return false, .Invalid_Value}
		}
	}
	return true, .None
}

@(private="package")
retained_stmt_when :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	if input.lexical_body == nil || input.control_flow == nil {return retained_uncovered_node(input, report)}
	sequential, sequential_error := retained_body_when_bindings_sequential(input.tree, input.node, 0)
	if sequential_error != .None {return sequential_error}
	if !sequential {return retained_uncovered_node(input, report)}
	selected, selection_error := retained_when_branch(input, report)
	if selection_error != .None {return selection_error}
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
		if node.kind != .Empty_Statement {count += 1}
		current, child_error = syntax.next_sibling(input.tree, current)
		if child_error != .None {return .Invalid_Value}
	}
	return retained_check_statement_sequence(nested, report, child, count)
}
