package semantic

import "../syntax"

@(private="package", require_results)
retained_body_when_preparation_safe :: proc(input: Retained_Check_Input, block: syntax.Node_ID, depth: int) -> (bool, Error) {
	if depth >= 64 {return false, .None}
	tree := input.tree
	child, child_error := syntax.first_child(tree, block)
	if child_error != .None {return false, .Invalid_Value}
	for child != 0 {
		node, node_error := syntax.node(tree, child)
		if node_error != .None {return false, .Invalid_Value}
		statement := child
		for node.kind == .Checking_Statement || node.kind == .Control_Directive_Statement {
			inner := syntax.Node_ID(0)
			inner_error := Error.None
			if node.kind == .Checking_Statement {
				_, inner, inner_error = retained_checking_statement_parts(tree, input.snapshot, statement)
			} else {
				scoped := false
				inner, scoped, inner_error = retained_control_directive_scoped(input, statement)
				if inner_error == .None && !scoped {return false, .None}
			}
			if inner_error == .Uncovered_Construct {return false, .None}
			if inner_error != .None {return false, inner_error}
			statement = inner
			node, node_error = syntax.node(tree, statement)
			if node_error != .None {return false, .Invalid_Value}
		}
		#partial switch node.kind {
		case .Empty_Statement, .Block_Statement, .Expression_Statement, .Assignment_Statement,
		     .Return_Statement, .Branch_Statement, .If_Statement,
		     .For_Statement, .Range_For_Statement, .Unroll_For_Statement, .Switch_Statement, .Type_Switch_Statement:
		case .Defer_Statement:
			operator, operator_error := syntax.first_child(tree, statement)
			if operator_error != .None || operator == 0 {return false, .Invalid_Value}
			deferred, deferred_error := syntax.next_sibling(tree, operator)
			if deferred_error != .None || deferred == 0 {return false, .Invalid_Value}
			deferred_node, deferred_node_error := syntax.node(tree, deferred)
			if deferred_node_error != .None {return false, .Invalid_Value}
			#partial switch deferred_node.kind {
			case .Block_Statement, .Expression_Statement, .Assignment_Statement,
			     .Return_Statement, .Branch_Statement, .Empty_Statement:
			case: return false, .None
			}
		case .Local_Declaration:
			_, _, _, known, error := retained_body_local_binding(tree, statement)
			if error != .None || !known {return false, error}
		case .When_Statement:
			safe, nested_error := retained_body_when_alternative_safe(input, statement, depth + 1)
			if nested_error != .None || !safe {return false, nested_error}
		case:
			return false, .None
		}
		child, child_error = syntax.next_sibling(tree, child)
		if child_error != .None {return false, .Invalid_Value}
	}
	return true, .None
}

@(private="package", require_results)
retained_body_when_alternative_safe :: proc(input: Retained_Check_Input, statement: syntax.Node_ID, depth: int) -> (bool, Error) {
	if depth >= 64 {return false, .None}
	tree := input.tree
	operator, error := syntax.first_child(tree, statement)
	if error != .None || operator == 0 {return false, .Invalid_Value}
	condition, condition_error := syntax.next_sibling(tree, operator)
	if condition_error != .None || condition == 0 {return false, .Invalid_Value}
	branch, branch_error := syntax.next_sibling(tree, condition)
	if branch_error != .None || branch == 0 {return false, .Invalid_Value}
	branch_node, node_error := syntax.node(tree, branch)
	if node_error != .None || branch_node.kind != .Block_Statement {return false, .Invalid_Value}
	safe, safe_error := retained_body_when_preparation_safe(input, branch, depth + 1)
	if safe_error != .None || !safe {return false, safe_error}
	alternative, alternative_error := syntax.next_sibling(tree, branch)
	if alternative_error != .None {return false, .Invalid_Value}
	if alternative == 0 {return true, .None}
	next, next_error := syntax.next_sibling(tree, alternative)
	if next_error != .None || next == 0 {return false, .Invalid_Value}
	next_node, next_node_error := syntax.node(tree, next)
	if next_node_error != .None {return false, .Invalid_Value}
	if next_node.kind == .When_Statement {return retained_body_when_alternative_safe(input, next, depth + 1)}
	if next_node.kind != .Block_Statement {return false, .None}
	return retained_body_when_preparation_safe(input, next, depth + 1)
}

@(private="package", require_results)
retained_body_prepare_when :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, depth: int) -> Error {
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
	if node.kind == .When_Statement {return retained_body_prepare_when(nested, report, depth + 1)}
	if node.kind != .Block_Statement {return retained_uncovered_node(nested, report)}
	return retained_body_collect_constants(nested, input.scope, selected, report, depth + 1)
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

@(private="package", require_results)
retained_body_when_bindings_proven :: proc(input: Retained_Check_Input, scope: Scope_ID, statement: syntax.Node_ID) -> (bool, Error) {
	selected, found := retained_body_when_selection(input, statement)
	if !found {return false, .None}
	if selected == 0 {return true, .None}
	node, error := syntax.node(input.tree, selected)
	if error != .None {return false, .Invalid_Value}
	if node.kind == .When_Statement {return retained_body_when_bindings_proven(input, scope, selected)}
	if node.kind != .Block_Statement {return false, .None}
	return retained_body_lexical_items_proven(input, scope, selected)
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
