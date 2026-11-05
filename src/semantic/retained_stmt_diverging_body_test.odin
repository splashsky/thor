package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_diverging_body_return_reports_at_keyword :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "return", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Return, span = {1, 0, 6}}, {kind = .EOF, span = {1, 6, 6}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 6}, tokens = {0, 2}},
		{kind = .Procedure_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 1}},
		{kind = .Return_Statement, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
		{kind = .Operator, parent = 3, span = {1, 0, 6}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Procedure)
	params, _ := artifact_scope(artifact, scope, .Block)
	results, _ := artifact_scope(artifact, scope, .Block)
	signature, signature_error := retained_proc_type(artifact, params, results, "contextless", diverging = true)
	if !testing.expect_value(t, signature_error, Error.None) {return}
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 3, snapshot = snapshot,
		enclosing_procedure = signature, diagnostics = &sink, scratch = context.allocator,
	}
	report: Uncovered_Report
	testing.expect_value(t, check_retained_statement(input, &report), Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 0})
		testing.expect_value(t, messages[0].message, "Diverging procedures may not return")
	}
	input.diagnostics = nil
	testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
}

@(test)
retained_diverging_fallthrough_reports_procedure_name :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "{}", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}}, {kind = .Close_Brace, span = {1, 1, 2}},
		{kind = .EOF, span = {1, 2, 2}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 2}, tokens = {0, 3}},
		{kind = .Block_Statement, parent = 1, span = {1, 0, 2}, tokens = {0, 2}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "f", scope, .Procedure, 0, false, {})
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		retention_owner = owner, diagnostics = &sink, scratch = context.allocator,
	}
	report: Uncovered_Report
	testing.expect_value(t, retained_body_missing_return(input, &report, true), Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 1, 1})
		testing.expect_value(t, messages[0].message, "Missing diverging call at the end of the procedure 'f'")
	}
	sink = Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.retention_owner = 0
	testing.expect_value(t, retained_body_missing_return(input, &report, true), Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Missing diverging call at the end of the procedure")
	}
}
