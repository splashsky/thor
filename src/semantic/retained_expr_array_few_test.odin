package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_array_few.
@(test)
retained_short_array_checks_elements_before_arity :: proc(t: ^testing.T) {
	for example in ([?]struct {count: u64, sink, mismatch: bool, message: string}{
		{3, true, false, "Expected 3 values for this array literal, got 2"},
		{12, true, false, "Expected 12 values for this array literal, got 2"},
		{3, false, false, ""},
		{3, true, true, ""},
		{1, true, false, ""},
		{u64(max(i64)) + 1, true, false, ""},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "{a,b}", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		tokens := [6]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}},
			{kind = .Identifier, span = {1, 1, 2}, origin = 1},
			{kind = .Comma, span = {1, 2, 3}, origin = 2},
			{kind = .Identifier, span = {1, 3, 4}, origin = 3},
			{kind = .Close_Brace, span = {1, 4, 5}, origin = 4},
			{kind = .EOF, span = {1, 5, 5}, origin = 5},
		}
		nodes := [5]syntax.Node{
			{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
			{kind = .Composite_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Element_List, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 3, 4}, tokens = {3, 4}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		boolean, _ := retained_typed_basic(artifact, .Bool)
		array, array_error := artifact_array(artifact, integer, example.count)
		testing.expect_value(t, array_error, Error.None)
		data := (^Retained_Checker_Data)(checker)
		_, a_error := retained_universe_add(data, "a", .Variable, {mode = .Variable, type = integer})
		_, b_error := retained_universe_add(data, "b", .Variable, {mode = .Variable, type = boolean if example.mismatch else integer})
		testing.expect_value(t, a_error, Error.None)
		testing.expect_value(t, b_error, Error.None)
		messages: [2]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, expected_type = array,
		}
		if example.sink {input.diagnostics = &sink}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if len(example.message) != 0 {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			testing.expect_value(t, sink.message_count, 1)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 5})
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].help, "")
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}

@(test)
retained_empty_array_does_not_report_short_count :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "{}", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [3]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}},
		{kind = .Close_Brace, span = {1, 1, 2}, origin = 1},
		{kind = .EOF, span = {1, 2, 2}, origin = 2},
	}
	nodes := [3]syntax.Node{
		{kind = .File, span = {1, 0, 2}, tokens = {0, 3}},
		{kind = .Composite_Expression, parent = 1, span = {1, 0, 2}, tokens = {0, 2}},
		{kind = .Element_List, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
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
	integer, _ := retained_typed_basic(artifact, .Int)
	array, _ := artifact_array(artifact, integer, 3)
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator, expected_type = array, diagnostics = &sink,
	}
	report: Uncovered_Report
	_, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
}
