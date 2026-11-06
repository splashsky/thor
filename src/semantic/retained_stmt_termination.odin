package semantic

import "../syntax"

@(private="package", require_results)
retained_statement_terminates :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (bool, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return false, error}
	scoped := input
	if input.lexical_body != nil {
		body := (^Retained_Lexical_Body_Data)(input.lexical_body)
		artifact, artifact_error := artifact_data((^Retained_Checker_Data)(input.checker).artifact)
		if artifact_error != .None {return false, artifact_error}
		for entry in body.scopes {
			if entry.node != input.node || entry.scope == body.procedure_scope {continue}
			if entry.scope == 0 || u64(entry.scope) > u64(len(artifact.scopes)) {return false, .Invalid_Scope}
			if artifact.scopes[int(entry.scope) - 1].parent == input.scope {
				scoped.scope = entry.scope
				break
			}
		}
	}
	#partial switch node.kind {
	case .Return_Statement:
		return true, .None
	case .Do_Body:
		statement, statement_error := retained_do_body_statement(input.tree, input.node)
		if statement_error != .None {return false, statement_error}
		nested := scoped
		nested.node = statement
		return retained_statement_terminates(nested, report)
	case .Checking_Statement:
		_, statement, statement_error := retained_checking_statement_parts(input.tree, input.snapshot, input.node)
		if statement_error == .Uncovered_Construct {return false, retained_uncovered_node(input, report)}
		if statement_error != .None {return false, statement_error}
		nested := scoped
		nested.node = statement
		return retained_statement_terminates(nested, report)
	case .Control_Directive_Statement:
		statement, supported, statement_error := retained_control_directive_scoped(input, input.node)
		if statement_error != .None {return false, statement_error}
		if !supported {return false, retained_uncovered_node(input, report)}
		nested := scoped
		nested.node = statement
		return retained_statement_terminates(nested, report)
	case .Block_Statement, .Case_Body:
		nested := scoped
		current, child_error := syntax.first_child(input.tree, input.node)
		if child_error != .None {return false, .Invalid_Value}
		last := syntax.Node_ID(0)
		for current != 0 {
			child, node_error := syntax.node(input.tree, current)
			if node_error != .None {return false, .Invalid_Value}
			constant, constant_error := retained_body_constant_statement(nested, current)
			if constant_error != .None {return false, constant_error}
			if child.kind != .Empty_Statement && !constant {last = current}
			current, child_error = syntax.next_sibling(input.tree, current)
			if child_error != .None {return false, .Invalid_Value}
		}
		if last == 0 {return false, .None}
		nested.node = last
		return retained_statement_terminates(nested, report)
	case .If_Statement:
		operator, operator_error := syntax.first_child(input.tree, input.node)
		if operator_error != .None || operator == 0 {return false, .Invalid_Value}
		condition, condition_error := syntax.next_sibling(input.tree, operator)
		if condition_error != .None || condition == 0 {return false, .Invalid_Value}
		for condition != 0 {
			condition_node, node_error := syntax.node(input.tree, condition)
			if node_error != .None {return false, .Invalid_Value}
			if condition_node.kind == .Condition {break}
			condition, condition_error = syntax.next_sibling(input.tree, condition)
			if condition_error != .None {return false, .Invalid_Value}
		}
		if condition == 0 {return false, .Invalid_Value}
		body, body_error := syntax.next_sibling(input.tree, condition)
		if body_error != .None || body == 0 {return false, .Invalid_Value}
		otherwise, otherwise_error := syntax.next_sibling(input.tree, body)
		if otherwise_error != .None {return false, .Invalid_Value}
		if otherwise == 0 {return false, .None}
		alternative, alternative_error := syntax.next_sibling(input.tree, otherwise)
		if alternative_error != .None || alternative == 0 {return false, .Invalid_Value}
		nested := scoped
		nested.node = body
		then_terminates, then_error := retained_statement_terminates(nested, report)
		if then_error != .None {return false, then_error}
		if !then_terminates {return false, .None}
		nested.node = alternative
		return retained_statement_terminates(nested, report)
	case .When_Statement:
		if input.control_flow == nil {return false, retained_uncovered_node(input, report)}
		flow := (^Retained_Control_Flow_Data)(input.control_flow)
		if !flow.complete {return false, .Invalid_Value}
		for selection in flow.selections {
			if selection.node != input.node {continue}
			if selection.selected == 0 {return false, .None}
			nested := scoped
			nested.node = selection.selected
			return retained_statement_terminates(nested, report)
		}
		return false, retained_uncovered_node(input, report)
	case .Labeled_Statement:
		declaration, declaration_error := syntax.first_child(input.tree, input.node)
		if declaration_error != .None || declaration == 0 {return false, .Invalid_Value}
		target, target_error := syntax.next_sibling(input.tree, declaration)
		if target_error != .None || target == 0 {return false, .Invalid_Value}
		if input.control_flow == nil {return false, retained_uncovered_node(input, report)}
		flow := (^Retained_Control_Flow_Data)(input.control_flow)
		if !flow.complete {return false, .Invalid_Value}
		for broken in flow.break_targets {
			if broken == target {return false, .None}
		}
		nested := scoped
		nested.node = target
		return retained_statement_terminates(nested, report)
	case .For_Statement:
		operator, operator_error := syntax.first_child(input.tree, input.node)
		if operator_error != .None || operator == 0 {return false, .Invalid_Value}
		part, part_error := syntax.next_sibling(input.tree, operator)
		if part_error != .None || part == 0 {return false, .Invalid_Value}
		body_found := false
		for part != 0 {
			part_node, node_error := syntax.node(input.tree, part)
			if node_error != .None {return false, .Invalid_Value}
			if part_node.kind == .Condition {return false, .None}
			if part_node.kind == .Block_Statement || part_node.kind == .Do_Body {body_found = true; break}
			part, part_error = syntax.next_sibling(input.tree, part)
			if part_error != .None {return false, .Invalid_Value}
		}
		if !body_found {return false, retained_uncovered_node(input, report)}
		if input.control_flow == nil {return false, retained_uncovered_node(input, report)}
		flow := (^Retained_Control_Flow_Data)(input.control_flow)
		if !flow.complete {return false, .Invalid_Value}
		for target in flow.break_targets {
			if target == input.node {return false, .None}
		}
		return true, .None
	case .Switch_Statement, .Type_Switch_Statement:
		return retained_switch_terminates(scoped, report)
	case .Branch_Statement:
		operator, operator_error := syntax.first_child(input.tree, input.node)
		if operator_error != .None || operator == 0 {return false, .Invalid_Value}
		operator_node, node_error := syntax.node(input.tree, operator)
		if node_error != .None || operator_node.kind != .Operator ||
		   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return false, .Invalid_Value}
		token, token_error := syntax.token(input.tree, operator_node.tokens.start)
		if token_error != .None {return false, .Invalid_Value}
		return token.kind == .Kw_Fallthrough, .None
	case .Expression_Statement:
		if input.control_flow == nil {return false, retained_uncovered_node(input, report)}
		flow := (^Retained_Control_Flow_Data)(input.control_flow)
		if !flow.complete {return false, .Invalid_Value}
		for statement in flow.statements {
			if statement.node == input.node {return statement.terminates, .None}
		}
		return false, retained_uncovered_node(input, report)
	case .Empty_Statement, .Assignment_Statement, .Using_Statement,
	     .Local_Declaration, .Defer_Statement, .Range_For_Statement, .Unroll_For_Statement:
		return false, .None
	}
	return false, retained_uncovered_node(input, report)
}

