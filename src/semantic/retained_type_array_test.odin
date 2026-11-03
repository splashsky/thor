package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_array_count_checks_exact_value_and_type :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	data := (^Retained_Checker_Data)(checker)
	untyped_integer, _ := retained_untyped_basic(artifact, .Integer)
	untyped_float, _ := retained_untyped_basic(artifact, .Float)
	untyped_boolean, _ := retained_untyped_basic(artifact, .Bool)
	typed_integer, _ := retained_typed_basic(artifact, .I32)
	typed_float, _ := retained_typed_basic(artifact, .F64)
	distinct_integer, _ := artifact_distinct(artifact, typed_integer)
	input := Retained_Check_Input{checker = checker, description = target.windows_amd64(), scratch = context.allocator}
	items := [?]struct {
		value: Exact_Value,
		type: Type_ID,
		count: u64,
		covered: bool,
	}{
		{exact_test_int("0"), untyped_integer, 0, true},
		{exact_test_int("2"), typed_integer, 2, true},
		{exact_test_int("3"), distinct_integer, 3, true},
		{{kind = .Rational, components = {{kind = .Rational, text = "4/2"}, {}, {}, {}}}, untyped_float, 2, true},
		{{kind = .Rational, components = {{kind = .Rational, text = "3/2"}, {}, {}, {}}}, untyped_float, 0, false},
		{exact_test_int("2"), typed_float, 0, false},
		{exact_bool(true), untyped_boolean, 0, false},
		{exact_test_int("-1"), untyped_integer, 0, false},
		{exact_test_int("9223372036854775808"), untyped_integer, 0, false},
		{exact_test_int("18446744073709551616"), untyped_integer, 0, false},
	}
	for item in items {
		exact, store_error := retained_store_exact(data, 0, item.value)
		if !testing.expect_value(t, store_error, Error.None) {return}
		operand := Retained_Operand{mode = .Constant, type = item.type, exact = exact}
		count, covered, error := retained_array_count(input, operand)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, covered, item.covered)
		if item.covered {testing.expect_value(t, count, item.count)}
	}
	_, covered, error := retained_array_count(input, Retained_Operand{mode = .Value, type = typed_integer})
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !covered)
	_, _, error = retained_array_count(input, Retained_Operand{mode = .Constant, type = typed_integer, exact = max(Exact_ID)})
	testing.expect_value(t, error, Error.Invalid_Constant)
}

@(test)
retained_array_checks_count_before_element :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input.odin", "[?]Missing", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {1, 0, 1}, origin = 0},
		{kind = .Question, span = {1, 1, 2}, origin = 1},
		{kind = .Close_Bracket, span = {1, 2, 3}, origin = 2},
		{kind = .Identifier, span = {1, 3, 10}, origin = 3},
		{kind = .EOF, span = {1, 10, 10}, origin = 4},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 10}, tokens = {0, 5}},
		{kind = .Array_Type, parent = 1, span = {1, 0, 10}, tokens = {0, 4}},
		{kind = .Type_Parameters, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Operator, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 3, 10}, tokens = {3, 4}},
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
	_, error := retained_resolve_type(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Operator)], u64(1))
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Identifier_Expression)], u64(0))
}
