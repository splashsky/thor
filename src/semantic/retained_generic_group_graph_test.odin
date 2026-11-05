package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3generics_group_graph and its wrapped form.
@(test)
retained_generic_group_graph_resolves_declared_group :: proc(t: ^testing.T) {
	for missing in ([?]bool{false, true}) {retained_generic_group_graph_test(t, missing)}
}

@(private="package")
retained_generic_group_graph_test :: proc(t: ^testing.T, missing: bool) {
	text := "f::proc(){}\ng::proc{h}" if missing else "f::proc(){}\ng::proc{f}"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
		{kind = .Open_Brace, span = {1, 9, 10}}, {kind = .Close_Brace, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 12, 13}}, {kind = .Colon, span = {1, 13, 14}},
		{kind = .Colon, span = {1, 14, 15}}, {kind = .Kw_Proc, span = {1, 15, 19}},
		{kind = .Open_Brace, span = {1, 19, 20}}, {kind = .Identifier, span = {1, 20, 21}},
		{kind = .Close_Brace, span = {1, 21, 22}}, {kind = .EOF, span = {1, 22, 22}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 22}, {0, 16}}, {.Value_Declaration, 1, {1, 0, 11}, {0, 8}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 11}, {3, 8}},
		{.Expression_List, 4, {1, 3, 11}, {3, 8}}, {.Procedure_Expression, 5, {1, 3, 11}, {3, 8}},
		{.Procedure_Type, 6, {1, 3, 9}, {3, 6}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 9}, {4, 6}}, {.Region, 6, {1, 9, 11}, {6, 8}},
		{.Block_Statement, 10, {1, 9, 11}, {6, 8}}, {.Value_Declaration, 1, {1, 12, 22}, {8, 15}},
		{.Name, 12, {1, 12, 13}, {8, 9}}, {.Value_Region, 12, {1, 15, 22}, {11, 15}},
		{.Expression_List, 14, {1, 15, 22}, {11, 15}}, {.Procedure_Group, 15, {1, 15, 22}, {11, 15}},
		{.Operator, 16, {1, 15, 19}, {11, 12}}, {.Identifier_Expression, 16, {1, 20, 21}, {13, 14}},
	}
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	files := [?]Retained_Program_File{{package_index = 0, snapshot = snapshot, tree = tree, declaration_capacity = len(nodes)}}
	result, error := retained_check_program({
		package_count = 1, files = files[:], description = target.windows_amd64(),
		options = {no_entry_point = true}, scratch = context.allocator,
	})
	testing.expect_value(t, error, Error.Uncovered_Construct)
	if missing {
		testing.expect_value(t, result.stage, Retained_Program_Stage.Resolution)
		testing.expect_value(t, result.first_kind, syntax.Kind.Identifier_Expression)
	} else {
		testing.expect_value(t, result.stage, Retained_Program_Stage.Completeness)
	}
}
