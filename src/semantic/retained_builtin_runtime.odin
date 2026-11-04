package semantic

import "../syntax"

@(private="package")
retained_builtin_runtime_support :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, identity: Retained_Runtime_Entity) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	helper, error := retained_runtime_entity(input, identity)
	if error == .Unresolved || error == .Invalid_Kind {return retained_uncovered_builtin(input, id, report)}
	if error != .None {return error}
	helper_info, helper_error := symbol_info(data.artifact, helper)
	if helper_error != .None {return helper_error}
	if helper_info.kind != .Procedure || helper_info.type == 0 {return retained_uncovered_builtin(input, id, report)}
	helper_type, type_error := type_info(data.artifact, helper_info.type)
	if type_error != .None {return type_error}
	if helper_type.kind != .Proc {return retained_uncovered_builtin(input, id, report)}
	if input.retention_owner == 0 {return .None}
	return artifact_record_retention_dependency(data.artifact, {
		owner = input.retention_owner, symbol = helper, reason = .Runtime_Support, span = node.span,
	})
}
