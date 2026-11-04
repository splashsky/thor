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
			if value != 0 {return retained_uncovered_node(input, report)}
			returned = true
		} else if node.kind != .Empty_Statement && node.kind != .Expression_Statement &&
		          node.kind != .Switch_Statement {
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
		before := 0
		if node.kind == .Expression_Statement {
			if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
			before = input.diagnostics.message_count
		}
		if error := check_retained_statement(nested, report); error != .None {return error}
		if node.kind == .Expression_Statement {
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
