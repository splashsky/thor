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
	severity, budget_error := retained_diagnostic_prepare(diagnostics, .Error)
	if budget_error != .None {return budget_error}
	if error := retained_diagnostic_reserve(diagnostics, 1, 0, 0, 0); error != .None {return error}
	point := source.Span{first_token.file, first_token.start, first_token.start}
	diagnostics.messages[diagnostics.message_count] = diagnostic.Message{
		code = "SEM038",
		severity = severity,
		primary = point,
		message = "Undefined entry point procedure 'main'",
	}
	diagnostics.message_count += 1
	retained_diagnostic_committed(diagnostics, severity)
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

@(require_results)
retained_check_entry_signature :: proc(input: Retained_Check_Input, symbol: Symbol_ID, signature: Type_ID, runtime_package, bedrock: bool, report: ^Uncovered_Report) -> (bool, Error) {
	_, input_error := retained_check_node(input, report)
	if input_error != .None {return false, input_error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return false, .Invalid_Symbol}
	entity := artifact.symbols[int(symbol) - 1]
	if entity.kind != .Procedure {return false, .Invalid_Kind}
	if signature == 0 || u64(signature) > u64(len(artifact.types)) {return false, .Invalid_Type}
	base, base_error := retained_underlying_type(data.artifact, signature)
	if base_error != .None {return false, base_error}
	info := artifact.types[int(base) - 1]
	if info.kind != .Proc || !info.retained_proc {return false, .Invalid_Type}
	name, name_error := symbol_name(data.artifact, symbol)
	if name_error != .None {return false, name_error}
	if name != "main" || input.options.no_entry_point || runtime_package {return true, .None}
	scope := artifact.scopes[int(entity.scope) - 1]
	if scope.kind != .File && scope.kind != .Package {return false, retained_uncovered_node(input, report)}
	if info.retained_proc_variadic {return false, retained_uncovered_node(input, report)}
	parameters, results: [32]string
	parameter_count, result_count := 0, 0
	for member in artifact.symbols {
		if member.scope != info.params && member.scope != info.results {continue}
		if member.no_alias || member.by_ptr || member.no_capture || member.any_int {
			return false, retained_uncovered_node(input, report)
		}
		canonical, canonical_error := type_identity(data.artifact, member.type)
		if canonical_error != .None {return false, canonical_error}
		member_type := artifact.types[int(canonical) - 1]
		basic := retained_legacy_basic(member_type)
		if basic == .Invalid {return false, retained_uncovered_node(input, report)}
		spelling := retained_basic_spelling({typed = basic})
		if len(spelling) == 0 {return false, retained_uncovered_node(input, report)}
		if member.scope == info.params {
			if parameter_count == len(parameters) {return false, retained_uncovered_node(input, report)}
			parameters[parameter_count] = spelling
			parameter_count += 1
		} else {
			if result_count == len(results) {return false, retained_uncovered_node(input, report)}
			results[result_count] = spelling
			result_count += 1
		}
	}
	convention, convention_ok := conv_canonical(artifact, info.conv_off, info.conv_len)
	if !convention_ok {return false, .Invalid_Value}
	point := source.Span{entity.span.file, entity.span.start, entity.span.start}
	if point.file == 0 {return false, .Invalid_Value}
	if parameter_count != 0 || result_count != 0 {
		if input.diagnostics == nil {return false, retained_uncovered_node(input, report)}
		prefix := "Procedure type of 'main' was expected to be 'proc()', got "
		need := len(prefix) + len("proc") + 6
		for spelling in parameters[:parameter_count] {need += len(spelling) + 2}
		if result_count > 0 {need += 6}
		for spelling in results[:result_count] {need += len(spelling) + 2}
		if len(convention) > max(int) - need {return false, .Too_Large}
		need += len(convention)
		message := make([]u8, need, input.scratch)
		if message == nil {return false, .Allocation_Failed}
		defer delete(message, input.scratch)
		at := copy(message, prefix)
		at += copy(message[at:], "proc")
		if convention != "" {
			at += copy(message[at:], " \"")
			at += copy(message[at:], convention)
			at += copy(message[at:], "\" ")
		}
		at += copy(message[at:], "(")
		for spelling, i in parameters[:parameter_count] {
			if i != 0 {at += copy(message[at:], ", ")}
			at += copy(message[at:], spelling)
		}
		at += copy(message[at:], ")")
		if result_count != 0 {
			at += copy(message[at:], " -> ")
			if result_count > 1 {at += copy(message[at:], "(")}
			for spelling, i in results[:result_count] {
				if i != 0 {at += copy(message[at:], ", ")}
				at += copy(message[at:], spelling)
			}
			if result_count > 1 {at += copy(message[at:], ")")}
		}
		error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM042", severity = .Error, primary = point, message = string(message[:at]),
		})
		if error != .None {return false, error}
		return false, .None
	}
	if convention != "" && (!bedrock || convention != "contextless") {
		if input.diagnostics == nil {return false, retained_uncovered_node(input, report)}
		message := "Procedure 'main' cannot have a custom calling convention"
		if bedrock {message = "Procedure 'main' cannot have a custom calling convention beyond \"odin\" and \"contextless\" with '-bedrock'"}
		error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM042", severity = .Error, primary = point, message = message,
		})
		if error != .None {return false, error}
		return false, .None
	}
	return true, .None
}
