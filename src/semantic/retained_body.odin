package semantic

import "../syntax"

@(require_results)
retained_check_procedure_body :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	signature, body, signature_error := retained_prepare_procedure_signature(input, report)
	if signature_error != .None {return signature_error}
	known, known_error := retained_block_local_options_known(input)
	if known_error != .None {return known_error}
	if !known {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	owner_type, owner_error := symbol_type(data.artifact, input.retention_owner)
	if owner_error != .None {return owner_error}
	if owner_type != 0 {
		equal, equal_error := types_equal(data.artifact, owner_type, signature)
		if equal_error != .None {return equal_error}
		if !equal {return retained_uncovered_node(input, report)}
	}
	_, parameter_error := proc_param_types(data.artifact, signature, nil)
	if parameter_error == .Too_Large {return retained_uncovered_node(input, report)}
	if parameter_error != .None {return parameter_error}
	result_count, result_error := proc_result_count(data.artifact, signature)
	if result_error != .None {return result_error}
	if result_count != 0 {return retained_uncovered_node(input, report)}
	first, first_error := syntax.first_child(input.tree, body)
	if first_error != .None {return .Invalid_Value}
	returned := false
	for current := first; current != 0; {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return .Invalid_Value}
		if returned && node.kind != .Empty_Statement {
			nested := input
			nested.node = current
			return retained_uncovered_node(nested, report)
		}
		if node.kind == .Return_Statement {
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return .Invalid_Value}
			value, value_error := syntax.next_sibling(input.tree, operator)
			if value_error != .None {return .Invalid_Value}
			if value != 0 {
				uncovered := input
				uncovered.node = current
				list, list_error := syntax.node(input.tree, value)
				if list_error != .None {return .Invalid_Value}
				if list.kind != .Expression_List {return retained_uncovered_node(uncovered, report)}
				expression, expression_error := syntax.first_child(input.tree, value)
				if expression_error != .None || expression == 0 {return .Invalid_Value}
				expression_node, expression_node_error := syntax.node(input.tree, expression)
				next, next_error := syntax.next_sibling(input.tree, expression)
				list_next, list_next_error := syntax.next_sibling(input.tree, value)
				if expression_node_error != .None || next_error != .None || list_next_error != .None {
					return .Invalid_Value
				}
				if expression_node.kind != .Literal_Expression || next != 0 || list_next != 0 {
					return retained_uncovered_node(uncovered, report)
				}
			}
			returned = true
		} else if node.kind != .Empty_Statement && node.kind != .Expression_Statement &&
		          node.kind != .Switch_Statement && node.kind != .Block_Statement &&
		          node.kind != .Defer_Statement && node.kind != .If_Statement {
			nested := input
			nested.node = current
			return retained_uncovered_node(nested, report)
		}
		current, node_error = syntax.next_sibling(input.tree, current)
		if node_error != .None {return .Invalid_Value}
	}
	procedure_scope, scope_error := artifact_scope(data.artifact, input.scope, .Procedure)
	if scope_error != .None {return scope_error}
	body_scope, body_scope_error := artifact_scope(data.artifact, procedure_scope, .Block)
	if body_scope_error != .None {return body_scope_error}
	nested := input
	nested.scope, nested.expected_type, nested.enclosing_procedure = body_scope, 0, signature
	nested.context_availability = .Unknown
	for current := first; current != 0; {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return .Invalid_Value}
		nested.node = current
		if node.kind == .Return_Statement {
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return .Invalid_Value}
			value, value_error := syntax.next_sibling(input.tree, operator)
			if value_error != .None {return .Invalid_Value}
			if value == 0 {
				if error := check_retained_statement(nested, report); error != .None {return error}
			} else {
				if error := retained_body_check_diagnostic_statement(nested, report); error != .None {return error}
			}
		} else {
			if error := retained_body_check_no_effect_statement(nested, report); error != .None {return error}
		}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return .Invalid_Value}
		current = next
	}
	return .None
}

