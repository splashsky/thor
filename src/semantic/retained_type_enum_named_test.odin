package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3_named_enum_member_type.
@(test)
retained_named_enum_resolution_is_atomic :: proc(t: ^testing.T) {
	for duplicate in ([?]bool{false, true}) {
		text := "enum {A, _, A}" if duplicate else "enum {A, _, B}"
		snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Kw_Enum, span = {1, 0, 4}, origin = 0},
			{kind = .Open_Brace, span = {1, 5, 6}, origin = 1},
			{kind = .Identifier, span = {1, 6, 7}, origin = 2},
			{kind = .Comma, span = {1, 7, 8}, origin = 3},
			{kind = .Identifier, span = {1, 9, 10}, origin = 4},
			{kind = .Comma, span = {1, 10, 11}, origin = 5},
			{kind = .Identifier, span = {1, 12, 13}, origin = 6},
			{kind = .Close_Brace, span = {1, 13, 14}, origin = 7},
			{kind = .EOF, span = {1, 14, 14}, origin = 8},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 14}, tokens = {0, 9}},
			{kind = .Enum_Type, parent = 1, span = {1, 0, 14}, tokens = {0, 8}},
			{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
			{kind = .Field_List, parent = 2, span = {1, 5, 14}, tokens = {1, 8}},
			{kind = .Enum_Field, parent = 4, span = {1, 6, 7}, tokens = {2, 3}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 6, 7}, tokens = {2, 3}},
			{kind = .Enum_Field, parent = 4, span = {1, 9, 10}, tokens = {4, 5}},
			{kind = .Identifier_Expression, parent = 7, span = {1, 9, 10}, tokens = {4, 5}},
			{kind = .Enum_Field, parent = 4, span = {1, 12, 13}, tokens = {6, 7}},
			{kind = .Identifier_Expression, parent = 9, span = {1, 12, 13}, tokens = {6, 7}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		scope, _ := artifact_scope(artifact, 0, .File)
		owner, _ := artifact_reserve_named(artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
			named_enum_owner = owner, named_enum_root = 2,
		}
		report: Uncovered_Report
		bad := input
		bad.named_enum_root = 0
		_, pair_error := retained_resolve_type(bad, &report)
		testing.expect_value(t, pair_error, Error.Invalid_Value)
		bad.named_enum_root = 4
		_, root_error := retained_resolve_type(bad, &report)
		testing.expect_value(t, root_error, Error.Invalid_Value)
		data := (^Artifact_Data)(artifact)
		previous_constants := len(data.constants)
		base, resolve_error := retained_resolve_type(input, &report)
		if duplicate {
			testing.expect_value(t, resolve_error, Error.Uncovered_Construct)
			testing.expect_value(t, data.types[int(owner) - 1].elem_a, Type_ID(0))
			_, retry_error := retained_resolve_type(input, &report)
			testing.expect_value(t, retry_error, Error.Uncovered_Construct)
			testing.expect_value(t, data.types[int(owner) - 1].elem_a, Type_ID(0))
			continue
		}
		if !testing.expect_value(t, resolve_error, Error.None) {return}
		testing.expect_value(t, data.types[int(owner) - 1].elem_a, base)
		info := data.types[int(base) - 1]
		testing.expect(t, info.enum_complete)
		for constant in data.constants[previous_constants:] {
			testing.expect_value(t, constant.type, owner)
		}
		testing.expect_value(t, len(data.constants) - previous_constants, 3)
		for name in ([?]string{"A", "B"}) {
			symbol, member_error := retained_enum_member(artifact, owner, name)
			if !testing.expect_value(t, member_error, Error.None) {return}
			testing.expect_value(t, data.symbols[int(symbol) - 1].type, owner)
			exact, exact_error := retained_enum_member_exact(checker, owner, symbol)
			testing.expect_value(t, exact_error, Error.None)
			testing.expect(t, exact != 0)
		}
		_, reuse_error := retained_resolve_type(input, &report)
		testing.expect_value(t, reuse_error, Error.Invalid_Type)
	}
}

