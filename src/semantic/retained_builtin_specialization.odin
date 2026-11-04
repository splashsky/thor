package semantic

import "../syntax"

@(private="package")
retained_builtin_specialization_identity :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	type, error := retained_builtin_type_argument(input, id, report, first)
	if error != .None {return {}, error}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	pattern, pattern_error := retained_builtin_type_argument(input, id, report, second)
	if pattern_error != .None {return {}, pattern_error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, type, &path, 0) || !retained_type_proven(artifact, pattern, &path, 0) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	same, same_error := types_equal(data.artifact, type, pattern)
	if same_error != .None {return {}, same_error}
	if !same {return {}, retained_uncovered_builtin(input, id, report)}
	return retained_builtin_boolean(input, node, false)
}
