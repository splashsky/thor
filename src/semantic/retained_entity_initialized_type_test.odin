package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_global_composite and its wrapped form.
@(test)
retained_initialized_variable_keeps_declared_or_inferred_type :: proc(t: ^testing.T) {
	for typed in ([?]bool{false, true}) {
		text := "x:any=y;x" if typed else "x:=y;x"
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		inferred_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
			{kind = .Assign, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
			{kind = .Semicolon, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 6}},
			{kind = .EOF, span = {1, 6, 6}},
		}
		inferred_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
			{kind = .Value_Declaration, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
			{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Value_Region, parent = 2, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Expression_List, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Identifier_Expression, parent = 1, span = {1, 5, 6}, tokens = {5, 6}},
		}
		typed_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 5}}, {kind = .Assign, span = {1, 5, 6}},
			{kind = .Identifier, span = {1, 6, 7}}, {kind = .Semicolon, span = {1, 7, 8}},
			{kind = .Identifier, span = {1, 8, 9}}, {kind = .EOF, span = {1, 9, 9}},
		}
		typed_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 9}, tokens = {0, 8}},
			{kind = .Value_Declaration, parent = 1, span = {1, 0, 7}, tokens = {0, 5}},
			{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Type_Region, parent = 2, span = {1, 2, 5}, tokens = {2, 3}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 2, 5}, tokens = {2, 3}},
			{kind = .Value_Region, parent = 2, span = {1, 6, 7}, tokens = {4, 5}},
			{kind = .Expression_List, parent = 6, span = {1, 6, 7}, tokens = {4, 5}},
			{kind = .Identifier_Expression, parent = 7, span = {1, 6, 7}, tokens = {4, 5}},
			{kind = .Identifier_Expression, parent = 1, span = {1, 8, 9}, tokens = {6, 7}},
		}
		tokens := typed_tokens[:] if typed else inferred_tokens[:]
		nodes := typed_nodes[:] if typed else inferred_nodes[:]
		tree, tree_error := syntax.create_tree(snapshot, tokens, nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		pkg, _ := artifact_scope(artifact, universe, .Package)
		file, _ := artifact_scope(artifact, pkg, .File)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .I32)
		array, _ := artifact_array(artifact, integer, 2)
		destination, _ := retained_typed_basic(artifact, .Any)
		y_type := integer if typed else array
		expected := destination if typed else array
		x, _ := artifact_symbol(artifact, "x", pkg, .Variable, 0, false, {1, 0, 1})
		y, _ := artifact_symbol(artifact, "y", pkg, .Variable, y_type, false, {})
		testing.expect_value(t, retained_register_resolved_entity(checker, y, .Variable), Error.None)
		testing.expect_value(t, retained_register_entity_declaration(checker, file, {x, 1, 2, 0}), Error.None)
		files := [?]Retained_Declaration_File{{file = 1, scope = file, tree = tree, snapshot = snapshot}}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 9 if typed else 7, snapshot = snapshot,
			description = description, scratch = context.allocator, declaration_files = files[:],
		}
		report: Uncovered_Report
		value, error := retained_resolve_entity(input, x, &report)
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, value.mode, Addressing_Mode.Variable)
		testing.expect(t, value.writable_indirect)
		equal, equal_error := types_equal(artifact, value.type, expected)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
		replayed, replay_error := retained_resolve_entity(input, x, &report)
		testing.expect_value(t, replay_error, Error.None)
		testing.expect_value(t, replayed.type, value.type)
		count, count_error := retention_dependency_count(artifact)
		testing.expect_value(t, count_error, Error.None)
		if testing.expect_value(t, count, 1) {
			dependency, dependency_error := retention_dependency_at(artifact, 0)
			testing.expect_value(t, dependency_error, Error.None)
			testing.expect_value(t, dependency.owner, x)
			testing.expect_value(t, dependency.symbol, y)
		}
	}
}
