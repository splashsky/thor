package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_type_resolves_nested_enum_and_bit_set :: proc(t: ^testing.T) {
	text := "bit_set[enum u8 {A, _, B}; u8]"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Bit_Set, span = {1, 0, 7}, origin = 0},
		{kind = .Open_Bracket, span = {1, 7, 8}, origin = 1},
		{kind = .Kw_Enum, span = {1, 8, 12}, origin = 2},
		{kind = .Identifier, span = {1, 13, 15}, origin = 3},
		{kind = .Open_Brace, span = {1, 16, 17}, origin = 4},
		{kind = .Identifier, span = {1, 17, 18}, origin = 5},
		{kind = .Comma, span = {1, 18, 19}, origin = 6},
		{kind = .Identifier, span = {1, 20, 21}, origin = 7},
		{kind = .Comma, span = {1, 21, 22}, origin = 8},
		{kind = .Identifier, span = {1, 23, 24}, origin = 9},
		{kind = .Close_Brace, span = {1, 24, 25}, origin = 10},
		{kind = .Semicolon, span = {1, 25, 26}, origin = 11},
		{kind = .Identifier, span = {1, 27, 29}, origin = 12},
		{kind = .Close_Bracket, span = {1, 29, 30}, origin = 13},
		{kind = .EOF, span = {1, 30, 30}, origin = 14},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 30}, tokens = {0, 15}},
		{kind = .Bit_Set_Type, parent = 1, span = {1, 0, 30}, tokens = {0, 14}},
		{kind = .Operator, parent = 2, span = {1, 0, 7}, tokens = {0, 1}},
		{kind = .Type_Parameters, parent = 2, span = {1, 7, 30}, tokens = {1, 14}},
		{kind = .Enum_Type, parent = 4, span = {1, 8, 25}, tokens = {2, 11}},
		{kind = .Operator, parent = 5, span = {1, 8, 12}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 13, 15}, tokens = {3, 4}},
		{kind = .Field_List, parent = 5, span = {1, 16, 25}, tokens = {4, 11}},
		{kind = .Enum_Field, parent = 8, span = {1, 17, 18}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 9, span = {1, 17, 18}, tokens = {5, 6}},
		{kind = .Enum_Field, parent = 8, span = {1, 20, 21}, tokens = {7, 8}},
		{kind = .Identifier_Expression, parent = 11, span = {1, 20, 21}, tokens = {7, 8}},
		{kind = .Enum_Field, parent = 8, span = {1, 23, 24}, tokens = {9, 10}},
		{kind = .Identifier_Expression, parent = 13, span = {1, 23, 24}, tokens = {9, 10}},
		{kind = .Operator, parent = 4, span = {1, 25, 26}, tokens = {11, 12}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 27, 29}, tokens = {12, 13}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	base, _ := retained_typed_basic(artifact, .U8)
	_, _ = artifact_symbol(artifact, "u8", scope, .Type_Name, base, false, {1, 13, 15})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	bitset, resolve_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, resolve_error, Error.None) {return}
	testing.expect_value(t, report.node_total, u64(0))
	data := (^Artifact_Data)(artifact)
	set_info := data.types[int(bitset) - 1]
	testing.expect_value(t, set_info.count, u64(3))
	enum_type := set_info.elem_a
	enum_info := data.types[int(enum_type) - 1]
	testing.expect_value(t, enum_info.enum_next_index, u32(3))
	testing.expect_value(t, enum_info.enum_max_index, u32(2))
	symbol := scope_member(data, enum_info.members, "B", false)
	if !testing.expect(t, symbol != 0) {return}
	value, value_error := retained_enum_member_exact(checker, enum_type, symbol)
	if !testing.expect_value(t, value_error, Error.None) {return}
	testing.expect_value(t, (^Retained_Checker_Data)(checker).values[int(value) - 1].value.components[0].text, "2")
}

@(test)
retained_type_resolves_default_enum_base :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input.odin", "enum {A, B}", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Enum, span = {1, 0, 4}, origin = 0},
		{kind = .Open_Brace, span = {1, 5, 6}, origin = 1},
		{kind = .Identifier, span = {1, 6, 7}, origin = 2},
		{kind = .Comma, span = {1, 7, 8}, origin = 3},
		{kind = .Identifier, span = {1, 9, 10}, origin = 4},
		{kind = .Close_Brace, span = {1, 10, 11}, origin = 5},
		{kind = .EOF, span = {1, 11, 11}, origin = 6},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 7}},
		{kind = .Enum_Type, parent = 1, span = {1, 0, 11}, tokens = {0, 6}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Field_List, parent = 2, span = {1, 5, 11}, tokens = {1, 6}},
		{kind = .Enum_Field, parent = 4, span = {1, 6, 7}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 6, 7}, tokens = {2, 3}},
		{kind = .Enum_Field, parent = 4, span = {1, 9, 10}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 7, span = {1, 9, 10}, tokens = {4, 5}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	enum_type, resolve_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, resolve_error, Error.None) {return}
	data := (^Artifact_Data)(artifact)
	info := data.types[int(enum_type) - 1]
	testing.expect_value(t, data.types[int(info.elem_a) - 1].basic.typed, target.Basic_Kind.Int)
	symbol, member_error := retained_enum_member(artifact, enum_type, "B")
	if !testing.expect_value(t, member_error, Error.None) {return}
	value, value_error := retained_enum_member_exact(checker, enum_type, symbol)
	if !testing.expect_value(t, value_error, Error.None) {return}
	testing.expect_value(t, (^Retained_Checker_Data)(checker).values[int(value) - 1].value.components[0].text, "1")
}
