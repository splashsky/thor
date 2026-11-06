package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_non_identifier_label_checks_target :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "1:{}", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Integer, span = {1, 0, 1}},
		{kind = .Colon, span = {1, 1, 2}},
		{kind = .Open_Brace, span = {1, 2, 3}},
		{kind = .Close_Brace, span = {1, 3, 4}},
		{kind = .EOF, span = {1, 4, 4}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 4}, tokens = {0, 5}},
		{kind = .Labeled_Statement, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
		{kind = .Label_Declaration, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
		{kind = .Literal_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Block_Statement, parent = 2, span = {1, 2, 4}, tokens = {2, 4}},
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
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	scope, _ := artifact_scope(artifact, file, .Procedure)
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	body := Retained_Lexical_Body_Data{tree = tree, snapshot = snapshot, procedure_scope = scope}
	defer delete(body.scopes)
	flow: Retained_Control_Flow_Data
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		diagnostics = &sink, scratch = context.allocator,
		lexical_body = Retained_Lexical_Body(&body), control_flow = Retained_Control_Flow(&flow),
	}
	report: Uncovered_Report
	testing.expect_value(t, check_retained_statement(input, &report), Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, nodes[3].span)
		testing.expect_value(t, messages[0].message, "A label's name must be an identifier")
	}
	testing.expect_value(t, len(body.labels), 0)
	testing.expect_value(t, len(body.scopes), 1)
	input.diagnostics = nil
	testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
}
