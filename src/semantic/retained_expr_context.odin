package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_expr_context :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node) -> (Retained_Operand, Error) {
	if input.context_availability == .Unknown {return retained_expr_uncovered(input, report)}
	if input.context_availability != .Available && input.context_availability != .Unavailable {
		return {}, .Invalid_Kind
	}
	in_signature := false
	if input.signature_scope != 0 {
		data := (^Retained_Checker_Data)(input.checker)
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		if u64(input.signature_scope) > u64(len(artifact.scopes)) ||
		   artifact.scopes[int(input.signature_scope) - 1].kind != .Block {return {}, .Invalid_Scope}
		current := input.scope
		for current != 0 && u64(current) <= u64(len(artifact.scopes)) {
			if current == input.signature_scope {in_signature = true; break}
			current = artifact.scopes[int(current) - 1].parent
		}
	}
	if input.enclosing_procedure == 0 && !in_signature {
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = node.span,
			message = "'context' is only allowed within procedures",
		})
		if error != .None {return {}, error}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if input.context_availability == .Unavailable && input.diagnostics == nil {
		return retained_expr_uncovered(input, report)
	}
	type, type_error := retained_runtime_type(input, .Context)
	if type_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if type_error != .None {return {}, type_error}
	if input.context_availability == .Unavailable {
		error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = node.span,
			message = "'context' has not been defined within this scope",
		})
		if error != .None {return {}, error}
	}
	return {mode = .Context, type = type, provenance = {input.node, node.span}}, .None
}
