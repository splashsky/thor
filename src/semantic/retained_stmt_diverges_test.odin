package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3stmt_diverging_return, m3stmt_diverging_unreachable.
@(test)
retained_diverging_statement_records_flow_and_unreachable :: proc(t: ^testing.T) {
	bare_tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
		{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Semicolon, span = {1, 3, 4}},
		{kind = .Identifier, span = {1, 4, 5}}, {kind = .Open_Paren, span = {1, 5, 6}},
		{kind = .Close_Paren, span = {1, 6, 7}}, {kind = .EOF, span = {1, 7, 7}},
	}
	bare_nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 7}, tokens = {0, 8}},
		{kind = .Block_Statement, parent = 1, span = {1, 0, 7}, tokens = {0, 7}},
		{kind = .Expression_Statement, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Expression_List, parent = 3, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Call_Expression, parent = 4, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 5, span = {1, 1, 3}, tokens = {1, 3}},
		{kind = .Expression_Statement, parent = 2, span = {1, 4, 7}, tokens = {4, 7}},
		{kind = .Expression_List, parent = 8, span = {1, 4, 7}, tokens = {4, 7}},
		{kind = .Call_Expression, parent = 9, span = {1, 4, 7}, tokens = {4, 7}},
		{kind = .Identifier_Expression, parent = 10, span = {1, 4, 5}, tokens = {4, 5}},
		{kind = .Argument_List, parent = 10, span = {1, 5, 7}, tokens = {5, 7}},
	}
	wrapped_tokens := [?]syntax.Token{
		{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
		{kind = .Open_Paren, span = {1, 2, 3}}, {kind = .Close_Paren, span = {1, 3, 4}},
		{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Semicolon, span = {1, 5, 6}},
		{kind = .Open_Paren, span = {1, 6, 7}}, {kind = .Identifier, span = {1, 7, 8}},
		{kind = .Open_Paren, span = {1, 8, 9}}, {kind = .Close_Paren, span = {1, 9, 10}},
		{kind = .Close_Paren, span = {1, 10, 11}}, {kind = .EOF, span = {1, 11, 11}},
	}
	wrapped_nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 12}},
		{kind = .Block_Statement, parent = 1, span = {1, 0, 11}, tokens = {0, 11}},
		{kind = .Expression_Statement, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
		{kind = .Expression_List, parent = 3, span = {1, 0, 5}, tokens = {0, 5}},
		{kind = .Parenthesized_Expression, parent = 4, span = {1, 0, 5}, tokens = {0, 5}},
		{kind = .Call_Expression, parent = 5, span = {1, 1, 4}, tokens = {1, 4}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Argument_List, parent = 6, span = {1, 2, 4}, tokens = {2, 4}},
		{kind = .Expression_Statement, parent = 2, span = {1, 6, 11}, tokens = {6, 11}},
		{kind = .Expression_List, parent = 9, span = {1, 6, 11}, tokens = {6, 11}},
		{kind = .Parenthesized_Expression, parent = 10, span = {1, 6, 11}, tokens = {6, 11}},
		{kind = .Call_Expression, parent = 11, span = {1, 7, 10}, tokens = {7, 10}},
		{kind = .Identifier_Expression, parent = 12, span = {1, 7, 8}, tokens = {7, 8}},
		{kind = .Argument_List, parent = 12, span = {1, 8, 10}, tokens = {8, 10}},
	}
	for wrapped in ([?]bool{false, true}) {
		for diverging in ([?]bool{false, true}) {
			text := "(f());(f())" if wrapped else "f();f()"
			tokens := wrapped_tokens[:] if wrapped else bare_tokens[:]
			nodes := wrapped_nodes[:] if wrapped else bare_nodes[:]
			snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
			if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
			defer source.destroy_snapshot(&snapshot)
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
			scope, _ := artifact_scope(artifact, universe, .Package)
			params, _ := artifact_scope(artifact, scope, .Block)
			results, _ := artifact_scope(artifact, scope, .Block)
			testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
			procedure, procedure_error := retained_proc_type(artifact, params, results, "contextless", diverging = diverging)
			if !testing.expect_value(t, procedure_error, Error.None) {return}
			_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "f", .Variable, {mode = .Value, type = procedure})
			if !testing.expect_value(t, add_error, Error.None) {return}
			flow := Retained_Control_Flow_Data{}
			flow.statements = make([dynamic]Retained_Control_Flow_Statement, 0, 0, context.allocator)
			flow.break_targets = make([dynamic]syntax.Node_ID, 0, 0, context.allocator)
			defer delete(flow.statements)
			defer delete(flow.break_targets)
			messages: [2]diagnostic.Message
			message_text: [256]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = message_text[:]}
			input := Retained_Check_Input{
				checker = checker, tree = tree, snapshot = snapshot, scope = scope, node = 2,
				description = target.windows_amd64(), scratch = context.allocator,
				diagnostics = &sink, control_flow = Retained_Control_Flow(&flow),
			}
			report: Uncovered_Report
			error := check_retained_statement(input, &report)
			if !diverging {
				testing.expect_value(t, error, Error.None)
				testing.expect_value(t, sink.message_count, 0)
				testing.expect_value(t, len(flow.statements), 2)
				flow.complete = true
				input.node = 3
				terminates, termination_error := retained_statement_terminates(input, &report)
				testing.expect_value(t, termination_error, Error.None)
				testing.expect(t, !terminates)
				flow.complete = false
				input.diagnostics = nil
				testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
				continue
			}
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, sink.message_count, 1)
			if sink.message_count == 1 {
				testing.expect_value(t, messages[0].message, "Statements after a diverging procedure call are never executed")
				testing.expect_value(t, messages[0].primary, nodes[2].span)
			}
			testing.expect_value(t, len(flow.statements), 2)
			if len(flow.statements) != 2 {return}
			flow.complete = true
			input.node = 3
			terminates, termination_error := retained_statement_terminates(input, &report)
			testing.expect_value(t, termination_error, Error.None)
			testing.expect(t, terminates)
			flow.complete = false
			input.diagnostics = nil
			testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
			if wrapped {continue}
			defer_tokens := [?]syntax.Token{
				{kind = .Kw_Defer, span = {1, 0, 5}}, {kind = .Identifier, span = {1, 6, 7}},
				{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
				{kind = .Semicolon, span = {1, 9, 10}}, {kind = .Identifier, span = {1, 10, 11}},
				{kind = .Open_Paren, span = {1, 11, 12}}, {kind = .Close_Paren, span = {1, 12, 13}},
				{kind = .EOF, span = {1, 13, 13}},
			}
			defer_nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 13}, tokens = {0, 9}},
				{kind = .Block_Statement, parent = 1, span = {1, 0, 13}, tokens = {0, 8}},
				{kind = .Defer_Statement, parent = 2, span = {1, 0, 9}, tokens = {0, 4}},
				{kind = .Operator, parent = 3, span = {1, 0, 5}, tokens = {0, 1}},
				{kind = .Expression_Statement, parent = 3, span = {1, 6, 9}, tokens = {1, 4}},
				{kind = .Expression_List, parent = 5, span = {1, 6, 9}, tokens = {1, 4}},
				{kind = .Call_Expression, parent = 6, span = {1, 6, 9}, tokens = {1, 4}},
				{kind = .Identifier_Expression, parent = 7, span = {1, 6, 7}, tokens = {1, 2}},
				{kind = .Argument_List, parent = 7, span = {1, 7, 9}, tokens = {2, 4}},
				{kind = .Expression_Statement, parent = 2, span = {1, 10, 13}, tokens = {5, 8}},
				{kind = .Expression_List, parent = 10, span = {1, 10, 13}, tokens = {5, 8}},
				{kind = .Call_Expression, parent = 11, span = {1, 10, 13}, tokens = {5, 8}},
				{kind = .Identifier_Expression, parent = 12, span = {1, 10, 11}, tokens = {5, 6}},
				{kind = .Argument_List, parent = 12, span = {1, 11, 13}, tokens = {6, 8}},
			}
			defer_snapshot, defer_snapshot_error := source.create_snapshot(1, "input", "defer f();f()", context.allocator)
			if !testing.expect_value(t, defer_snapshot_error, source.Error.None) {return}
			defer source.destroy_snapshot(&defer_snapshot)
			defer_tree, defer_tree_error := syntax.create_tree(defer_snapshot, defer_tokens[:], defer_nodes[:], context.allocator)
			if !testing.expect_value(t, defer_tree_error, syntax.Error.None) {return}
			defer syntax.destroy_tree(&defer_tree)
			clear(&flow.statements)
			sink = Retained_Diagnostic_Sink{messages = messages[:], text = message_text[:]}
			input.tree, input.snapshot, input.node, input.diagnostics = defer_tree, defer_snapshot, 2, &sink
			testing.expect_value(t, check_retained_statement(input, &report), Error.None)
			testing.expect_value(t, sink.message_count, 0)
			flow.complete = true
			input.node = 3
			defer_terminates, defer_error := retained_statement_terminates(input, &report)
			testing.expect_value(t, defer_error, Error.None)
			testing.expect(t, !defer_terminates)
		}
	}
}
