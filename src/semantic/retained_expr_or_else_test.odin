package semantic

import "../syntax"
import "../source"
import "../target"
import "../diagnostic"
import "core:testing"

// Reference: m3expr_or_else_pair and or_else_pair_implicit_enum_clean.
@(test)
retained_or_else_boolean_pair :: proc(t: ^testing.T) {
	for example in ([?]struct {status_boolean, fallback_boolean, fallback_constant, fallback_call, fallback_enum, covered: bool, status_nilable, assignment: int}{
		{true, false, false, false, false, true, 0, 0},
		{true, false, true, false, false, true, 0, 0},
		{true, false, false, false, true, true, 0, 0},
		{false, false, false, false, false, false, 0, 0},
		{true, true, false, false, false, false, 0, 0},
		{true, false, false, true, false, false, 0, 0},
		{false, false, false, false, false, true, 1, 0},
		{false, false, false, false, false, true, 2, 0},
		{true, false, false, false, false, true, 0, 1},
		{true, false, false, false, false, true, 0, 2},
		{true, false, false, false, false, false, 0, 3},
		{true, false, false, false, false, true, 0, 4},
		{true, false, true, false, false, true, 0, 5},
		{true, false, false, false, false, false, 0, 6},
		{true, false, true, false, false, false, 0, 7},
		{true, false, true, false, false, false, 0, 8},
		{true, false, true, false, false, false, 0, 9},
		{true, false, true, false, false, true, 0, 10},
		{true, false, false, false, false, false, 0, 11},
		{true, false, true, false, false, false, 0, 12},
		{true, false, false, false, false, true, 0, 13},
		{true, false, true, false, false, false, 0, 14},
		{true, false, true, false, false, false, 0, 15},
		{true, false, false, false, false, true, 0, 16},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}

		syntax.destroy_tree(&f.tree)
		source.destroy_snapshot(&f.snapshot)
		text := "f() or_else x()" if example.fallback_call else "f() or_else x"
		if example.fallback_enum {text = "f() or_else .A"}
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}
		f.snapshot = snapshot
		tokens := [8]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
			{kind = .Close_Paren, span = {1, 2, 3}, origin = 2},
			{kind = .Kw_Or_Else, span = {1, 4, 11}, origin = 3},
			{kind = .Identifier, span = {1, 12, 13}, origin = 4},
			{kind = .EOF, span = {1, 13, 13}, origin = 5},
			{}, {},
		}
		nodes := [9]syntax.Node{
			{kind = .File, span = {1, 0, 13}, tokens = {0, 6}},
			{kind = .Or_Else_Expression, parent = 1, span = {1, 0, 13}, tokens = {0, 5}},
			{kind = .Call_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
			{kind = .Operator, parent = 2, span = {1, 4, 11}, tokens = {3, 4}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 12, 13}, tokens = {4, 5}},
			{}, {},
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
		fallback_type := boolean if example.fallback_boolean else integer
		if example.assignment == 1 || example.assignment == 3 {
			rawptr, _ := retained_typed_basic(f.artifact, .Rawptr)
			pointer, _ := artifact_pointer(f.artifact, integer)
			result_type, fallback_type = rawptr, pointer
			if example.assignment == 3 {result_type, fallback_type = pointer, rawptr}
		} else if example.assignment == 2 {
			result_type, _ = artifact_array(f.artifact, integer, 3)
		} else if example.assignment == 4 {
			result_type, _ = artifact_pointer(f.artifact, integer)
		} else if example.assignment == 5 || example.assignment == 9 {
			result_type, _ = artifact_array(f.artifact, integer, 3)
		} else if example.assignment == 7 {
			result_type, _ = retained_typed_basic(f.artifact, .U8)
		} else if example.assignment == 10 || example.assignment == 12 || example.assignment == 13 ||
		          example.assignment == 15 || example.assignment == 16 {
			result_type, _ = retained_typed_basic(f.artifact, .Any)
			if example.assignment == 13 || example.assignment == 16 {fallback_type = result_type}
		} else if example.assignment == 14 {
			any_type, _ := retained_typed_basic(f.artifact, .Any)
			result_type, _ = artifact_array(f.artifact, any_type, 3)
		}
		if example.assignment == 4 || example.assignment == 6 {fallback_type, _ = retained_untyped_basic(f.artifact, .Nil)}
		if example.assignment == 11 {fallback_type, _ = retained_untyped_basic(f.artifact, .Uninit)}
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
			exact, _ := retained_store_exact(data, 0, exact_test_int("256" if example.assignment == 7 else "7"))
			if example.assignment == 8 || example.assignment == 9 || example.assignment == 10 ||
			   example.assignment == 12 || example.assignment == 14 || example.assignment == 15 {
				untyped, _ = retained_untyped_basic(f.artifact, .Bool)
				exact, _ = retained_store_exact(data, 0, exact_bool(false))
			}
			_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = untyped, exact = exact})
		} else {
			_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = fallback_type})
		}
		input := retained_builtin_test_input(&f)
		if example.assignment >= 12 && example.assignment <= 14 {
			input.retention_owner, _ = artifact_symbol(f.artifact, "owner", f.scope, .Procedure, 0, false, {})
		}
		if example.assignment == 15 || example.assignment == 16 {input.options.no_rtti = true}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if example.covered {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Value)
			testing.expect_value(t, value.type, result_type)
			testing.expect_value(t, value.provenance, syntax.Node_Ref{input.node, {1, 0, u64(len(text))}})
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		if !example.status_boolean && example.status_nilable == 0 &&
		   !example.fallback_boolean && !example.fallback_constant && !example.fallback_call &&
		   !example.fallback_enum && example.assignment == 0 {
			messages: [2]diagnostic.Message
			text: [1024]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input.diagnostics = &sink
			value, error = check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.type, result_type)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 3})
				testing.expect_value(t, messages[0].message,
					"'or_else' expects an \"optional ok\" like value, or an n-valued expression where the last value is either a boolean or can be compared against 'nil', got int")
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3expr_or_else_diverging and m3expr_or_else_status_diverging.
@(test)
retained_or_else_diverging_fallback :: proc(t: ^testing.T) {
	for kind in 0..<3 {
		scalar := kind != 0
		for wrapped in ([2]bool{false, true}) {
			f: Retained_Builtin_Test
			if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
			syntax.destroy_tree(&f.tree)
			source.destroy_snapshot(&f.snapshot)
			text := "f() or_else (unreachable())" if wrapped else "f() or_else unreachable()"
			f.snapshot, _ = source.create_snapshot(1, "input", text, context.allocator)
			tokens := [?]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Kw_Or_Else, span = {1, 4, 11}},
				{kind = .Identifier, span = {1, 12, 23}}, {kind = .Open_Paren, span = {1, 23, 24}},
				{kind = .Close_Paren, span = {1, 24, 25}}, {kind = .EOF, span = {1, 25, 25}},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 25}, tokens = {0, 8}},
				{kind = .Or_Else_Expression, parent = 1, span = {1, 0, 25}, tokens = {0, 7}},
				{kind = .Call_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
				{kind = .Operator, parent = 2, span = {1, 4, 11}, tokens = {3, 4}},
				{kind = .Call_Expression, parent = 2, span = {1, 12, 25}, tokens = {4, 7}},
				{kind = .Identifier_Expression, parent = 7, span = {1, 12, 23}, tokens = {4, 5}},
				{kind = .Argument_List, parent = 7, span = {1, 23, 25}, tokens = {5, 7}},
			}
			wrapped_tokens := [?]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Kw_Or_Else, span = {1, 4, 11}},
				{kind = .Open_Paren, span = {1, 12, 13}}, {kind = .Identifier, span = {1, 13, 24}},
				{kind = .Open_Paren, span = {1, 24, 25}}, {kind = .Close_Paren, span = {1, 25, 26}},
				{kind = .Close_Paren, span = {1, 26, 27}}, {kind = .EOF, span = {1, 27, 27}},
			}
			wrapped_nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 27}, tokens = {0, 10}},
				{kind = .Or_Else_Expression, parent = 1, span = {1, 0, 27}, tokens = {0, 9}},
				{kind = .Call_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
				{kind = .Operator, parent = 2, span = {1, 4, 11}, tokens = {3, 4}},
				{kind = .Parenthesized_Expression, parent = 2, span = {1, 12, 27}, tokens = {4, 9}},
				{kind = .Call_Expression, parent = 7, span = {1, 13, 26}, tokens = {5, 8}},
				{kind = .Identifier_Expression, parent = 8, span = {1, 13, 24}, tokens = {5, 6}},
				{kind = .Argument_List, parent = 8, span = {1, 24, 26}, tokens = {6, 8}},
			}
			f.tree, _ = syntax.create_tree(f.snapshot, wrapped_tokens[:] if wrapped else tokens[:],
			                                wrapped_nodes[:] if wrapped else nodes[:], context.allocator)
			universe, _ := artifact_scope(f.artifact, 0, .Universe)
			f.scope, _ = artifact_scope(f.artifact, universe, .Package)
			testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
			integer, _ := retained_typed_basic(f.artifact, .Int)
			boolean, _ := retained_typed_basic(f.artifact, .Bool)
			params, _ := artifact_scope(f.artifact, f.scope, .Block)
			results, _ := artifact_scope(f.artifact, f.scope, .Block)
			if !scalar {testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", integer, {}), Error.None)}
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", integer if kind == 2 else boolean, {}), Error.None)
			procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
			_, add_error := retained_universe_add((^Retained_Checker_Data)(f.checker), "f", .Variable, {mode = .Value, type = procedure})
			testing.expect_value(t, add_error, Error.None)
			report: Uncovered_Report
			messages: [2]diagnostic.Message
			buffer: [1024]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
			input := retained_builtin_test_input(&f)
			if kind == 2 {input.diagnostics = &sink}
			value, error := check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.No_Value if scalar else Addressing_Mode.Value)
			testing.expect_value(t, value.type, Type_ID(0) if scalar else integer)
			testing.expect(t, !value.diverges)
			testing.expect_value(t, value.optional_exit_statement, scalar)
			testing.expect_value(t, sink.message_count, 1 if kind == 2 else 0)
			if scalar && kind != 2 {
				original := wrapped_nodes[:] if wrapped else nodes[:]
				statement_nodes: [12]syntax.Node
				statement_nodes[0] = original[0]
				statement_nodes[1] = {kind = .Expression_Statement, parent = 1, span = original[1].span, tokens = original[1].tokens}
				statement_nodes[2] = {kind = .Expression_List, parent = 2, span = original[1].span, tokens = original[1].tokens}
				for source_node, index in original[1:] {
					statement_nodes[index + 3] = source_node
					statement_nodes[index + 3].parent += 2
				}
				statement_tree, statement_error := syntax.create_tree(f.snapshot, wrapped_tokens[:] if wrapped else tokens[:],
				                                                       statement_nodes[:len(original) + 2], context.allocator)
				if testing.expect_value(t, statement_error, syntax.Error.None) {
					statement_input := retained_builtin_test_input(&f)
					statement_input.tree, statement_input.node = statement_tree, 2
					testing.expect_value(t, check_retained_statement(statement_input, &report), Error.None)
					syntax.destroy_tree(&statement_tree)
				}
			}
			retained_builtin_test_destroy(&f)
		}
	}
}