@(private="package", require_results)
retained_switch_terminates :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (bool, Error) {
	part, error := syntax.first_child(input.tree, input.node)
	if error != .None {return false, .Invalid_Value}
	body := syntax.Node_ID(0)
	for part != 0 {
		node, node_error := syntax.node(input.tree, part)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Switch_Body {body = part; break}
		part, error = syntax.next_sibling(input.tree, part)
		if error != .None {return false, .Invalid_Value}
	}
	if body == 0 {return false, .Invalid_Value}
	clause, clause_error := syntax.first_child(input.tree, body)
	if clause_error != .None {return false, .Invalid_Value}
	has_default := false
	all_terminate := true
	for clause != 0 {
		clause_node, clause_node_error := syntax.node(input.tree, clause)
		if clause_node_error != .None || clause_node.kind != .Case_Clause {return false, .Invalid_Value}
		operator, operator_error := syntax.first_child(input.tree, clause)
		if operator_error != .None || operator == 0 {return false, .Invalid_Value}
		part, error = syntax.next_sibling(input.tree, operator)
		if error != .None || part == 0 {return false, .Invalid_Value}
		part_node, part_error := syntax.node(input.tree, part)
		if part_error != .None {return false, .Invalid_Value}
		if part_node.kind == .Operator {has_default = true}
		case_body := syntax.Node_ID(0)
		for part != 0 {
			part_node, part_error = syntax.node(input.tree, part)
			if part_error != .None {return false, .Invalid_Value}
			if part_node.kind == .Case_Body {case_body = part; break}
			part, error = syntax.next_sibling(input.tree, part)
			if error != .None {return false, .Invalid_Value}
		}
		if case_body == 0 {
			all_terminate = false
		} else if all_terminate {
			nested := input
			nested.node = case_body
			terminates, termination_error := retained_statement_terminates(nested, report)
			if termination_error != .None {return false, termination_error}
			all_terminate = terminates
		}
		clause, clause_error = syntax.next_sibling(input.tree, clause)
		if clause_error != .None {return false, .Invalid_Value}
	}
	if !has_default || !all_terminate {return false, .None}
	if input.control_flow == nil {return false, retained_uncovered_node(input, report)}
	flow := (^Retained_Control_Flow_Data)(input.control_flow)
	if !flow.complete {return false, .Invalid_Value}
	for target in flow.break_targets {
		if target == input.node {return false, .None}
	}
	return true, .None
}
