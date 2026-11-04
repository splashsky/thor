package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_stmt_branch :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	node, node_error := syntax.node(input.tree, operator)
	if node_error != .None || node.kind != .Operator || u64(node.tokens.end) != u64(node.tokens.start) + 1 {
		return .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, node.tokens.start)
	if token_error != .None || token.span != node.span {return .Invalid_Value}
	if token.kind != .Kw_Break && token.kind != .Kw_Continue {return retained_uncovered_node(input, report)}
	label, label_error := syntax.next_sibling(input.tree, operator)
	if label_error != .None {return .Invalid_Value}
	if label != 0 {return retained_uncovered_node(input, report)}
	resolution, resolution_error := retained_resolve_branch_target(input, true, token.kind == .Kw_Continue, true)
	if resolution_error != .None {return resolution_error}
	if !resolution.procedure_found || resolution.uncovered_context {return retained_uncovered_node(input, report)}
	if token.kind == .Kw_Break && resolution.termination_target != 0 {
		if flow_error := retained_flow_break(input, resolution.termination_target); flow_error != .None {return flow_error}
	}
	if resolution.target != 0 {return .None}
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	message := "'break' only allowed in non-inline loops or 'switch' statements"
	if token.kind == .Kw_Continue {message = "'continue' only allowed in non-inline loops"}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error,
		primary = {token.span.file, token.span.start, token.span.start}, message = message,
	})
}
