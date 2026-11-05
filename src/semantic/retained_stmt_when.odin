package semantic

import "../diagnostic"
import "../syntax"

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
	if node.kind == .When_Statement {
		return retained_body_prepare_when(nested, report, depth + 1)
	}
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

@(private="package")
retained_stmt_when :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	if input.lexical_body == nil || input.control_flow == nil {return retained_uncovered_node(input, report)}
	selected, found := retained_body_when_selection(input, input.node)
	if !found {return retained_uncovered_node(input, report)}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	condition, condition_error := syntax.next_sibling(input.tree, operator)
	if condition_error != .None || condition == 0 {return .Invalid_Value}
	expression, expression_error := syntax.first_child(input.tree, condition)
	if expression_error != .None || expression == 0 {return .Invalid_Value}
	expression_node, expression_node_error := syntax.node(input.tree, expression)
	if expression_node_error != .None {return .Invalid_Value}
	if expression_node.kind == .Value_Region {
		expression, expression_error = syntax.first_child(input.tree, expression)
		if expression_error != .None || expression == 0 {return .Invalid_Value}
		expression_node, expression_node_error = syntax.node(input.tree, expression)
		if expression_node_error != .None {return .Invalid_Value}
	}
	nested := input
	nested.node, nested.expected_type = expression, 0
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return check_error}
	if operand.mode == .Invalid {return retained_uncovered_node(nested, report)}
	if operand.mode != .Constant {
		if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
		if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = expression_node.span,
			message = "Non-constant boolean 'when' condition",
		}); error != .None {return error}
		selected = 0
	} else {
		data := (^Retained_Checker_Data)(input.checker)
		class, class_error := retained_value_class(data.artifact, operand.type)
		if class_error == .Invalid_Kind {return retained_uncovered_node(nested, report)}
		if class_error != .None {return class_error}
		if class != .Bool {return retained_uncovered_node(nested, report)}
		if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return .Invalid_Value}
		value := data.values[int(operand.exact) - 1].value
		if value.kind != .Bool {return .Invalid_Value}
		body, body_error := syntax.next_sibling(input.tree, condition)
		if body_error != .None || body == 0 {return .Invalid_Value}
		actual := body
		if !value.boolean {
			alternative, alternative_error := syntax.next_sibling(input.tree, body)
			if alternative_error != .None {return .Invalid_Value}
			actual = 0
			if alternative != 0 {
				actual, alternative_error = syntax.next_sibling(input.tree, alternative)
				if alternative_error != .None || actual == 0 {return .Invalid_Value}
			}
		}
		if actual != selected {return retained_uncovered_node(nested, report)}
	}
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
	nested = input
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
