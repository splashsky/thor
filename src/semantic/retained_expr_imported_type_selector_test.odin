package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_imported_type_missing_selector.
@(test)
retained_imported_type_selector_diagnostics :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "dep.S.missing ( dep.S ).missing", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [13]syntax.Token{
		{kind = .Identifier, span = {1, 0, 3}}, {kind = .Dot, span = {1, 3, 4}, origin = 1},
		{kind = .Identifier, span = {1, 4, 5}, origin = 2}, {kind = .Dot, span = {1, 5, 6}, origin = 3},
		{kind = .Identifier, span = {1, 6, 13}, origin = 4}, {kind = .Open_Paren, span = {1, 14, 15}, origin = 5},
		{kind = .Identifier, span = {1, 16, 19}, origin = 6}, {kind = .Dot, span = {1, 19, 20}, origin = 7},
		{kind = .Identifier, span = {1, 20, 21}, origin = 8}, {kind = .Close_Paren, span = {1, 22, 23}, origin = 9},
		{kind = .Dot, span = {1, 23, 24}, origin = 10}, {kind = .Identifier, span = {1, 24, 31}, origin = 11},
		{kind = .EOF, span = {1, 31, 31}, origin = 12},
	}
	nodes := [16]syntax.Node{
		{kind = .File, span = {1, 0, 31}, tokens = {0, 13}},
		{kind = .Selector_Expression, parent = 1, span = {1, 0, 13}, tokens = {0, 5}},
		{kind = .Selector_Expression, parent = 2, span = {1, 0, 5}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 3, span = {1, 0, 3}, tokens = {0, 1}},
		{kind = .Operator, parent = 3, span = {1, 3, 4}, tokens = {1, 2}},
		{kind = .Name, parent = 3, span = {1, 4, 5}, tokens = {2, 3}},
		{kind = .Operator, parent = 2, span = {1, 5, 6}, tokens = {3, 4}},
		{kind = .Name, parent = 2, span = {1, 6, 13}, tokens = {4, 5}},
		{kind = .Selector_Expression, parent = 1, span = {1, 14, 31}, tokens = {5, 12}},
		{kind = .Parenthesized_Expression, parent = 9, span = {1, 14, 23}, tokens = {5, 10}},
		{kind = .Selector_Expression, parent = 10, span = {1, 16, 21}, tokens = {6, 9}},
		{kind = .Identifier_Expression, parent = 11, span = {1, 16, 19}, tokens = {6, 7}},
		{kind = .Operator, parent = 11, span = {1, 19, 20}, tokens = {7, 8}},
		{kind = .Name, parent = 11, span = {1, 20, 21}, tokens = {8, 9}},
		{kind = .Operator, parent = 9, span = {1, 23, 24}, tokens = {10, 11}},
		{kind = .Name, parent = 9, span = {1, 24, 31}, tokens = {11, 12}},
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
	target_pkg, _ := artifact_scope(artifact, universe, .Package)
	members, _ := artifact_scope(artifact, target_pkg, .Block)
	record, _ := retained_struct_type(artifact, members)
	_, type_error := artifact_symbol(artifact, "S", target_pkg, .Type_Name, record, false, {})
	testing.expect_value(t, type_error, Error.None)
	_, import_error := collect_retained_import(checker, file, target_pkg, "dep", {1, 0, 3})
	testing.expect_value(t, import_error, Error.None)
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator, diagnostics = &sink,
	}
	report: Uncovered_Report
	for example in ([?]struct{id: syntax.Node_ID, span: source.Span, message: string}{
		{2, source.Span{1, 0, 5}, "Type 'dep.S' has no field 'missing'"},
		{9, source.Span{1, 14, 23}, "Type '(dep.S)' has no field 'missing'"},
	}) {
		input.node = example.id
		sink.message_count, sink.text_count = 0, 0
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		testing.expect_value(t, sink.message_count, 1)
		if sink.message_count == 1 {
			testing.expect_value(t, messages[0].primary, example.span)
			testing.expect_value(t, messages[0].message, example.message)
		}
	}
	input.node, input.diagnostics = 2, nil
	_, no_sink_error := check_retained_expression(input, &report)
	testing.expect_value(t, no_sink_error, Error.Uncovered_Construct)
}
