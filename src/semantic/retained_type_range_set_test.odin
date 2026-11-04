package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_range_bit_set_identity_and_extent :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	integer, _ := retained_typed_basic(artifact, .Int)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	array, error := retained_range_bit_set(artifact, integer, 0, -3, 4, description)
	if !testing.expect_value(t, error, Error.None) {return}
	copy, _ := retained_range_bit_set(artifact, integer, 0, -3, 4, description)
	shifted, _ := retained_range_bit_set(artifact, integer, 0, -2, 5, description)
	other_type, _ := retained_range_bit_set(artifact, u8_type, 0, 0, 7, description)
	plain, _ := retained_range_bit_set(artifact, integer, 0, 0, 7, description)
	backed, backed_error := retained_range_bit_set(artifact, integer, u8_type, 5, 12, description)
	testing.expect_value(t, backed_error, Error.None)
	plain_same_bounds, _ := retained_range_bit_set(artifact, integer, 0, 5, 12, description)
	for pair in ([?]struct {a, b: Type_ID, equal: bool}{
		{array, copy, true}, {array, shifted, false}, {other_type, plain, false},
		{backed, plain_same_bounds, false},
	}) {
		equal, equal_error := types_equal(artifact, pair.a, pair.b)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, pair.equal)
	}
	size, alignment, extent_error := type_extent(artifact, array, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(1))
	testing.expect_value(t, alignment, u64(1))
	empty, empty_error := retained_range_bit_set(artifact, integer, 0, 0, -1, description)
	testing.expect_value(t, empty_error, Error.None)
	size, alignment, extent_error = type_extent(artifact, empty, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(1))
	testing.expect_value(t, alignment, u64(1))
	_, negative_backing := retained_range_bit_set(artifact, integer, u8_type, -1, 1, description)
	testing.expect_value(t, negative_backing, Error.Invalid_Value)
	_, too_wide := retained_range_bit_set(artifact, integer, 0, -64, 64, description)
	testing.expect_value(t, too_wide, Error.Too_Small)
	_, overflow := retained_range_bit_set(artifact, integer, 0, min(i64), max(i64), description)
	testing.expect_value(t, overflow, Error.Overflow)
}

@(private="package")
retained_range_set_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	if token.kind != .Integer || len(output) == 0 {return {}, false, .Invalid_Value}
	switch token.span.start {
	case 8: output[0] = 1
	case 12: output[0] = 5
	case 1: output[0] = 3
	case 5: output[0] = 4
	case: return {}, false, .Invalid_Value
	}
	return literal.Number{kind = .Integer, base = 10, digits = output[:1]}, true, .None
}

@(test)
retained_range_bit_set_resolves_syntax :: proc(t: ^testing.T) {
	text := "bit_set[1..<5; u8]"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Bit_Set, span = {1, 0, 7}, origin = 0},
		{kind = .Open_Bracket, span = {1, 7, 8}, origin = 1},
		{kind = .Integer, span = {1, 8, 9}, origin = 2},
		{kind = .Range_Half, span = {1, 9, 12}, origin = 3},
		{kind = .Integer, span = {1, 12, 13}, origin = 4},
		{kind = .Semicolon, span = {1, 13, 14}, origin = 5},
		{kind = .Identifier, span = {1, 15, 17}, origin = 6},
		{kind = .Close_Bracket, span = {1, 17, 18}, origin = 7},
		{kind = .EOF, span = {1, 18, 18}, origin = 8},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 18}, tokens = {0, 9}},
		{kind = .Bit_Set_Type, parent = 1, span = {1, 0, 18}, tokens = {0, 8}},
		{kind = .Operator, parent = 2, span = {1, 0, 7}, tokens = {0, 1}},
		{kind = .Type_Parameters, parent = 2, span = {1, 7, 18}, tokens = {1, 8}},
		{kind = .Range_Expression, parent = 4, span = {1, 8, 13}, tokens = {2, 5}},
		{kind = .Literal_Expression, parent = 5, span = {1, 8, 9}, tokens = {2, 3}},
		{kind = .Operator, parent = 5, span = {1, 9, 12}, tokens = {3, 4}},
		{kind = .Literal_Expression, parent = 5, span = {1, 12, 13}, tokens = {4, 5}},
		{kind = .Operator, parent = 4, span = {1, 13, 14}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 15, 17}, tokens = {6, 7}},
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
		description = description, scratch = context.allocator, number_reader = {decode = retained_range_set_test_number},
	}
	report: Uncovered_Report
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.Bit_Set)
	testing.expect(t, info.retained_bit_set_range)
	testing.expect_value(t, info.retained_bit_set_lower, i64(1))
	testing.expect_value(t, info.retained_bit_set_upper, i64(4))
	testing.expect_value(t, info.count, u64(4))
	integer, _ := retained_typed_basic(artifact, .Int)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	expected, _ := retained_range_bit_set(artifact, integer, u8_type, 1, 4, description)
	equal, equal_error := types_equal(artifact, resolved, expected)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	bad_snapshot, bad_source_error := source.create_snapshot(1, "input.odin", "bit_set[1..<5; b8]", context.allocator)
	if !testing.expect_value(t, bad_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&bad_snapshot)
	bad_tree, bad_tree_error := syntax.create_tree(bad_snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, bad_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&bad_tree)
	input.snapshot, input.tree = bad_snapshot, bad_tree
	_, missing_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	bad_type, bad_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, bad_error, Error.None) {return}
	bad_info, bad_info_error := type_info(artifact, bad_type)
	testing.expect_value(t, bad_info_error, Error.None)
	testing.expect_value(t, bad_info.kind, Type_Kind.Bit_Set)
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), bad_type, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 15, 17})
		testing.expect_value(t, messages[0].message, "Expected an underlying integer or array of integers for the bit set, got b8")
	}
	slice, slice_error := artifact_slice(artifact, u8_type)
	if !testing.expect_value(t, slice_error, Error.None) {return}
	slice_scope, _ := artifact_scope(artifact, universe, .File)
	_, _ = artifact_symbol(artifact, "b8", slice_scope, .Type_Name, slice, false, {1, 15, 17})
	input.scope = slice_scope
	sink = Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	_, slice_error = retained_resolve_type(input, &report)
	testing.expect_value(t, slice_error, Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Expected an underlying integer or array of integers for the bit set, got []u8")
	}
}

@(test)
retained_range_bit_set_resolves_negative_bounds :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input.odin", "-3..=4", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Subtract, span = {1, 0, 1}, origin = 0},
		{kind = .Integer, span = {1, 1, 2}, origin = 1},
		{kind = .Range_Full, span = {1, 2, 5}, origin = 2},
		{kind = .Integer, span = {1, 5, 6}, origin = 3},
		{kind = .EOF, span = {1, 6, 6}, origin = 4},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 6}, tokens = {0, 5}},
		{kind = .Range_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 4}},
		{kind = .Unary_Expression, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
		{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Literal_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Operator, parent = 2, span = {1, 2, 5}, tokens = {2, 3}},
		{kind = .Literal_Expression, parent = 2, span = {1, 5, 6}, tokens = {3, 4}},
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
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
		number_reader = {decode = retained_range_set_test_number},
	}
	report: Uncovered_Report
	element, lower, upper, error := retained_bit_set_range(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, lower, i64(-3))
	testing.expect_value(t, upper, i64(4))
	integer, _ := retained_typed_basic(artifact, .Int)
	equal, equal_error := types_equal(artifact, element, integer)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
}
