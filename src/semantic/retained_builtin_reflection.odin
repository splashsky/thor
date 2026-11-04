package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_reflection :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node) -> (Retained_Operand, Error) {
	if !input.options.no_rtti || input.diagnostics == nil {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if input.runtime_scope != 0 &&
	   (u64(input.runtime_scope) > u64(len(artifact.scopes)) ||
	    artifact.scopes[int(input.runtime_scope) - 1].kind != .Package) {
		return {}, .Invalid_Scope
	}
	scope := artifact.scopes[int(input.scope) - 1]
	if scope.kind == .Universe || input.scope == input.runtime_scope ||
	   scope.kind == .Package && input.runtime_scope == 0 {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	message := "'type_info_of' has been disallowed"
	if id == Builtin_ID(Builtin_Kind.Typeid_Of) {message = "'typeid_of' has been disallowed"}
	finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = node.span, message = message}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}
