package semantic

import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_matrix_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	if token.kind != .Integer || len(output) == 0 {return {}, false, .Invalid_Value}
	output[0] = 2 if token.origin == 4 else 3
	return literal.Number{kind = .Integer, base = 10, digits = output[:1]}, true, .None
}

@(test)
retained_matrix_identity_layout_and_validation :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	complex, _ := retained_typed_basic(artifact, .Complex64)
	float, _ := retained_typed_basic(artifact, .F32)
	named_float, _ := artifact_distinct(artifact, float)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	quaternion, _ := retained_typed_basic(artifact, .Quaternion64)
	untyped, _ := retained_untyped_basic(artifact, .Integer)
	column, error := retained_matrix_type(artifact, complex, 2, 3, false)
	if !testing.expect_value(t, error, Error.None) {return}
	copy: Type_ID
	copy, error = retained_matrix_type(artifact, complex, 2, 3, false)
	if !testing.expect_value(t, error, Error.None) {return}
	row: Type_ID
	row, error = retained_matrix_type(artifact, complex, 2, 3, true)
	if !testing.expect_value(t, error, Error.None) {return}
	equal, equal_error := types_equal(artifact, column, copy)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	equal, equal_error = types_equal(artifact, column, row)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	size, alignment, extent_error := type_extent(artifact, row, target.windows_amd64())
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(48))
	testing.expect_value(t, alignment, u64(4))
	description := target.windows_amd64()
	description.layout.max_simd_align = 2
	_, alignment, extent_error = type_extent(artifact, column, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, alignment, u64(2))
	for element in ([?]Type_ID{boolean, quaternion, untyped}) {
		_, error = retained_matrix_type(artifact, element, 2, 3, false)
		testing.expect_value(t, error, Error.Invalid_Kind)
	}
	for dimensions in ([?][2]u64{{0, 3}, {2, 0}, {8, 9}, {65, 1}, {max(u64), max(u64)}}) {
		_, error = retained_matrix_type(artifact, float, dimensions[0], dimensions[1], false)
		testing.expect_value(t, error, Error.Invalid_Value)
	}
	_, error = retained_matrix_type(artifact, named_float, 8, 8, false)
	testing.expect_value(t, error, Error.None)
}

@(test)
retained_matrix_rejects_legacy_publication :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, false, 8)
	_, error := retained_matrix_type(artifact, integer, 2, 3, true)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
}

@(test)
retained_matrix_resolves_row_major_syntax :: proc(t: ^testing.T) {
	text := "#row_major matrix[2,3]f32"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}, origin = 0},
		{kind = .Identifier, span = {1, 1, 10}, origin = 1},
		{kind = .Kw_Matrix, span = {1, 11, 17}, origin = 2},
		{kind = .Open_Bracket, span = {1, 17, 18}, origin = 3},
		{kind = .Integer, span = {1, 18, 19}, origin = 4},
		{kind = .Comma, span = {1, 19, 20}, origin = 5},
		{kind = .Integer, span = {1, 20, 21}, origin = 6},
		{kind = .Close_Bracket, span = {1, 21, 22}, origin = 7},
		{kind = .Identifier, span = {1, 22, 25}, origin = 8},
		{kind = .EOF, span = {1, 25, 25}, origin = 9},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 25}, tokens = {0, 10}},
		{kind = .Type_Directive, parent = 1, span = {1, 0, 25}, tokens = {0, 9}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 10}, tokens = {1, 2}},
		{kind = .Matrix_Type, parent = 2, span = {1, 11, 25}, tokens = {2, 9}},
		{kind = .Operator, parent = 5, span = {1, 11, 17}, tokens = {2, 3}},
		{kind = .Type_Parameters, parent = 5, span = {1, 17, 22}, tokens = {3, 8}},
		{kind = .Literal_Expression, parent = 7, span = {1, 18, 19}, tokens = {4, 5}},
		{kind = .Operator, parent = 7, span = {1, 19, 20}, tokens = {5, 6}},
		{kind = .Literal_Expression, parent = 7, span = {1, 20, 21}, tokens = {6, 7}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 22, 25}, tokens = {8, 9}},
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
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	scope, _ := artifact_scope(artifact, universe, .File)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
		number_reader = {decode = retained_matrix_test_number},
	}
	report: Uncovered_Report
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.Matrix)
	testing.expect_value(t, info.rows, u64(2))
	testing.expect_value(t, info.cols, u64(3))
	testing.expect(t, info.matrix_row_major)
}
