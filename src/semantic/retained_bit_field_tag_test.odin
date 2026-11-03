package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_bit_field_decodes_and_preserves_tag :: proc(t: ^testing.T) {
	text := `bit_field u8 {a:u8|3 "tag"}`
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Bit_Field, span = {1, 0, 9}, origin = 0},
		{kind = .Identifier, span = {1, 10, 12}, origin = 1},
		{kind = .Open_Brace, span = {1, 13, 14}, origin = 2},
		{kind = .Identifier, span = {1, 14, 15}, origin = 3},
		{kind = .Colon, span = {1, 15, 16}, origin = 4},
		{kind = .Identifier, span = {1, 16, 18}, origin = 5},
		{kind = .Or, span = {1, 18, 19}, origin = 6},
		{kind = .Integer, span = {1, 19, 20}, origin = 7},
		{kind = .String, span = {1, 21, 26}, origin = 8},
		{kind = .Close_Brace, span = {1, 26, 27}, origin = 9},
		{kind = .EOF, span = {1, 27, 27}, origin = 10},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 27}, tokens = {0, 11}},
		{kind = .Bit_Field_Type, parent = 1, span = {1, 0, 27}, tokens = {0, 10}},
		{kind = .Operator, parent = 2, span = {1, 0, 9}, tokens = {0, 1}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 10, 12}, tokens = {1, 2}},
		{kind = .Field_List, parent = 2, span = {1, 13, 27}, tokens = {2, 10}},
		{kind = .Bit_Field_Declaration, parent = 5, span = {1, 14, 26}, tokens = {3, 9}},
		{kind = .Name_List, parent = 6, span = {1, 14, 15}, tokens = {3, 4}},
		{kind = .Name, parent = 7, span = {1, 14, 15}, tokens = {3, 4}},
		{kind = .Operator, parent = 6, span = {1, 15, 16}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 16, 18}, tokens = {5, 6}},
		{kind = .Operator, parent = 6, span = {1, 18, 19}, tokens = {6, 7}},
		{kind = .Bit_Width, parent = 6, span = {1, 19, 20}, tokens = {7, 8}},
		{kind = .Literal_Expression, parent = 12, span = {1, 19, 20}, tokens = {7, 8}},
		{kind = .Literal_Expression, parent = 6, span = {1, 21, 26}, tokens = {8, 9}},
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
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	scope, _ := artifact_scope(artifact, universe, .File)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
		number_reader = {decode = retained_bit_field_test_number},
		text_reader = {decode = retained_literal_test_text},
	}
	report: Uncovered_Report
	type, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, type)
	testing.expect_value(t, info_error, Error.None)
	field, field_error := lookup_name(artifact, info.members, "a")
	testing.expect_value(t, field_error, Error.None)
	tag, tag_error := retained_field_tag(artifact, field)
	testing.expect_value(t, tag_error, Error.None)
	testing.expect_value(t, tag, "a\x00b")
	u8_type, _ := retained_typed_basic(artifact, .U8)
	untagged, untagged_error := retained_bit_field_type(artifact, u8_type, []Retained_Bit_Field{{"a", u8_type, 3, {}}}, description)
	testing.expect_value(t, untagged_error, Error.None)
	equal, equal_error := types_equal(artifact, type, untagged)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	input.text_reader = {}
	_, error = retained_resolve_type(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
