package parser

import "../source"
import "../lexer"
import "../syntax"
import "../diagnostic"

@(require_results)
measure_foreign_body :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool, scope: Foreign_Body_Scope) -> (Foreign_Body_Result, Expression_Error) {
	if scope != .File && scope != .Procedure {return {}, .Invalid_Context}
	entry := Grammar_Context.Foreign_Body_File if scope == .File else Grammar_Context.Foreign_Body_Procedure
	result, error := measure_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, entry)
	return Foreign_Body_Result{result.node_count, result.diagnostic_count, result.region_count, result.expression, scope, result.has_errors}, error
}

@(require_results)
parse_foreign_body :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool, scope: Foreign_Body_Scope, nodes: []syntax.Node, messages: []diagnostic.Message) -> (Foreign_Body_Result, Expression_Error) {
	if scope != .File && scope != .Procedure {return {}, .Invalid_Context}
	entry := Grammar_Context.Foreign_Body_File if scope == .File else Grammar_Context.Foreign_Body_Procedure
	result, error := parse_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, entry, nodes, messages)
	return Foreign_Body_Result{result.node_count, result.diagnostic_count, result.region_count, result.expression, scope, result.has_errors}, error
}

@(private="package", require_results)
foreign_direct_context :: proc "contextless" (scope: Statement_Context) -> bool {
	return scope == .Foreign_File || scope == .Foreign_Procedure
}

@(private="package", require_results)
foreign_when_context :: proc "contextless" (scope: Statement_Context) -> Statement_Context {
	if scope == .Foreign_File {return .Foreign_When_File}
	if scope == .Foreign_Procedure {return .Foreign_When_Procedure}
	return scope
}

@(private="package")
foreign_item_check :: proc(data: ^Expression_Data, item: int) {
	if item == 0 {return}
	node := &data.nodes[item - 1]
	if node.node.kind == .Attributed_Declaration {
		list := node.first
		if list == 0 {return}
		attached := data.nodes[list - 1].next
		if attached == 0 {return}
		node = &data.nodes[attached - 1]
	}
	kind := node.node.kind
	if kind == .Foreign_Value_Declaration || kind == .When_Statement || kind == .Empty_Statement || kind == .Invalid {return}
	expression_message(data, "PAR116", "A foreign block item must be a declaration or 'when'.", "Declare a procedure or variable, or select declarations with 'when'.", int(node.node.tokens.start))
}

@(private="package")
foreign_file_statement :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) {
	scope := frame.statement.scope
	if scope != .Foreign_File && scope != .Foreign_When_File {return}
	#partial switch kind {
	case .Kw_If, .Kw_For, .Kw_Switch, .Kw_Return, .Kw_Defer, .Open_Brace:
		expression_message(data, "PAR117", "This statement cannot appear at file scope.", "Put executable statements inside a procedure.")
	}
}
