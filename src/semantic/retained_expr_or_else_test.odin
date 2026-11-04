package semantic

import "../syntax"
import "../source"
import "../target"
import "core:testing"

// Reference: m3expr_or_else_pair and or_else_pair_implicit_enum_clean.
@(test)
retained_or_else_boolean_pair :: proc(t: ^testing.T) {
	for example in ([?]struct {status_boolean, fallback_boolean, fallback_constant, fallback_call, fallback_enum, covered, wrapped: bool, status_nilable: int}{
		{true, false, false, false, false, true, false, 0},
		{true, false, true, false, false, true, false, 0},
		{true, false, false, false, true, true, false, 0},
		{false, false, false, false, false, false, false, 0},
		{true, true, false, false, false, false, false, 0},
		{true, false, false, true, false, true, false, 0},
		{true, false, false, true, false, true, true, 0},
		{false, false, false, false, false, true, false, 1},
		{false, false, false, true, false, true, true, 2},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}
		syntax.destroy_tree(&f.tree)
		source.destroy_snapshot(&f.snapshot)
		text := "f() or_else x()" if example.fallback_call else "f() or_else x"
		if example.wrapped {text = "f() or_else (x())"}
		if example.fallback_enum {text = "f() or_else .A"}
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}
		f.snapshot = snapshot
		tokens := [10]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
			{kind = .Close_Paren, span = {1, 2, 3}, origin = 2},
			{kind = .Kw_Or_Else, span = {1, 4, 11}, origin = 3},
			{kind = .Identifier, span = {1, 12, 13}, origin = 4},
			{kind = .EOF, span = {1, 13, 13}, origin = 5},
			{}, {}, {}, {},
		}
		nodes := [10]syntax.Node{
			{kind = .File, span = {1, 0, 13}, tokens = {0, 6}},
			{kind = .Or_Else_Expression, parent = 1, span = {1, 0, 13}, tokens = {0, 5}},
			{kind = .Call_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
			{kind = .Operator, parent = 2, span = {1, 4, 11}, tokens = {3, 4}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 12, 13}, tokens = {4, 5}},
			{}, {}, {},
		}
		token_count, node_count := 6, 7
		if example.fallback_call {
			tokens[5] = {kind = .Open_Paren, span = {1, 13, 14}, origin = 5}
			tokens[6] = {kind = .Close_Paren, span = {1, 14, 15}, origin = 6}
			tokens[7] = {kind = .EOF, span = {1, 15, 15}, origin = 7}
			nodes[0].span.end, nodes[0].tokens.end = 15, 8
			nodes[1].span.end, nodes[1].tokens.end = 15, 7
			nodes[6] = {kind = .Call_Expression, parent = 2, span = {1, 12, 15}, tokens = {4, 7}}
			nodes[7] = {kind = .Identifier_Expression, parent = 7, span = {1, 12, 13}, tokens = {4, 5}}
			nodes[8] = {kind = .Argument_List, parent = 7, span = {1, 13, 15}, tokens = {5, 7}}
			token_count, node_count = 8, 9
			if example.wrapped {
				tokens[4] = {kind = .Open_Paren, span = {1, 12, 13}, origin = 4}
				tokens[5] = {kind = .Identifier, span = {1, 13, 14}, origin = 5}
				tokens[6] = {kind = .Open_Paren, span = {1, 14, 15}, origin = 6}
				tokens[7] = {kind = .Close_Paren, span = {1, 15, 16}, origin = 7}
				tokens[8] = {kind = .Close_Paren, span = {1, 16, 17}, origin = 8}
				tokens[9] = {kind = .EOF, span = {1, 17, 17}, origin = 9}
				nodes[0].span.end, nodes[0].tokens.end = 17, 10
				nodes[1].span.end, nodes[1].tokens.end = 17, 9
				nodes[6] = {kind = .Parenthesized_Expression, parent = 2, span = {1, 12, 17}, tokens = {4, 9}}
				nodes[7] = {kind = .Call_Expression, parent = 7, span = {1, 13, 16}, tokens = {5, 8}}
				nodes[8] = {kind = .Identifier_Expression, parent = 8, span = {1, 13, 14}, tokens = {5, 6}}
				nodes[9] = {kind = .Argument_List, parent = 8, span = {1, 14, 16}, tokens = {6, 8}}
				token_count, node_count = 10, 10
			}
		} else if example.fallback_enum {
			tokens[4] = {kind = .Dot, span = {1, 12, 13}, origin = 4}
			tokens[5] = {kind = .Identifier, span = {1, 13, 14}, origin = 5}
			tokens[6] = {kind = .EOF, span = {1, 14, 14}, origin = 6}
			nodes[0].span.end, nodes[0].tokens.end = 14, 7
			nodes[1].span.end, nodes[1].tokens.end = 14, 6
			nodes[6] = {kind = .Implicit_Selector_Expression, parent = 2, span = {1, 12, 14}, tokens = {4, 6}}
			nodes[7] = {kind = .Operator, parent = 7, span = {1, 12, 13}, tokens = {4, 5}}
			nodes[8] = {kind = .Name, parent = 7, span = {1, 13, 14}, tokens = {5, 6}}
			token_count, node_count = 7, 9
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}
		f.tree = tree
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		boolean, _ := retained_typed_basic(f.artifact, .Bool)
		result_type := integer
		if example.fallback_enum {
			members, _ := artifact_scope(f.artifact, f.scope, .Block)
			enum_type, _ := retained_enum_type(f.artifact, members, integer, target.windows_amd64())
			result_type, _ = artifact_distinct(f.artifact, enum_type)
			_, enum_error := retained_enum_add(f.artifact, enum_type, result_type, "A", exact_test_int("1"), false, {}, target.windows_amd64(), context.allocator)
			if !testing.expect_value(t, enum_error, Error.None) ||
			   !testing.expect_value(t, retained_enum_finish(f.artifact, enum_type), Error.None) {
				retained_builtin_test_destroy(&f)
				return
			}
		}
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", result_type, {}), Error.None)
		status := boolean if example.status_boolean else integer
		if example.status_nilable == 1 {status, _ = artifact_pointer(f.artifact, integer)}
		if example.status_nilable == 2 {
			members, _ := artifact_scope(f.artifact, f.scope, .Block)
			enum_type, _ := retained_enum_type(f.artifact, members, integer, target.windows_amd64())
			status, _ = artifact_distinct(f.artifact, enum_type)
			_, _ = retained_enum_add(f.artifact, enum_type, status, "None", exact_test_int("0"), false, {}, target.windows_amd64(), context.allocator)
			_ = retained_enum_finish(f.artifact, enum_type)
		}
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", status, {}), Error.None)
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		if example.fallback_constant {
			untyped, _ := retained_untyped_basic(f.artifact, .Integer)
			exact, _ := retained_store_exact(data, 0, exact_test_int("7"))
			_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = untyped, exact = exact})
		} else if example.fallback_call {
			fallback_params, _ := artifact_scope(f.artifact, f.scope, .Block)
			fallback_results, _ := artifact_scope(f.artifact, f.scope, .Block)
			testing.expect_value(t, retained_proc_add(f.artifact, fallback_params, fallback_results, true, "", integer, {}), Error.None)
			fallback_procedure, _ := retained_proc_type(f.artifact, fallback_params, fallback_results, "contextless")
			_, _ = retained_universe_add(data, "x", .Variable, {mode = .Value, type = fallback_procedure})
		} else {
			_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = boolean if example.fallback_boolean else integer})
		}
		input := retained_builtin_test_input(&f)
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if example.covered {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Value)
			testing.expect_value(t, value.type, result_type)
			testing.expect_value(t, value.diverges, false)
			testing.expect_value(t, value.provenance, syntax.Node_Ref{input.node, {1, 0, u64(len(text))}})
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
