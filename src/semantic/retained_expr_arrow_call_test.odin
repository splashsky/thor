package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_arrow_field_call, m3expr_arrow_field_call_wrapped and m3expr_arrow_field_call_receiver.
@(test)
retained_arrow_field_call_supplies_checked_receiver :: proc(t: ^testing.T) {
	for example in 0..<4 {
		text := "p->m(x)"
		if example == 1 {text = "(p)->m((x))"}
		if example == 2 {text = "g()->m(x)"}
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		tokens: [11]syntax.Token
		nodes: [11]syntax.Node
		token_count, node_count := 0, 0
		if example == 1 {
			tokens = {
				{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
				{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Arrow, span = {1, 3, 5}},
				{kind = .Identifier, span = {1, 5, 6}}, {kind = .Open_Paren, span = {1, 6, 7}},
				{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
				{kind = .Close_Paren, span = {1, 9, 10}}, {kind = .Close_Paren, span = {1, 10, 11}},
				{kind = .EOF, span = {1, 11, 11}},
			}
			nodes = {
				{kind = .File, span = {1, 0, 11}, tokens = {0, 11}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 11}, tokens = {0, 10}},
				{kind = .Selector_Expression, parent = 2, span = {1, 0, 6}, tokens = {0, 5}},
				{kind = .Parenthesized_Expression, parent = 3, span = {1, 0, 3}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Operator, parent = 3, span = {1, 3, 5}, tokens = {3, 4}},
				{kind = .Name, parent = 3, span = {1, 5, 6}, tokens = {4, 5}},
				{kind = .Argument_List, parent = 2, span = {1, 6, 11}, tokens = {5, 10}},
				{kind = .Parenthesized_Expression, parent = 8, span = {1, 7, 10}, tokens = {6, 9}},
				{kind = .Identifier_Expression, parent = 9, span = {1, 8, 9}, tokens = {7, 8}},
				{},
			}
			token_count, node_count = 11, 10
		} else if example == 0 || example == 3 {
			tokens = {
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Arrow, span = {1, 1, 3}},
				{kind = .Identifier, span = {1, 3, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
				{kind = .Identifier, span = {1, 5, 6}}, {kind = .Close_Paren, span = {1, 6, 7}},
				{kind = .EOF, span = {1, 7, 7}},
				{}, {}, {}, {},
			}
			nodes = {
				{kind = .File, span = {1, 0, 7}, tokens = {0, 7}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 7}, tokens = {0, 6}},
				{kind = .Selector_Expression, parent = 2, span = {1, 0, 4}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Operator, parent = 3, span = {1, 1, 3}, tokens = {1, 2}},
				{kind = .Name, parent = 3, span = {1, 3, 4}, tokens = {2, 3}},
				{kind = .Argument_List, parent = 2, span = {1, 4, 7}, tokens = {3, 6}},
				{kind = .Identifier_Expression, parent = 7, span = {1, 5, 6}, tokens = {4, 5}},
				{}, {}, {},
			}
			token_count, node_count = 7, 8
		} else {
			tokens = {
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Arrow, span = {1, 3, 5}},
				{kind = .Identifier, span = {1, 5, 6}}, {kind = .Open_Paren, span = {1, 6, 7}},
				{kind = .Identifier, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
				{kind = .EOF, span = {1, 9, 9}}, {}, {},
			}
			nodes = {
				{kind = .File, span = {1, 0, 9}, tokens = {0, 9}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 9}, tokens = {0, 8}},
				{kind = .Selector_Expression, parent = 2, span = {1, 0, 6}, tokens = {0, 5}},
				{kind = .Call_Expression, parent = 3, span = {1, 0, 3}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 4, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 4, span = {1, 1, 3}, tokens = {1, 3}},
				{kind = .Operator, parent = 3, span = {1, 3, 5}, tokens = {3, 4}},
				{kind = .Name, parent = 3, span = {1, 5, 6}, tokens = {4, 5}},
				{kind = .Argument_List, parent = 2, span = {1, 6, 9}, tokens = {5, 8}},
				{kind = .Identifier_Expression, parent = 9, span = {1, 7, 8}, tokens = {6, 7}}, {},
			}
			token_count, node_count = 9, 10
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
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
		description := target.windows_amd64()
		testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
		integer, _ := retained_typed_basic(artifact, .Int)
		named, _ := artifact_reserve_named(artifact)
		pointer, _ := artifact_pointer(artifact, named)
		receiver_type := integer if example == 3 else pointer
		_ = retained_proc_add(artifact, params, results, false, "self", receiver_type, {})
		_ = retained_proc_add(artifact, params, results, false, "value", integer, {})
		_ = retained_proc_add(artifact, params, results, true, "", integer, {})
		procedure, proc_error := retained_proc_type(artifact, params, results, "contextless")
		testing.expect_value(t, proc_error, Error.None)
		_, field_error := artifact_symbol(artifact, "m", members, .Variable, procedure, false, {})
		testing.expect_value(t, field_error, Error.None)
		structure, struct_error := retained_struct_type(artifact, members)
		testing.expect_value(t, struct_error, Error.None)
		testing.expect_value(t, artifact_complete_named(artifact, named, structure), Error.None)
		data := (^Retained_Checker_Data)(checker)
		_, receiver_error := retained_universe_add(data, "p", .Variable, {mode = .Value, type = pointer})
		_, argument_error := retained_universe_add(data, "x", .Variable, {mode = .Value, type = integer})
		get_params, _ := artifact_scope(artifact, scope, .Block)
		get_results, _ := artifact_scope(artifact, scope, .Block)
		_ = retained_proc_add(artifact, get_params, get_results, true, "", pointer, {})
		get_type, get_type_error := retained_proc_type(artifact, get_params, get_results, "contextless")
		testing.expect_value(t, get_type_error, Error.None)
		_, get_error := retained_universe_add(data, "g", .Variable, {mode = .Value, type = get_type})
		testing.expect_value(t, receiver_error, Error.None)
		testing.expect_value(t, argument_error, Error.None)
		testing.expect_value(t, get_error, Error.None)
		input := Retained_Check_Input{
			checker = checker, tree = tree, node = 2, scope = scope, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if example == 3 {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Value)
			testing.expect_value(t, value.type, integer)
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}
