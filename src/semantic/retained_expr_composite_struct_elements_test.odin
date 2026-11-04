package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_composite_struct_elements.
@(test)
retained_composite_struct_values :: proc(t: ^testing.T) {
	for example in ([?]struct {slice, incomplete, mismatch: bool}{
		{}, {slice = true}, {incomplete = true}, {slice = true, incomplete = true},
		{mismatch = true}, {slice = true, mismatch = true},
	}) {
		snapshot, _ := source.create_snapshot(1, "input", "{x,y}", context.allocator)
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
			{kind = .Comma, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
			{kind = .Close_Brace, span = {1, 4, 5}}, {kind = .EOF, span = {1, 5, 5}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
			{kind = .Composite_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Element_List, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 3, 4}, tokens = {3, 4}},
		}
		tree, _ := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		defer syntax.destroy_tree(&tree)
		artifact, _ := create_artifact(context.allocator)
		defer destroy_artifact(&artifact)
		checker, _ := create_retained_checker(artifact, context.allocator)
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		members, _ := artifact_scope(artifact, scope, .Block)
		_, _ = artifact_symbol(artifact, "value", members, .Variable, integer, false, {})
		record, _ := retained_struct_type(artifact, members)
		if example.incomplete {record, _ = artifact_struct(artifact, members)}
		container: Type_ID
		if example.slice {container, _ = artifact_slice(artifact, record)} else {container, _ = artifact_array(artifact, record, 2)}
		data := (^Retained_Checker_Data)(checker)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = record})
		_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = integer if example.mismatch else record})
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, expected_type = container,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.incomplete || example.mismatch {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, container)
			testing.expect_value(t, report.node_total, u64(0))
		}
	}
}