@(test)
retained_enum_members_shadow_outer_values :: proc(t: ^testing.T) {
	text := "enum {A, B = A}"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Enum, span = {1, 0, 4}, origin = 0},
		{kind = .Open_Brace, span = {1, 5, 6}, origin = 1},
		{kind = .Identifier, span = {1, 6, 7}, origin = 2},
		{kind = .Comma, span = {1, 7, 8}, origin = 3},
		{kind = .Identifier, span = {1, 9, 10}, origin = 4},
		{kind = .Assign, span = {1, 11, 12}, origin = 5},
		{kind = .Identifier, span = {1, 13, 14}, origin = 6},
		{kind = .Close_Brace, span = {1, 14, 15}, origin = 7},
		{kind = .EOF, span = {1, 15, 15}, origin = 8},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 15}, tokens = {0, 9}},
		{kind = .Enum_Type, parent = 1, span = {1, 0, 15}, tokens = {0, 8}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Field_List, parent = 2, span = {1, 5, 15}, tokens = {1, 8}},
		{kind = .Enum_Field, parent = 4, span = {1, 6, 7}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 6, 7}, tokens = {2, 3}},
		{kind = .Enum_Field, parent = 4, span = {1, 9, 14}, tokens = {4, 7}},
		{kind = .Identifier_Expression, parent = 7, span = {1, 9, 10}, tokens = {4, 5}},
		{kind = .Operator, parent = 7, span = {1, 11, 12}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 7, span = {1, 13, 14}, tokens = {6, 7}},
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
	scope, _ := artifact_scope(artifact, universe, .File)
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	untyped, _ := retained_untyped_basic(artifact, .Integer)
	data := (^Retained_Checker_Data)(checker)
	testing.expect_value(t, retained_universe_constant(data, "A", untyped, exact_test_int("9")), Error.None)
	owner, _ := artifact_reserve_named(artifact)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
		named_enum_owner = owner, named_enum_root = 2,
	}
	report: Uncovered_Report
	_, resolve_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, resolve_error, Error.None) {return}
	member, member_error := retained_enum_member(artifact, owner, "B")
	if !testing.expect_value(t, member_error, Error.None) {return}
	value, value_error := retained_enum_member_exact(checker, owner, member)
	if !testing.expect_value(t, value_error, Error.None) {return}
	testing.expect_value(t, data.values[int(value) - 1].value.components[0].text, "0")
}

@(test)
retained_named_enum_uses_only_the_designated_node :: proc(t: ^testing.T) {
	text := "enum {A} ^enum {B}"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Enum, span = {1, 0, 4}, origin = 0},
		{kind = .Open_Brace, span = {1, 5, 6}, origin = 1},
		{kind = .Identifier, span = {1, 6, 7}, origin = 2},
		{kind = .Close_Brace, span = {1, 7, 8}, origin = 3},
		{kind = .Pointer, span = {1, 9, 10}, origin = 4},
		{kind = .Kw_Enum, span = {1, 10, 14}, origin = 5},
		{kind = .Open_Brace, span = {1, 15, 16}, origin = 6},
		{kind = .Identifier, span = {1, 16, 17}, origin = 7},
		{kind = .Close_Brace, span = {1, 17, 18}, origin = 8},
		{kind = .EOF, span = {1, 18, 18}, origin = 9},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 18}, tokens = {0, 10}},
		{kind = .Enum_Type, parent = 1, span = {1, 0, 8}, tokens = {0, 4}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Field_List, parent = 2, span = {1, 5, 8}, tokens = {1, 4}},
		{kind = .Enum_Field, parent = 4, span = {1, 6, 7}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 6, 7}, tokens = {2, 3}},
		{kind = .Pointer_Type, parent = 1, span = {1, 9, 18}, tokens = {4, 9}},
		{kind = .Operator, parent = 7, span = {1, 9, 10}, tokens = {4, 5}},
		{kind = .Enum_Type, parent = 7, span = {1, 10, 18}, tokens = {5, 9}},
		{kind = .Operator, parent = 9, span = {1, 10, 14}, tokens = {5, 6}},
		{kind = .Field_List, parent = 9, span = {1, 15, 18}, tokens = {6, 9}},
		{kind = .Enum_Field, parent = 11, span = {1, 16, 17}, tokens = {7, 8}},
		{kind = .Identifier_Expression, parent = 12, span = {1, 16, 17}, tokens = {7, 8}},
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
	scope, _ := artifact_scope(artifact, 0, .File)
	owner, _ := artifact_reserve_named(artifact)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
		named_enum_owner = owner, named_enum_root = 9,
	}
	report: Uncovered_Report
	first, first_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, first_error, Error.None) {return}
	data := (^Artifact_Data)(artifact)
	first_member, _ := retained_enum_member(artifact, first, "A")
	testing.expect_value(t, data.symbols[int(first_member) - 1].type, first)
	testing.expect_value(t, data.types[int(owner) - 1].elem_a, Type_ID(0))
	input.node = 7
	_, enclosing_error := retained_resolve_type(input, &report)
	testing.expect_value(t, enclosing_error, Error.None)
	testing.expect_value(t, data.types[int(owner) - 1].elem_a, Type_ID(0))
	input.node = 9
	second, second_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, second_error, Error.None) {return}
	second_member, _ := retained_enum_member(artifact, owner, "B")
	testing.expect_value(t, data.symbols[int(second_member) - 1].type, owner)
	testing.expect_value(t, data.types[int(owner) - 1].elem_a, second)
}
