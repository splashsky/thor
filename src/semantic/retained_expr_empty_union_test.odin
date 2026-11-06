package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_empty_union_literal and its wrapped form.
@(test)
retained_empty_union_literal_keeps_constant_type :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "{}", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}}, {kind = .Close_Brace, span = {1, 1, 2}},
		{kind = .EOF, span = {1, 2, 2}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 2}, tokens = {0, 3}},
		{kind = .Composite_Expression, parent = 1, span = {1, 0, 2}, tokens = {0, 2}},
		{kind = .Element_List, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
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
	integer, _ := retained_typed_basic(artifact, .Int)
	string_type, _ := retained_typed_basic(artifact, .String)
	int_pointer, _ := artifact_pointer(artifact, integer)
	string_pointer, _ := artifact_pointer(artifact, string_type)
	for example in ([?]struct {policy: Nil_Policy, empty: bool}{
		{.Tagged, false}, {.Shared_Nil, false}, {.No_Nil, false}, {.Tagged, true},
	}) {
		variants := [?]Type_ID{integer, string_type}
		if example.policy == .Shared_Nil {variants = {int_pointer, string_pointer}}
		members := variants[:]
		if example.empty {members = nil}
		type, type_error := retained_test_union(artifact, members, example.policy, description = target.windows_amd64())
		if !testing.expect_value(t, type_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator, expected_type = type,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, value.mode, Addressing_Mode.Constant)
		testing.expect_value(t, value.type, type)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, 2}})
		if testing.expect(t, value.exact != 0) {
			exact := (^Retained_Checker_Data)(checker).values[int(value.exact) - 1]
			testing.expect_value(t, exact.value.kind, Exact_Kind.Compound)
			testing.expect_value(t, len(exact.compound_elements), 0)
		}
	}
}
