package semantic

import "../syntax"

@(require_results)
retained_prepare_scope_independent_procedure :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Type_ID, syntax.Node_ID, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return 0, 0, error}
	if node.kind != .Value_Declaration || input.retention_owner == 0 {
		return 0, 0, retained_uncovered_node(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	entry: Retained_Declaration
	found := false
	for candidate in data.declarations {
		if candidate.collected.symbol != input.retention_owner {continue}
		if found {return 0, 0, .Invalid_Value}
		entry, found = candidate, true
	}
	if !found || entry.collected.declaration != input.node || entry.file_scope != input.scope ||
	   entry.declaring_scope != input.scope {
		return 0, 0, retained_uncovered_node(input, report)
	}
	type_node := syntax.Node_ID(0)
	value, value_error := retained_declaration_value_node(input, entry.collected, &type_node, report)
	if value_error != .None {return 0, 0, value_error}
	unwrapped, _, value_node_error := retained_procedure_value(input, value, report)
	if value_node_error != .None {return 0, 0, value_node_error}
	value = unwrapped
	if type_node != 0 {
		return 0, 0, retained_uncovered_node(input, report)
	}
	signature, signature_error := syntax.first_child(input.tree, value)
	if signature_error != .None || signature == 0 {return 0, 0, .Invalid_Value}
	signature_node, signature_node_error := syntax.node(input.tree, signature)
	if signature_node_error != .None {return 0, 0, .Invalid_Value}
	if signature_node.kind != .Procedure_Type {return 0, 0, retained_uncovered_node(input, report)}
	operator, operator_error := syntax.first_child(input.tree, signature)
	if operator_error != .None || operator == 0 {return 0, 0, .Invalid_Value}
	parameters, parameters_error := syntax.next_sibling(input.tree, operator)
	if parameters_error != .None || parameters == 0 {return 0, 0, .Invalid_Value}
	parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
	if parameters_node_error != .None {return 0, 0, .Invalid_Value}
	if parameters_node.kind == .Calling_Convention {
		parameters, parameters_error = syntax.next_sibling(input.tree, parameters)
		if parameters_error != .None || parameters == 0 {return 0, 0, .Invalid_Value}
		parameters_node, parameters_node_error = syntax.node(input.tree, parameters)
		if parameters_node_error != .None {return 0, 0, .Invalid_Value}
	}
	first, first_error := syntax.first_child(input.tree, parameters)
	after, after_error := syntax.next_sibling(input.tree, parameters)
	if first_error != .None || after_error != .None {return 0, 0, .Invalid_Value}
	if parameters_node.kind != .Parameter_List || first != 0 || after != 0 {
		blocked := input
		blocked.node = signature
		return 0, 0, retained_uncovered_node(blocked, report)
	}
	procedure := input
	procedure.node = value
	return retained_prepare_procedure_signature(procedure, report)
}
