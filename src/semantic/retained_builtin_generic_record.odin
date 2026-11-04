package semantic

import "../syntax"

@(private="package")
retained_builtin_generic_record_instance :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, first: syntax.Node_ID) -> (Retained_Generic_Instance, Error) {
	type, error := retained_builtin_type_argument(input, id, report, first)
	if error != .None {return {}, error}
	data := (^Retained_Checker_Data)(input.checker)
	identity, identity_error := type_identity(data.artifact, type)
	if identity_error != .None {return {}, identity_error}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	for record in artifact.generic_instances {
		if record.kind != .Record || record.type != identity {continue}
		if record.state != .Complete || u64(record.first) + u64(record.count) > u64(len(artifact.generic_arguments)) {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		path: [65]Type_ID
		if !retained_type_proven(artifact, type, &path, 0) {return {}, retained_uncovered_builtin(input, id, report)}
		return record, .None
	}
	return {}, retained_uncovered_builtin(input, id, report)
}

@(private="package")
retained_builtin_generic_record_count :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	record, error := retained_builtin_generic_record_instance(input, id, report, first)
	if error != .None {return {}, error}
	return retained_builtin_integer(input, node, u64(record.count))
}
