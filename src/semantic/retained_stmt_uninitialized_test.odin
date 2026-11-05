package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_uninitialized_blank_reports_no_new_declaration :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "_:int", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Identifier, span = {1, 2, 5}}, {kind = .EOF, span = {1, 5, 5}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 5}, tokens = {0, 4}},
		{kind = .Local_Declaration, parent = 1, span = {1, 0, 5}, tokens = {0, 3}},
		{kind = .Name_List, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 2, 5}, tokens = {2, 3}},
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
	scope, _ := artifact_scope(artifact, universe, .Procedure)
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	messages: [1]diagnostic.Message
	notes: [1]string
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, diagnostics = &sink, scratch = context.allocator,
	}
	report: Uncovered_Report
	testing.expect_value(t, check_retained_statement(input, &report), Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, nodes[1].span)
		testing.expect_value(t, messages[0].message, "No new declarations on the left hand side")
		if testing.expect_value(t, len(messages[0].notes), 1) {
			testing.expect_value(t, messages[0].notes[0], "\tSuggestion: Try changing the declaration (:=) to an assignment (=)")
		}
	}
	input.diagnostics = nil
	testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
}
