package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_constant_selector and its wrapped form.
@(test)
retained_constant_struct_field_preserves_exact_value :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "s.x", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}},
		{kind = .Identifier, span = {1, 2, 3}}, {kind = .EOF, span = {1, 3, 3}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 3}, tokens = {0, 4}},
		{kind = .Selector_Expression, parent = 1, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Name, parent = 2, span = {1, 2, 3}, tokens = {2, 3}},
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
	scope, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, scope, .Block)
	integer, _ := retained_typed_basic(artifact, .Int)
	field, _ := artifact_symbol(artifact, "x", members, .Variable, integer, false, {})
	record, _ := retained_struct_type(artifact, members)
	data := (^Retained_Checker_Data)(checker)
	element, _ := retained_store_exact(data, 0, exact_test_int("7"))
	exact, _ := retained_store_exact(data, 0, Exact_Value{kind = .Compound}, []Exact_ID{element})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	base := Retained_Operand{mode = .Constant, type = record, exact = exact}
	result, error := retained_struct_selector_value(input, &report, nodes[1], 3, "x", base)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, result.mode, Addressing_Mode.Constant)
	testing.expect_value(t, result.type, integer)
	testing.expect_value(t, result.symbol, field)
	testing.expect_value(t, result.exact, element)
	empty, empty_error := retained_store_exact(data, 0, Exact_Value{kind = .Compound})
	if !testing.expect_value(t, empty_error, Error.None) {return}
	base.exact = empty
	_, error = retained_struct_selector_value(input, &report, nodes[1], 3, "x", base)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	input.type_only_operand = 3
	_, error = retained_struct_selector_value(input, &report, nodes[1], 3, "x", base)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	input.type_only_operand = 2
	result, error = retained_struct_selector_value(input, &report, nodes[1], 3, "x", base)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, result.mode, Addressing_Mode.Constant)
	testing.expect_value(t, result.type, integer)
	testing.expect_value(t, data.values[int(result.exact) - 1].value.kind, Exact_Kind.Invalid)
	array, array_error := artifact_array(artifact, integer, 1)
	if !testing.expect_value(t, array_error, Error.None) {return}
	base.type, base.exact = array, exact
	input.type_only_operand = 0
	_, error = retained_struct_selector_value(input, &report, nodes[1], 3, "x", base)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
