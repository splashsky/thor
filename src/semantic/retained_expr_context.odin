package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_expr_context :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node) -> (Retained_Operand, Error) {
	if input.context_availability == .Unknown {return retained_expr_uncovered(input, report)}
	if input.context_availability != .Available && input.context_availability != .Unavailable {
		return {}, .Invalid_Kind
	}
	if input.enclosing_procedure == 0 {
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
