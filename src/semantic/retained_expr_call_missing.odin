package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_empty_call_missing :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, params: Scope_ID, node: syntax.Node) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return {}, artifact_error}
	first: Symbol_ID
	for parameter, index in artifact.symbols {
		if parameter.scope != params {continue}
		if parameter.kind != .Variable || parameter.type == 0 || parameter.any_int ||
		   parameter.by_ptr || parameter.no_alias || parameter.no_capture {
			return retained_expr_uncovered(input, report)
		}
		id := Symbol_ID(index + 1)
		_, _, found, default_error := parameter_default_value(checker.artifact, id)
		if default_error != .None {return {}, default_error}
		if found {return retained_expr_uncovered(input, report)}
		if first == 0 {first = id}
	}
	if first == 0 {return {}, .Invalid_Value}
	parameter := artifact.symbols[int(first) - 1]
	basic, basic_error := retained_basic_info(checker.artifact, parameter.type)
	if basic_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if basic_error != .None {return {}, basic_error}
	if basic.typed != .Int {return retained_expr_uncovered(input, report)}
	name := member_name(artifact, parameter)
	if len(name) == 0 {name = "_"}
	prefix := "Parameter '"
	suffix := "' of type 'int' is missing in procedure call"
	if len(name) > max(int) - len(prefix) - len(suffix) {return {}, .Too_Large}
	message := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], name)
	at += copy(message[at:], suffix)
	if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = node.span, message = string(message[:at]),
	}); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
