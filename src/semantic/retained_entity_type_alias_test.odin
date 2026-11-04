package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_forward_type_alias.
@(test)
retained_forward_type_alias_resolves_to_existing_type :: proc(t: ^testing.T) {
	text := "A::B;B::int;A"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
		{kind = .Semicolon, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 6}},
		{kind = .Colon, span = {1, 6, 7}}, {kind = .Colon, span = {1, 7, 8}},
		{kind = .Identifier, span = {1, 8, 11}}, {kind = .Semicolon, span = {1, 11, 12}},
		{kind = .Identifier, span = {1, 12, 13}}, {kind = .EOF, span = {1, 13, 13}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 13}, tokens = {0, 12}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Value_Declaration, parent = 1, span = {1, 5, 11}, tokens = {5, 9}},
		{kind = .Name, parent = 7, span = {1, 5, 6}, tokens = {5, 6}},
		{kind = .Value_Region, parent = 7, span = {1, 8, 11}, tokens = {8, 9}},
		{kind = .Expression_List, parent = 9, span = {1, 8, 11}, tokens = {8, 9}},
		{kind = .Identifier_Expression, parent = 10, span = {1, 8, 11}, tokens = {8, 9}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 12, 13}, tokens = {10, 11}},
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
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	first, _ := artifact_symbol(artifact, "A", pkg, .Constant, 0, false, {1, 0, 1})
	second, _ := artifact_symbol(artifact, "B", pkg, .Constant, 0, false, {1, 5, 6})
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {first, 1, 2, 0}), Error.None)
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {second, 1, 7, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, tree = tree, snapshot = snapshot}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 12, snapshot = snapshot,
		description = description, scratch = context.allocator, declaration_files = files[:],
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, value.mode, Addressing_Mode.Type)
	testing.expect_value(t, value.symbol, first)
	testing.expect_value(t, value.provenance, syntax.Node_Ref{12, {1, 12, 13}})
	basic, basic_error := retained_basic_info(artifact, value.type)
	testing.expect_value(t, basic_error, Error.None)
	testing.expect_value(t, basic.typed, target.Basic_Kind.Int)
	for symbol in ([2]Symbol_ID{first, second}) {
		kind, kind_error := symbol_kind(artifact, symbol)
		testing.expect_value(t, kind_error, Error.None)
		testing.expect_value(t, kind, Symbol_Kind.Type_Name)
		alias, alias_error := symbol_alias(artifact, symbol)
		testing.expect_value(t, alias_error, Error.None)
		testing.expect_value(t, alias, true)
	}
	used_type, type_error := retained_resolve_type(input, &report)
	testing.expect_value(t, type_error, Error.None)
	testing.expect_value(t, used_type, value.type)
}

// Reference: m3expr_forward_type_alias.
@(test)
retained_wrapped_type_alias_preserves_symbol_proof :: proc(t: ^testing.T) {
	text := "A::(int);A"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
		{kind = .Identifier, span = {1, 4, 7}}, {kind = .Close_Paren, span = {1, 7, 8}},
		{kind = .Semicolon, span = {1, 8, 9}}, {kind = .Identifier, span = {1, 9, 10}},
		{kind = .EOF, span = {1, 10, 10}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 10}, tokens = {0, 9}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 8}, tokens = {0, 6}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 8}, tokens = {3, 6}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 8}, tokens = {3, 6}},
		{kind = .Parenthesized_Expression, parent = 5, span = {1, 3, 8}, tokens = {3, 6}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 4, 7}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 9, 10}, tokens = {7, 8}},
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
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	alias, _ := artifact_symbol(artifact, "A", pkg, .Constant, 0, false, {1, 0, 1})
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {alias, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, tree = tree, snapshot = snapshot}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 8, snapshot = snapshot,
		description = description, scratch = context.allocator, declaration_files = files[:],
	}
	report: Uncovered_Report
	input.node = 6
	integer, _ := retained_typed_basic(artifact, .Int)
	_, unproved_error := retained_resolve_type_alias_declaration(input, 0, {mode = .Type, type = integer}, &report)
	testing.expect_value(t, unproved_error, Error.Uncovered_Construct)
	alias_kind, alias_kind_error := symbol_kind(artifact, alias)
	testing.expect_value(t, alias_kind_error, Error.None)
	testing.expect_value(t, alias_kind, Symbol_Kind.Constant)
	input.node = 8
	value, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, value.mode, Addressing_Mode.Type)
	testing.expect_value(t, value.symbol, alias)
	kind, kind_error := symbol_kind(artifact, alias)
	is_alias, alias_error := symbol_alias(artifact, alias)
	testing.expect_value(t, kind_error, Error.None)
	testing.expect_value(t, kind, Symbol_Kind.Type_Name)
	testing.expect_value(t, alias_error, Error.None)
	testing.expect(t, is_alias)
	basic, basic_error := retained_basic_info(artifact, value.type)
	testing.expect_value(t, basic_error, Error.None)
	testing.expect_value(t, basic.typed, target.Basic_Kind.Int)
}
