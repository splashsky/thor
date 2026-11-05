package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3_named_same_spelling and m3_named_same_spelling_wrapped.
@(test)
retained_assignment_disambiguates_equal_named_types :: proc(t: ^testing.T) {
	main_text := "package main\nValue\nx"
	other_text := "package other\nValue"
	main_snapshot, main_error := source.create_snapshot(1, "main.odin", main_text, context.allocator)
	if !testing.expect_value(t, main_error, source.Error.None) {return}
	defer source.destroy_snapshot(&main_snapshot)
	other_snapshot, other_error := source.create_snapshot(2, "other.odin", other_text, context.allocator)
	if !testing.expect_value(t, other_error, source.Error.None) {return}
	defer source.destroy_snapshot(&other_snapshot)
	main_tokens := [?]syntax.Token{
		{kind = .Kw_Package, span = {1, 0, 7}},
		{kind = .Identifier, span = {1, 8, 12}},
		{kind = .Identifier, span = {1, 13, 18}},
		{kind = .Identifier, span = {1, 19, 20}},
		{kind = .EOF, span = {1, 20, 20}},
	}
	main_nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 20}, tokens = {0, 5}},
		{kind = .Package_Clause, parent = 1, span = {1, 0, 12}, tokens = {0, 2}},
		{kind = .Name, parent = 2, span = {1, 8, 12}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 19, 20}, tokens = {3, 4}},
	}
	main_tree, main_tree_error := syntax.create_tree(main_snapshot, main_tokens[:], main_nodes[:], context.allocator)
	if !testing.expect_value(t, main_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&main_tree)
	other_tokens := [?]syntax.Token{
		{kind = .Kw_Package, span = {2, 0, 7}},
		{kind = .Identifier, span = {2, 8, 13}},
		{kind = .Identifier, span = {2, 14, 19}},
		{kind = .EOF, span = {2, 19, 19}},
	}
	other_nodes := [?]syntax.Node{
		{kind = .File, span = {2, 0, 19}, tokens = {0, 4}},
		{kind = .Package_Clause, parent = 1, span = {2, 0, 13}, tokens = {0, 2}},
		{kind = .Name, parent = 2, span = {2, 8, 13}, tokens = {1, 2}},
	}
	other_tree, other_tree_error := syntax.create_tree(other_snapshot, other_tokens[:], other_nodes[:], context.allocator)
	if !testing.expect_value(t, other_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&other_tree)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	main_package, _ := artifact_scope(artifact, universe, .Package)
	main_file, _ := artifact_scope(artifact, main_package, .File)
	other_package, _ := artifact_scope(artifact, universe, .Package)
	other_file, _ := artifact_scope(artifact, other_package, .File)
	integer, _ := retained_typed_basic(artifact, .Int)
	main_type, _ := artifact_distinct(artifact, integer)
	other_type, _ := artifact_distinct(artifact, integer)
	_, _ = artifact_symbol(artifact, "Value", main_package, .Type_Name, main_type, false, {1, 13, 18})
	_, _ = artifact_symbol(artifact, "Value", other_package, .Type_Name, other_type, false, {2, 14, 19})
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	files := [?]Retained_Declaration_File{
		{file = 1, scope = main_file, snapshot = main_snapshot, tree = main_tree},
		{file = 2, scope = other_file, snapshot = other_snapshot, tree = other_tree},
	}
	messages: [1]diagnostic.Message
	notes: [1]string
	text: [512]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = main_tree, scope = main_file, node = 4, snapshot = main_snapshot,
		description = target.windows_amd64(), diagnostics = &sink, scratch = context.allocator, declaration_files = files[:],
	}
	report: Uncovered_Report
	value := Retained_Operand{mode = .Value, type = other_type, provenance = {4, main_nodes[3].span}}
	result, error := retained_check_assignment(input, value, main_type, "variable declaration", true, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	if !testing.expect_value(t, sink.message_count, 1) {return}
	testing.expect_value(t, messages[0].message, "Cannot assign value 'x' of type 'Value (package other)' to 'Value (package main)' in a variable declaration")
	if testing.expect_value(t, len(messages[0].notes), 1) {
		testing.expect_value(t, messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type Value")
	}
	input.declaration_files = files[:1]
	sink = Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
	_, missing_error := retained_check_assignment(input, value, main_type, "variable declaration", true, &report)
	testing.expect_value(t, missing_error, Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
}
