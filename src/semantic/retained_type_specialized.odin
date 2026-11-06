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
	_, shape, shape_error := retained_builtin_unparen(input.tree, specialization)
	if shape_error != .None {return false, shape_error}
	nested := input
	nested.node = specialization
	expected, expected_error := retained_resolve_type(nested, report)
	if expected_error != .None {return false, expected_error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, expected, &path, 0) || !retained_type_proven(artifact, actual, &path, 0) {
		return false, retained_uncovered_node(input, report)
	}
	if shape.kind != .Call_Expression {
		expected_base, expected_base_error := retained_underlying_type(data.artifact, expected)
		if expected_base_error != .None {return false, expected_base_error}
		expected_info, expected_info_error := type_info(data.artifact, expected_base)
		if expected_info_error != .None {return false, expected_info_error}
		if expected_info.kind == .Slice {
			bound := false
			for binding in input.polymorphic_bindings {
				if binding.value.mode == .Type && binding.value.type == expected_info.elem_a {bound = true; break}
			}
			if !bound {return false, retained_uncovered_node(input, report)}
		} else if expected_info.kind != .Basic {
			return false, retained_uncovered_node(input, report)
		}
		actual_base, actual_base_error := retained_underlying_type(data.artifact, actual)
		if actual_base_error != .None {return false, actual_base_error}
		return types_equal(data.artifact, actual_base, expected_base)
	}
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
