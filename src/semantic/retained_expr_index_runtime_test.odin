package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: procedure_slice_parameter_index_clean.
@(test)
retained_runtime_index_addressability_and_bounds :: proc(t: ^testing.T) {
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
	integer, _ := retained_typed_basic(artifact, .Int)
	string_type, _ := retained_typed_basic(artifact, .String)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	array, _ := artifact_array(artifact, integer, 2)
	slice, _ := artifact_slice(artifact, integer)
	pointer, _ := artifact_pointer(artifact, array)
	multi, _ := artifact_multi_pointer(artifact, integer)
	float, _ := retained_typed_basic(artifact, .F32)
	matrix_column, _ := retained_matrix_type(artifact, float, 2, 3, false)
	matrix_row, _ := retained_matrix_type(artifact, float, 2, 3, true)
	matrix_pointer, _ := artifact_pointer(artifact, matrix_column)
	column_vector, _ := artifact_array(artifact, float, 2)
	row_vector, _ := artifact_array(artifact, float, 3)
	data := (^Retained_Checker_Data)(checker)
	for binding in ([?]struct {name: string, value: Retained_Operand}{
		{"a", {mode = .Variable, type = array}},
		{"r", {mode = .Value, type = array}},
		{"s", {mode = .Value, type = slice}},
		{"p", {mode = .Value, type = pointer}},
		{"m", {mode = .Value, type = multi}},
		{"t", {mode = .Variable, type = string_type}},
		{"i", {mode = .Value, type = integer}},
		{"c", {mode = .Value, type = matrix_column}},
		{"d", {mode = .Variable, type = matrix_row}},
		{"w", {mode = .Value, type = matrix_pointer}},
	}) {
		_, error := retained_universe_add(data, binding.name, .Variable, binding.value)
		if !testing.expect_value(t, error, Error.None) {return}
	}
	buffer: [32]u8
	three, value_error := exact_rune(3, buffer[:])
	if !testing.expect_value(t, value_error, Error.None) {return}
	exact, store_error := retained_store_exact(data, 0, three)
	if !testing.expect_value(t, store_error, Error.None) {return}
	_, binding_error := retained_universe_add(data, "j", .Constant, {mode = .Constant, type = integer, exact = exact})
	if !testing.expect_value(t, binding_error, Error.None) {return}
	two, two_error := exact_rune(2, buffer[:])
	if !testing.expect_value(t, two_error, Error.None) {return}
	two_id, two_store_error := retained_store_exact(data, 0, two)
	if !testing.expect_value(t, two_store_error, Error.None) {return}
	_, binding_error = retained_universe_add(data, "u", .Constant, {mode = .Constant, type = integer, exact = two_id})
	if !testing.expect_value(t, binding_error, Error.None) {return}
	negative := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "-1"}, {}, {}, {}}}
	negative_id, negative_error := retained_store_exact(data, 0, negative)
	if !testing.expect_value(t, negative_error, Error.None) {return}
	_, binding_error = retained_universe_add(data, "k", .Constant, {mode = .Constant, type = integer, exact = negative_id})
	if !testing.expect_value(t, binding_error, Error.None) {return}
	for example in ([?]struct {text: string, mode: Addressing_Mode, type: Type_ID, covered, unchecked: bool}{
		{"a[i]", .Variable, integer, true, false},
		{"r[i]", .Value, integer, true, false},
		{"s[i]", .Variable, integer, true, false},
		{"p[i]", .Variable, integer, true, false},
		{"t[i]", .Value, u8_type, true, false},
		{"a[j]", .Invalid, 0, false, false},
		{"a[k]", .Invalid, 0, false, false},
		{"m[k]", .Variable, integer, true, false},
		{"a[k]", .Variable, integer, true, true},
		{"a[j]", .Variable, integer, true, true},
		{"c[i]", .Value, column_vector, true, false},
		{"c[u]", .Value, column_vector, true, false},
		{"d[i]", .Variable, row_vector, true, false},
		{"d[u]", .Invalid, 0, false, false},
		{"w[i]", .Variable, column_vector, true, false},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		tokens := [5]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Open_Bracket, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, 3}, origin = 2},
			{kind = .Close_Bracket, span = {1, 3, 4}, origin = 3},
			{kind = .EOF, span = {1, 4, 4}, origin = 4},
		}
		nodes := [5]syntax.Node{
			{kind = .File, span = {1, 0, 4}, tokens = {0, 5}},
			{kind = .Index_Expression, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Subscript, parent = 2, span = {1, 1, 4}, tokens = {1, 4}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {
			source.destroy_snapshot(&snapshot)
			return
		}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		input.checking_policy.no_bounds_check = example.unchecked
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.covered {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, example.mode)
			same, equal_error := types_equal(artifact, result.type, example.type)
			testing.expect_value(t, equal_error, Error.None)
			testing.expect(t, same)
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
	for example in ([?]struct {text: string, type: Type_ID, covered: bool}{
		{"a[i:]", slice, true},
		{"a[j:]", 0, false},
		{"r[i:]", 0, false},
		{"s[i:]", slice, true},
		{"p[i:]", slice, true},
		{"t[i:]", string_type, true},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		tokens := [6]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Open_Bracket, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, 3}, origin = 2},
			{kind = .Colon, span = {1, 3, 4}, origin = 3},
			{kind = .Close_Bracket, span = {1, 4, 5}, origin = 4},
			{kind = .EOF, span = {1, 5, 5}, origin = 5},
		}
		nodes := [6]syntax.Node{
			{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
			{kind = .Slice_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Subscript, parent = 2, span = {1, 1, 5}, tokens = {1, 5}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Operator, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {
			source.destroy_snapshot(&snapshot)
			return
		}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.covered {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			same, equal_error := types_equal(artifact, result.type, example.type)
			testing.expect_value(t, equal_error, Error.None)
			testing.expect(t, same)
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}
