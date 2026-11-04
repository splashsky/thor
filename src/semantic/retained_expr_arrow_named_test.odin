package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_arrow_named_enum, m3expr_arrow_named_enum_wrapped and m3expr_arrow_named_blank_receiver.
@(test)
retained_arrow_named_argument_receives_enum_hint :: proc(t: ^testing.T) {
	for receiver_name in ([?]string{"self", "_"}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "p->m(v=.A)", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Arrow, span = {1, 1, 3}},
			{kind = .Identifier, span = {1, 3, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
			{kind = .Identifier, span = {1, 5, 6}}, {kind = .Assign, span = {1, 6, 7}},
			{kind = .Dot, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
			{kind = .Close_Paren, span = {1, 9, 10}}, {kind = .EOF, span = {1, 10, 10}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 10}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 9}},
			{kind = .Selector_Expression, parent = 2, span = {1, 0, 4}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 3, span = {1, 1, 3}, tokens = {1, 2}},
			{kind = .Name, parent = 3, span = {1, 3, 4}, tokens = {2, 3}},
			{kind = .Argument_List, parent = 2, span = {1, 4, 10}, tokens = {3, 9}},
			{kind = .Named_Argument, parent = 7, span = {1, 5, 9}, tokens = {4, 8}},
			{kind = .Identifier_Expression, parent = 8, span = {1, 5, 6}, tokens = {4, 5}},
			{kind = .Operator, parent = 8, span = {1, 6, 7}, tokens = {5, 6}},
			{kind = .Implicit_Selector_Expression, parent = 8, span = {1, 7, 9}, tokens = {6, 8}},
			{kind = .Operator, parent = 11, span = {1, 7, 8}, tokens = {6, 7}},
			{kind = .Name, parent = 11, span = {1, 8, 9}, tokens = {7, 8}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {source.destroy_snapshot(&snapshot); return}
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {syntax.destroy_tree(&tree); source.destroy_snapshot(&snapshot); return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {destroy_artifact(&artifact); syntax.destroy_tree(&tree); source.destroy_snapshot(&snapshot); return}
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, scope, .Block)
		members, _ := artifact_scope(artifact, scope, .Block)
		enum_members, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
		integer, _ := retained_typed_basic(artifact, .Int)
		enum_type, _ := retained_enum_type(artifact, enum_members, integer, description)
		_, enum_error := retained_enum_add(artifact, enum_type, 0, "A", exact_test_int("0"), false, {}, description, context.allocator)
		testing.expect_value(t, enum_error, Error.None)
		testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
		named, _ := artifact_reserve_named(artifact)
		pointer, _ := artifact_pointer(artifact, named)
		_ = retained_proc_add(artifact, params, results, false, receiver_name, pointer, {})
		_ = retained_proc_add(artifact, params, results, false, "v", enum_type, {})
		_ = retained_proc_add(artifact, params, results, true, "", enum_type, {})
		procedure, _ := retained_proc_type(artifact, params, results, "contextless")
		_, _ = artifact_symbol(artifact, "m", members, .Variable, procedure, false, {})
		structure, _ := retained_struct_type(artifact, members)
		testing.expect_value(t, artifact_complete_named(artifact, named, structure), Error.None)
		_, binding_error := retained_universe_add((^Retained_Checker_Data)(checker), "p", .Variable, {mode = .Value, type = pointer})
		testing.expect_value(t, binding_error, Error.None)
		input := Retained_Check_Input{
			checker = checker, tree = tree, node = 2, scope = scope, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if receiver_name == "_" {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Value)
			testing.expect_value(t, value.type, enum_type)
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}
