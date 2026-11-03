package parser

import "../source"
import "../syntax"

@(private="package", require_results)
measure_expression :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors, allow_ranges: bool) -> (Expression_Result, Expression_Error) {
	return measure_grammar(snapshot, tokens, range, workspace, upstream_has_errors, allow_ranges, .Value)
}

@(private="package", require_results)
measure_type :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool) -> (Type_Result, Expression_Error) {
	result, error := measure_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, .Type)
	return Type_Result{result.node_count, result.diagnostic_count, result.region_count, result.expression, result.has_errors}, error
}

@(private="package", require_results)
measure_body :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool) -> (Body_Result, Expression_Error) {
	result, error := measure_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, .Body)
	return Body_Result{result.node_count, result.diagnostic_count, result.region_count, result.expression, result.has_errors}, error
}
