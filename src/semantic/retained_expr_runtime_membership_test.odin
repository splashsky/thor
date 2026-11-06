package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3runtime_membership and m3runtime_membership_wrapped.
@(test)
retained_range_set_runtime_membership :: proc(t: ^testing.T) {
	snapshot, _ := source.create_snapshot(1, "input", "x in s", context.allocator)
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Kw_In, span = {1, 2, 4}},
		{kind = .Identifier, span = {1, 5, 6}}, {kind = .EOF, span = {1, 6, 6}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 6}, tokens = {0, 4}},
		{kind = .Binary_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 2, 4}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 5, 6}, tokens = {2, 3}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	for runtime_set in ([2]bool{false, true}) {
		artifact, _ := create_artifact(context.allocator)
		checker, _ := create_retained_checker(artifact, context.allocator)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
		integer, _ := retained_typed_basic(artifact, .Int)
		set, set_error := retained_range_bit_set(artifact, integer, 0, 0, 7, description)
		testing.expect_value(t, set_error, Error.None)
		data := (^Retained_Checker_Data)(checker)
		mask, _ := retained_store_exact(data, 0, exact_test_int("1"))
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
		set_operand := Retained_Operand{mode = .Constant, type = set, exact = mask}
		set_kind := Symbol_Kind.Constant
		if runtime_set {set_kind, set_operand.mode, set_operand.exact = .Variable, .Variable, 0}
		_, _ = retained_universe_add(data, "s", set_kind, set_operand)
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		testing.expect_value(t, result.exact, Exact_ID(0))
		basic, basic_error := retained_basic_info(artifact, result.type)
		testing.expect_value(t, basic_error, Error.None)
		testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Bool)
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
	}
}
