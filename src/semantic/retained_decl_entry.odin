package semantic

import "../diagnostic"
import "../source"

@(require_results)
retained_check_missing_entry :: proc(checker: Retained_Checker, package_scope: Scope_ID, first_token: source.Span, options: Check_Options, diagnostics: ^Retained_Diagnostic_Sink) -> Error {
	if checker == nil {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if package_scope == 0 || u64(package_scope) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(package_scope) - 1].kind != .Package {
		return .Invalid_Scope
	}
	if options.no_entry_point || scope_member(artifact, package_scope, "main", false) != 0 {return .None}
	if first_token.file == 0 || first_token.end < first_token.start {return .Invalid_Value}
	if diagnostics == nil {return .Invalid_Value}
	if diagnostics.message_count < 0 || diagnostics.message_count > len(diagnostics.messages) {return .Invalid_Value}
	if diagnostics.message_count == len(diagnostics.messages) {return .Exhausted}
	point := source.Span{first_token.file, first_token.start, first_token.start}
	diagnostics.messages[diagnostics.message_count] = diagnostic.Message{
		code = "SEM038",
		severity = .Error,
		primary = point,
		message = "Undefined entry point procedure 'main'",
	}
	diagnostics.message_count += 1
	return .None
}