@(private="package", require_results)
retained_body_check_no_effect_statement :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return .Invalid_Value}
	#partial switch node.kind {
	case .Block_Statement:
		data := (^Retained_Checker_Data)(input.checker)
		scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
		if scope_error != .None {return scope_error}
		nested := input
		nested.scope, nested.expected_type = scope, 0
		child, child_error := syntax.first_child(input.tree, input.node)
		if child_error != .None {return .Invalid_Value}
		for child != 0 {
			nested.node = child
			if error := retained_body_check_no_effect_statement(nested, report); error != .None {return error}
			child, child_error = syntax.next_sibling(input.tree, child)
			if child_error != .None {return .Invalid_Value}
		}
		return .None
	case .Empty_Statement, .Switch_Statement:
		return check_retained_statement(input, report)
	case .Expression_Statement, .Defer_Statement, .If_Statement:
		expression_statement := syntax.Node_ID(0)
		if node.kind == .Expression_Statement {expression_statement = input.node}
		if node.kind == .Defer_Statement {
			operator, operator_error := syntax.first_child(input.tree, input.node)
			if operator_error != .None || operator == 0 {return .Invalid_Value}
			child, child_error := syntax.next_sibling(input.tree, operator)
			if child_error != .None || child == 0 {return .Invalid_Value}
			deferred, deferred_error := syntax.node(input.tree, child)
			if deferred_error != .None {return .Invalid_Value}
			if deferred.kind == .Block_Statement {
				return retained_body_deferred_return(input, report, operator, child)
			}
			if deferred.kind != .Expression_Statement && deferred.kind != .Local_Declaration {
				return retained_uncovered_node(input, report)
			}
			if deferred.kind == .Expression_Statement {expression_statement = child}
		}
		if expression_statement != 0 {
			handled, optional_error := retained_body_optional_statement(input, report, expression_statement)
			if handled || optional_error != .None {return optional_error}
			covered, covered_error := retained_body_literal_expression_statement(input, expression_statement)
			if covered_error != .None {return covered_error}
			if !covered {return retained_uncovered_node(input, report)}
		}
		if node.kind == .If_Statement {
			covered, covered_error := retained_body_diagnostic_if_shape(input)
			if covered_error != .None {return covered_error}
			if !covered {return retained_uncovered_node(input, report)}
		}
		return retained_body_check_diagnostic_statement(input, report)
	case:
		return retained_uncovered_node(input, report)
	}
}

@(private="package", require_results)
retained_body_deferred_return :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, operator, block: syntax.Node_ID) -> Error {
	operator_node, node_error := syntax.node(input.tree, operator)
	if node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return .Invalid_Value}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_Defer {return .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, block)
	if next_error != .None || next != 0 {return .Invalid_Value}
	current, child_error := syntax.first_child(input.tree, block)
	if child_error != .None {return .Invalid_Value}
	return_statement := syntax.Node_ID(0)
	for current != 0 {
		node, error := syntax.node(input.tree, current)
		if error != .None {return .Invalid_Value}
		if node.kind == .Return_Statement && return_statement == 0 {
			return_statement = current
		} else if node.kind != .Empty_Statement {
			return retained_uncovered_node(input, report)
		}
		current, child_error = syntax.next_sibling(input.tree, current)
		if child_error != .None {return .Invalid_Value}
	}
	if return_statement == 0 {return retained_uncovered_node(input, report)}
	nested := input
	nested.node = return_statement
	return retained_body_check_diagnostic_statement(nested, report)
}

@(private="package", require_results)
retained_body_optional_statement :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, statement: syntax.Node_ID) -> (bool, Error) {
	list, list_error := syntax.first_child(input.tree, statement)
	if list_error != .None || list == 0 {return false, .Invalid_Value}
	list_node, node_error := syntax.node(input.tree, list)
	next, next_error := syntax.next_sibling(input.tree, list)
	if node_error != .None || next_error != .None || next != 0 {return false, .Invalid_Value}
	if list_node.kind != .Expression_List {return false, .None}
	expression, expression_error := syntax.first_child(input.tree, list)
	if expression_error != .None || expression == 0 {return false, .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, expression)
	if next_error != .None || next != 0 {return false, .Invalid_Value}
	node, expression_node_error := syntax.node(input.tree, expression)
	if expression_node_error != .None {return false, .Invalid_Value}
	if node.kind != .Or_Return_Expression && node.kind != .Or_Branch_Expression {return false, .None}
	child, child_error := syntax.first_child(input.tree, expression)
	if child_error != .None || child == 0 {return true, .Invalid_Value}
	covered, covered_error := retained_body_scope_independent_expression(input.tree, child)
	if covered_error != .None {return true, covered_error}
	if !covered {return true, retained_uncovered_node(input, report)}
	nested := input
	nested.node = expression
	if input.diagnostics == nil {return true, retained_uncovered_node(nested, report)}
	before := input.diagnostics.message_count
	_, error := retained_stmt_optional_exit(nested, report)
	if error != .None {return true, error}
	after := input.diagnostics.message_count
	if before < 0 || after < before || after > len(input.diagnostics.messages) {return true, .Invalid_Value}
	for message in input.diagnostics.messages[before:after] {
		if message.severity == .Error {return true, .None}
	}
	return true, retained_uncovered_node(nested, report)
}

