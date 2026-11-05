package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_struct_runtime and composite_paren_positional_clean.
@(test)
retained_struct_composites_check_all_positional_fields :: proc(t: ^testing.T) {
	for example in ([?]struct {raw_union, has_default, private, missing, constant, mismatch, policy, all_or_none, simple, covered: bool}{
		{covered = true},
		{all_or_none = true, covered = true},
		{simple = true, covered = true},
		{all_or_none = true, missing = true},
		{raw_union = true},
		{has_default = true},
		{private = true},
		{missing = true},
		{constant = true, covered = true},
		{mismatch = true},
		{policy = true},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "{a,b}", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [6]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}},
			{kind = .Identifier, span = {1, 1, 2}, origin = 1},
			{kind = .Comma, span = {1, 2, 3}, origin = 2},
			{kind = .Identifier, span = {1, 3, 4}, origin = 3},
			{kind = .Close_Brace, span = {1, 4, 5}, origin = 4},
			{kind = .EOF, span = {1, 5, 5}, origin = 5},
		}
		nodes := [5]syntax.Node{
			{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
			{kind = .Composite_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Element_List, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 3, 4}, tokens = {3, 4}},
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
		members, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		untyped, _ := retained_untyped_basic(artifact, .Integer)
		boolean, _ := retained_typed_basic(artifact, .Bool)
		first, first_error := artifact_symbol(artifact, "x", members, .Variable, integer, example.private, {})
		_, second_error := artifact_symbol(artifact, "y", members, .Variable, boolean, false, {})
		if !testing.expect_value(t, first_error, Error.None) ||
		   !testing.expect_value(t, second_error, Error.None) {return}
		if example.missing {
			_, third_error := artifact_symbol(artifact, "z", members, .Variable, integer, false, {})
			if !testing.expect_value(t, third_error, Error.None) {return}
		}
		if example.has_default {
			if !testing.expect_value(t, artifact_param_default(artifact, first, 0, ""), Error.None) {return}
		}
		record, record_error := retained_struct_type(artifact, members, raw_union = example.raw_union,
			all_or_none = example.all_or_none, simple = example.simple)
		if !testing.expect_value(t, record_error, Error.None) {return}
		if example.policy {
			diagnostics: aggregate_case
			found, policy_error := attach_aggregate_policy(artifact, record, {raw_union = true}, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			if !testing.expect_value(t, policy_error, Error.None) || !testing.expect_value(t, found, 0) {return}
		}
		data := (^Retained_Checker_Data)(checker)
		exact, exact_error := retained_store_exact(data, 0, exact_test_int("1"))
		if !testing.expect_value(t, exact_error, Error.None) {return}
		_, a_error := retained_universe_add(data, "a", .Constant, {mode = .Constant, type = untyped, exact = exact})
		value := Retained_Operand{mode = .Variable, type = boolean}
		if example.constant {
			value.mode = .Constant
			value.exact, _ = retained_store_exact(data, 0, exact_bool(true))
		}
		if example.mismatch {value.type = integer}
		_, b_error := retained_universe_add(data, "b", .Constant if example.constant else .Variable, value)
		if !testing.expect_value(t, a_error, Error.None) || !testing.expect_value(t, b_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, expected_type = record,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if !example.covered {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Constant if example.constant else Addressing_Mode.Value)
		testing.expect_value(t, result.type, record)
		testing.expect_value(t, result.provenance, syntax.Node_Ref{2, nodes[1].span})
		if example.constant && testing.expect(t, result.exact != 0) {
			stored := data.values[int(result.exact) - 1]
			if testing.expect_value(t, len(stored.compound_elements), 2) {
				first_exact := data.values[int(stored.compound_elements[0]) - 1].value
				second_exact := data.values[int(stored.compound_elements[1]) - 1].value
				testing.expect_value(t, first_exact.components[0].text, "1")
				testing.expect_value(t, second_exact.boolean, true)
			}
		}
	}
}
