package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3runtime_empty_struct and its wrapped form.
@(test)
retained_empty_struct_composite_is_constant :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "{}", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}},
		{kind = .Close_Brace, span = {1, 1, 2}},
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
	universe, _ := artifact_scope(artifact, 0, .Universe)
	scope, _ := artifact_scope(artifact, universe, .Package)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	_, no_hint_error := check_retained_expression(input, &report)
	testing.expect_value(t, no_hint_error, Error.Uncovered_Construct)
	for example in ([?]struct {has_field, raw_union: bool}{{}, {has_field = true}, {has_field = true, raw_union = true}}) {
		members, _ := artifact_scope(artifact, scope, .Block)
		if example.has_field {
			integer, _ := retained_typed_basic(artifact, .Int)
			_, field_error := artifact_symbol(artifact, "hidden", members, .Variable, integer, true, {})
			if !testing.expect_value(t, field_error, Error.None) {return}
		}
		record, record_error := retained_struct_type(artifact, members, raw_union = example.raw_union)
		if !testing.expect_value(t, record_error, Error.None) {return}
		input.expected_type = record
		value, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, value.mode, Addressing_Mode.Constant)
		testing.expect_value(t, value.type, record)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, nodes[1].span})
		data := (^Retained_Checker_Data)(checker)
		if !testing.expect(t, value.exact != 0 && u64(value.exact) <= u64(len(data.values))) {return}
		exact := data.values[int(value.exact) - 1]
		testing.expect_value(t, exact.value.kind, Exact_Kind.Compound)
		testing.expect_value(t, len(exact.compound_elements), 0)
		if example.has_field {
			_, projection_error := retained_struct_selector_value(input, &report, nodes[1], 2, "hidden", value)
			testing.expect_value(t, projection_error, Error.Uncovered_Construct)
		}
	}
}
