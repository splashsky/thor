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

@(require_results)
retained_check_reserved_entry :: proc(checker: Retained_Checker, initial_package: Scope_ID, symbol: Symbol_ID, diagnostics: ^Retained_Diagnostic_Sink) -> (bool, Error) {
	if checker == nil {return false, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	if initial_package == 0 || u64(initial_package) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(initial_package) - 1].kind != .Package {return false, .Invalid_Scope}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return false, .Invalid_Symbol}
	entity := artifact.symbols[int(symbol) - 1]
	scope := artifact.scopes[int(entity.scope) - 1]
	if entity.scope != initial_package && (scope.kind != .File || scope.parent != initial_package) {
		return false, .None
	}
	name, name_error := symbol_name(data.artifact, symbol)
	if name_error != .None {return false, name_error}
	if name != "main" || entity.kind == .Procedure {return false, .None}
	if entity.kind != .Constant && entity.kind != .Variable {return false, .Uncovered_Construct}
	error := retained_record_diagnostic(diagnostics, diagnostic.Message{
		code = "SEM041",
		severity = .Error,
		primary = entity.span,
		message = "'main' is reserved as the entry point procedure in the initial scope",
	})
	if error != .None {return false, error}
	return true, .None
}
