package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3exact_string16_units.
@(test)
retained_string16_index_preserves_surrogate_code_units :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "wide[zero]", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [5]syntax.Token{
		{kind = .Identifier, span = {1, 0, 4}},
		{kind = .Open_Bracket, span = {1, 4, 5}, origin = 1},
		{kind = .Identifier, span = {1, 5, 9}, origin = 2},
		{kind = .Close_Bracket, span = {1, 9, 10}, origin = 3},
		{kind = .EOF, span = {1, 10, 10}, origin = 4},
	}
	nodes := [5]syntax.Node{
		{kind = .File, span = {1, 0, 10}, tokens = {0, 5}},
		{kind = .Index_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 4}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Subscript, parent = 2, span = {1, 4, 10}, tokens = {1, 4}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 5, 9}, tokens = {2, 3}},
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
	scope, _ := artifact_scope(artifact, universe, .Package)
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	data := (^Retained_Checker_Data)(checker)
	wide_type, _ := retained_typed_basic(artifact, .String16)
	integer_type, _ := retained_untyped_basic(artifact, .Integer)
	wide, wide_error := retained_store_exact(data, 0, {kind = .String16, string_value = "\x3d\xd8\x00\xde"})
	if !testing.expect_value(t, wide_error, Error.None) {return}
	buffer: [32]u8
	zero_value, zero_value_error := exact_rune(0, buffer[:])
	if !testing.expect_value(t, zero_value_error, Error.None) {return}
	zero, zero_error := retained_store_exact(data, 0, zero_value)
	if !testing.expect_value(t, zero_error, Error.None) {return}
	_, wide_binding := retained_universe_add(data, "wide", .Constant, {mode = .Constant, type = wide_type, exact = wide})
	_, zero_binding := retained_universe_add(data, "zero", .Constant, {mode = .Constant, type = integer_type, exact = zero})
	testing.expect_value(t, wide_binding, Error.None)
	testing.expect_value(t, zero_binding, Error.None)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	result, result_error := check_retained_expression(input, &report)
	if !testing.expect_value(t, result_error, Error.None) {return}
	testing.expect_value(t, result.mode, Addressing_Mode.Constant)
	basic, basic_error := retained_basic_info(artifact, result.type)
	testing.expect_value(t, basic_error, Error.None)
	testing.expect_value(t, basic.typed, target.Basic_Kind.U16)
	testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, "55357")
	testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, 10}})

	slice_snapshot, slice_snapshot_error := source.create_snapshot(2, "input", "wide[zero:zero]", context.allocator)
	if !testing.expect_value(t, slice_snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&slice_snapshot)
	slice_tokens := [7]syntax.Token{
		{kind = .Identifier, span = {2, 0, 4}},
		{kind = .Open_Bracket, span = {2, 4, 5}, origin = 1},
		{kind = .Identifier, span = {2, 5, 9}, origin = 2},
		{kind = .Colon, span = {2, 9, 10}, origin = 3},
		{kind = .Identifier, span = {2, 10, 14}, origin = 4},
		{kind = .Close_Bracket, span = {2, 14, 15}, origin = 5},
		{kind = .EOF, span = {2, 15, 15}, origin = 6},
	}
	slice_nodes := [7]syntax.Node{
		{kind = .File, span = {2, 0, 15}, tokens = {0, 7}},
		{kind = .Slice_Expression, parent = 1, span = {2, 0, 15}, tokens = {0, 6}},
		{kind = .Identifier_Expression, parent = 2, span = {2, 0, 4}, tokens = {0, 1}},
		{kind = .Subscript, parent = 2, span = {2, 4, 15}, tokens = {1, 6}},
		{kind = .Identifier_Expression, parent = 4, span = {2, 5, 9}, tokens = {2, 3}},
		{kind = .Operator, parent = 4, span = {2, 9, 10}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 4, span = {2, 10, 14}, tokens = {4, 5}},
	}
	slice_tree, slice_tree_error := syntax.create_tree(slice_snapshot, slice_tokens[:], slice_nodes[:], context.allocator)
	if !testing.expect_value(t, slice_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&slice_tree)
	input.tree = slice_tree
	input.snapshot = slice_snapshot
	slice, slice_error := check_retained_expression(input, &report)
	if !testing.expect_value(t, slice_error, Error.None) {return}
	slice_value := data.values[int(slice.exact) - 1].value
	testing.expect_value(t, slice_value.kind, Exact_Kind.String16)
	testing.expect_value(t, len(slice_value.string_value), 0)
	testing.expect(t, !slice_value.string16_null)
}
