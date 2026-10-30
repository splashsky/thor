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
foreign_item_check :: proc(data: ^Expression_Data, item: int, procedure: bool) {
	target := statement_policy_target(data, item)
	if target == 0 {return}
	node := &data.nodes[target - 1]
	kind := node.node.kind
	if kind == .Foreign_Value_Declaration || kind == .When_Statement || kind == .Empty_Statement || kind == .Invalid {return}
	if procedure {
		// Procedure placement leaves probed bare statements and
		// calls to the checker (skipped calls, foreign-block
		// wording for control); directives, attributes, and
		// anything else keep their findings here.
		#partial switch kind {
		case .If_Statement, .For_Statement, .Range_For_Statement, .Switch_Statement, .Return_Statement, .Expression_Statement:
			return
		}
	}
	expression_message(data, "PAR116", "A foreign block item must be a declaration or 'when'.", "Declare a procedure or variable, or select declarations with 'when'.", int(node.node.tokens.start))
}

// File-placement findings use the reference's per-kind nouns with the
// shared `PAR117` code, each at a zero-width point. `do` keeps the
// shared wording: the reference rejects it as a misplaced statement
// head, not as a file-scope statement kind. `return` is reported after
// the keyword at the operand position (see `foreign_file_return`).
@(private="package")
foreign_file_statement :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) {
	scope := frame.statement.scope
	if scope != .Foreign_File && scope != .Foreign_When_File {return}
	if frame.statement.placement_reported {return}
	if kind == .Kw_Return {
		// Reported after the keyword at the operand position.
		return
	}
	message := file_placement_message(kind)
	if message == "" {
		if kind != .Kw_Do {return}
		expression_message(data, "PAR117", "This statement cannot appear at file scope.", "Put executable statements inside a procedure.")
		return
	}
	frame.statement.placement_reported = true
	span := data.tokens[data.position].span
	statement_foreign_message(data, "PAR117", message, "Put executable statements inside a procedure.", source.Span{span.file, span.start, span.start})
}

// `return` reports at the token after the keyword (the value when
// present, otherwise the closing token), matching the reference's
// end-biased point. Only file-placement scopes report here; procedure
// bodies keep the checker's placement rules.
@(private="package")
foreign_file_return :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	scope := frame.statement.scope
	if scope != .Foreign_File && scope != .Foreign_When_File {return}
	if frame.statement.placement_reported {return}
	if data.position >= data.end {return}
	frame.statement.placement_reported = true
	span := data.tokens[data.position].span
	statement_foreign_message(data, "PAR117", "Syntax Error: You cannot use a return statement in the file scope", "Put executable statements inside a procedure.", source.Span{span.file, span.start, span.start})
}