@(private="package", require_results)
retained_body_scope_independent_expression :: proc(tree: syntax.Tree, root: syntax.Node_ID) -> (bool, Error) {
	current := root
	for {
		node, node_error := syntax.node(tree, current)
		if node_error != .None {return false, .Invalid_Value}
		#partial switch node.kind {
		case .Literal_Expression, .Parenthesized_Expression, .Unary_Expression, .Binary_Expression, .Operator:
		case: return false, .None
		}
		child, child_error := syntax.first_child(tree, current)
		if child_error != .None {return false, .Invalid_Value}
		if child != 0 {
			current = child
			continue
		}
		for current != root {
			next, next_error := syntax.next_sibling(tree, current)
			if next_error != .None {return false, .Invalid_Value}
			if next != 0 {current = next; break}
			node, node_error = syntax.node(tree, current)
			if node_error != .None {return false, .Invalid_Value}
			current = node.parent
		}
		if current == root {return true, .None}
	}
}

@(private="package", require_results)
retained_body_literal_expression_statement :: proc(input: Retained_Check_Input, statement: syntax.Node_ID) -> (bool, Error) {
	list, list_error := syntax.first_child(input.tree, statement)
	if list_error != .None || list == 0 {return false, .Invalid_Value}
	list_node, node_error := syntax.node(input.tree, list)
	next, next_error := syntax.next_sibling(input.tree, list)
	if node_error != .None || next_error != .None || next != 0 {return false, .Invalid_Value}
	if list_node.kind != .Expression_List {return false, .None}
	current, child_error := syntax.first_child(input.tree, list)
	if child_error != .None || current == 0 {return false, .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, current)
	if next_error != .None || next != 0 {return false, .Invalid_Value}
	for {
		node, error := syntax.node(input.tree, current)
		if error != .None {return false, .Invalid_Value}
		#partial switch node.kind {
		case .Literal_Expression:
			return true, .None
		case .Parenthesized_Expression:
			current, child_error = syntax.first_child(input.tree, current)
		case .Unary_Expression:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return false, .Invalid_Value}
			current, child_error = syntax.next_sibling(input.tree, operator)
		case:
			return false, .None
		}
		if child_error != .None || current == 0 {return false, .Invalid_Value}
		next, next_error = syntax.next_sibling(input.tree, current)
		if next_error != .None || next != 0 {return false, .Invalid_Value}
	}
}

@(private="package", require_results)
retained_body_check_diagnostic_statement :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	before := input.diagnostics.message_count
	if error := check_retained_statement(input, report); error != .None {return error}
	after := input.diagnostics.message_count
	if before < 0 || after < before || after > len(input.diagnostics.messages) {return .Invalid_Value}
	for message in input.diagnostics.messages[before:after] {
		if message.severity == .Error {return .None}
	}
	return retained_uncovered_node(input, report)
}

@(private="package", require_results)
retained_body_diagnostic_if_shape :: proc(input: Retained_Check_Input) -> (bool, Error) {
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return false, .Invalid_Value}
	condition, condition_error := syntax.next_sibling(input.tree, operator)
	if condition_error != .None || condition == 0 {return false, .Invalid_Value}
	condition_node, condition_node_error := syntax.node(input.tree, condition)
	if condition_node_error != .None {return false, .Invalid_Value}
	if condition_node.kind != .Condition {return false, .None}
	expression, expression_error := syntax.first_child(input.tree, condition)
	if expression_error != .None || expression == 0 {return false, .Invalid_Value}
	expression_node, expression_node_error := syntax.node(input.tree, expression)
	extra, extra_error := syntax.next_sibling(input.tree, expression)
	if expression_node_error != .None || extra_error != .None {return false, .Invalid_Value}
	if expression_node.kind != .Literal_Expression || extra != 0 {return false, .None}
	body, body_error := syntax.next_sibling(input.tree, condition)
	if body_error != .None || body == 0 {return false, .Invalid_Value}
	body_node, body_node_error := syntax.node(input.tree, body)
	extra, extra_error = syntax.next_sibling(input.tree, body)
	if body_node_error != .None || extra_error != .None {return false, .Invalid_Value}
	if body_node.kind != .Block_Statement || extra != 0 {return false, .None}
	child, child_error := syntax.first_child(input.tree, body)
	if child_error != .None {return false, .Invalid_Value}
	for child != 0 {
		child_node, child_node_error := syntax.node(input.tree, child)
		if child_node_error != .None {return false, .Invalid_Value}
		if child_node.kind != .Empty_Statement {return false, .None}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return false, .Invalid_Value}
	}
	return true, .None
}
