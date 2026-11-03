package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_struct_field_tags_are_decoded_owned_and_copied :: proc(t: ^testing.T) {
	text := `struct{x,y:u8 "tag"}`
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Struct, span = {1, 0, 6}, origin = 0},
		{kind = .Open_Brace, span = {1, 6, 7}, origin = 1},
		{kind = .Identifier, span = {1, 7, 8}, origin = 2},
		{kind = .Comma, span = {1, 8, 9}, origin = 3},
		{kind = .Identifier, span = {1, 9, 10}, origin = 4},
		{kind = .Colon, span = {1, 10, 11}, origin = 5},
		{kind = .Identifier, span = {1, 11, 13}, origin = 6},
		{kind = .String, span = {1, 14, 19}, origin = 7},
		{kind = .Close_Brace, span = {1, 19, 20}, origin = 8},
		{kind = .EOF, span = {1, 20, 20}, origin = 9},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 20}, tokens = {0, 10}},
		{kind = .Struct_Type, parent = 1, span = {1, 0, 20}, tokens = {0, 9}},
		{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
		{kind = .Field_List, parent = 2, span = {1, 6, 20}, tokens = {1, 9}},
		{kind = .Field_Declaration, parent = 4, span = {1, 7, 19}, tokens = {2, 8}},
		{kind = .Name_List, parent = 5, span = {1, 7, 10}, tokens = {2, 5}},
		{kind = .Name, parent = 6, span = {1, 7, 8}, tokens = {2, 3}},
		{kind = .Name, parent = 6, span = {1, 9, 10}, tokens = {4, 5}},
		{kind = .Operator, parent = 5, span = {1, 10, 11}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 11, 13}, tokens = {6, 7}},
		{kind = .Literal_Expression, parent = 5, span = {1, 14, 19}, tokens = {7, 8}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	_, _ = artifact_symbol(artifact, "u8", scope, .Type_Name, u8_type, false, {})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
		text_reader = {decode = retained_literal_test_text},
	}
	report: Uncovered_Report
	missing_reader := input
	missing_reader.text_reader = {}
	_, missing_error := retained_resolve_type(missing_reader, &report)
	testing.expect_value(t, missing_error, Error.Uncovered_Construct)
	record, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	data := (^Artifact_Data)(artifact)
	members := data.types[int(record) - 1].members
	for name in ([?]string{"x", "y"}) {
		field := scope_member(data, members, name, false)
		tag, tag_error := retained_field_tag(artifact, field)
		testing.expect_value(t, tag_error, Error.None)
		testing.expect_value(t, tag, "a\x00b")
	}
	twin, twin_error := retained_resolve_type(input, &report)
	testing.expect_value(t, twin_error, Error.None)
	equal, _ := types_equal(artifact, record, twin)
	testing.expect(t, equal)
	untagged_members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", untagged_members, .Variable, u8_type, false, {})
	_, _ = artifact_symbol(artifact, "y", untagged_members, .Variable, u8_type, false, {})
	untagged, _ := retained_struct_type(artifact, untagged_members)
	equal, _ = types_equal(artifact, record, untagged)
	testing.expect(t, !equal)
	for slice in ([?]bool{false, true}) {
		count := u64(0) if slice else u64(3)
		soa, soa_error := retained_soa_type(artifact, record, count, slice, context.allocator)
		if !testing.expect_value(t, soa_error, Error.None) {return}
		soa_members := data.types[int(soa) - 1].members
		for name in ([?]string{"x", "y"}) {
			field := scope_member(data, soa_members, name, false)
			tag, tag_error := retained_field_tag(artifact, field)
			testing.expect_value(t, tag_error, Error.None)
			testing.expect_value(t, tag, "a\x00b")
		}
	}
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	field := scope_member(data, members, "x", false)
	destroy_artifact(&artifact)
	tag, tag_error := retained_field_tag(fork, field)
	testing.expect_value(t, tag_error, Error.None)
	testing.expect_value(t, tag, "a\x00b")
}
