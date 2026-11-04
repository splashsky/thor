package semantic

import "../syntax"

@(private="package", require_results)
retained_type_specialized :: proc(input: Retained_Check_Input, id: syntax.Node_ID, actual: Type_ID, report: ^Uncovered_Report) -> (bool, Error) {
	marker, marker_error := syntax.first_child(input.tree, id)
	if marker_error != .None || marker == 0 {return false, .Invalid_Value}
	name, name_error := syntax.next_sibling(input.tree, marker)
	if name_error != .None || name == 0 {return false, .Invalid_Value}
	slash, slash_error := syntax.next_sibling(input.tree, name)
	if slash_error != .None {return false, .Invalid_Value}
	if slash == 0 {return true, .None}
	operator, operator_error := syntax.node(input.tree, slash)
	specialization, specialization_error := syntax.next_sibling(input.tree, slash)
	if operator_error != .None || operator.kind != .Operator || operator.tokens.end != operator.tokens.start + 1 ||
	   specialization_error != .None || specialization == 0 {return false, .Invalid_Value}
	token, token_error := syntax.token(input.tree, operator.tokens.start)
	after, after_error := syntax.next_sibling(input.tree, specialization)
	if token_error != .None || token.kind != .Divide || token.span != operator.span || after_error != .None || after != 0 {
		return false, .Invalid_Value
	}
	shape_id, shape, shape_error := retained_builtin_unparen(input.tree, specialization)
	if shape_error != .None {return false, shape_error}
	if shape.kind == .Slice_Type {
		parameters, parameters_error := syntax.first_child(input.tree, shape_id)
		if parameters_error != .None || parameters == 0 {return false, .Invalid_Value}
		element, element_error := syntax.next_sibling(input.tree, parameters)
		if element_error != .None || element == 0 {return false, .Invalid_Value}
		element_id, element_node, node_error := retained_builtin_unparen(input.tree, element)
		if node_error != .None {return false, node_error}
		if element_node.kind != .Polymorphic_Type {return false, .None}
		if _, _, name_error := retained_generic_syntax_name(input, element_id); name_error == .Uncovered_Construct {
			return false, .None
		} else if name_error != .None {
			return false, name_error
		}
	} else if shape.kind != .Call_Expression {
		return false, .None
	}
	nested := input
	nested.node = specialization
	expected, expected_error := retained_resolve_type(nested, report)
	if expected_error != .None {return false, expected_error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	current := actual
	for _ in 0..=len(artifact.types) {
		matches, match_error := types_equal(data.artifact, current, expected)
		if match_error != .None || matches {return matches, match_error}
		canonical, canonical_error := type_identity(data.artifact, current)
		if canonical_error != .None {return false, canonical_error}
		info, info_error := type_info(data.artifact, canonical)
		if info_error != .None {return false, info_error}
		if info.kind != .Distinct {return false, .None}
		if info.elem_a == 0 {return false, .Invalid_Type}
		current = info.elem_a
	}
	return false, .Dangling_Reference
}
