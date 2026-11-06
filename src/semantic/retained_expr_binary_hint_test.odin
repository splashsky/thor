package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_binary_set_hint and its wrapped form.
@(test)
retained_binary_supplies_typed_left_operand_hint :: proc(t: ^testing.T) {
	text := "a + {b}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Add, span = {1, 2, 3}},
		{kind = .Open_Brace, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 6}},
		{kind = .Close_Brace, span = {1, 6, 7}}, {kind = .EOF, span = {1, 7, 7}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 7}, tokens = {0, 6}},
		{kind = .Binary_Expression, parent = 1, span = {1, 0, 7}, tokens = {0, 5}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 2, 3}, tokens = {1, 2}},
		{kind = .Composite_Expression, parent = 2, span = {1, 4, 7}, tokens = {2, 5}},
		{kind = .Element_List, parent = 5, span = {1, 4, 7}, tokens = {2, 5}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 5, 6}, tokens = {3, 4}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	for example in ([?]struct {runtime, untyped: bool}{
		{false, false}, {true, false}, {false, true},
	}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		scope, _ := artifact_scope(artifact, 0, .Universe)
		data := (^Retained_Checker_Data)(checker)
		data.universe_scope = scope
		integer, _ := retained_typed_basic(artifact, .Int)
		backing, _ := retained_typed_basic(artifact, .U8)
		set, set_error := retained_range_bit_set(artifact, integer, backing, 0, 7, target.windows_amd64())
		if !testing.expect_value(t, set_error, Error.None) {return}
		left_type := set
		if example.untyped {left_type, _ = retained_untyped_basic(artifact, .Integer)}
		left, _ := retained_store_exact(data, 0, exact_test_int("5"))
		right, _ := retained_store_exact(data, 0, exact_test_int("1"))
		left_mode := Addressing_Mode.Variable if example.runtime else .Constant
		left_kind := Symbol_Kind.Variable if example.runtime else .Constant
		_, left_error := retained_universe_add(data, "a", left_kind, {mode = left_mode, type = left_type, exact = 0 if example.runtime else left})
		_, right_error := retained_universe_add(data, "b", .Constant, {mode = .Constant, type = integer, exact = right})
		if !testing.expect_value(t, left_error, Error.None) || !testing.expect_value(t, right_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if example.untyped {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, value.type, set)
		testing.expect_value(t, value.mode, Addressing_Mode.Value if example.runtime else .Constant)
		if !example.runtime && testing.expect(t, value.exact != 0) {
			testing.expect_value(t, data.values[int(value.exact) - 1].value.components[0].text, "7")
		}
	}
}
