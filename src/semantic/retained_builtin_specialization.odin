package semantic

import "../syntax"

@(private="package")
retained_builtin_specialization_identity :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	type, error := retained_builtin_type_argument(input, id, report, first)
	if error != .None {return {}, error}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	pattern, pattern_error := retained_builtin_expression_or_type(input, report, second)
	if pattern_error != .None {return {}, pattern_error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, type, &path, 0) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if pattern.mode == .Generic_Record && pattern.generic_record_owner != 0 {
		identity, identity_error := type_identity(data.artifact, type)
		if identity_error != .None {return {}, identity_error}
		for record in artifact.generic_instances {
			if record.kind == .Record && record.type == identity && record.owner == pattern.generic_record_owner &&
			   record.state == .Complete && u64(record.first) + u64(record.count) <= u64(len(artifact.generic_arguments)) {
				return retained_builtin_boolean(input, node, true)
			}
		}
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if pattern.mode != .Type || pattern.type == 0 || !retained_type_proven(artifact, pattern.type, &path, 0) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	same, same_error := types_equal(data.artifact, type, pattern.type)
	if same_error != .None {return {}, same_error}
	if !same {return {}, retained_uncovered_builtin(input, id, report)}
	return retained_builtin_boolean(input, node, false)
}
