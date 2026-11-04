package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3stmt_optional_branch_defer.
@(test)
retained_optional_branch_defer_preserves_target_boundaries :: proc(t: ^testing.T) {
	for example in ([?]struct {outer_loop, block, inner_loop, continuation, target: bool}{
		{false, false, false, false, false},
		{false, false, false, true, false},
		{true, false, false, false, true},
		{true, true, false, false, false},
		{false, true, true, false, true},
		{true, true, true, false, true},
		{false, true, true, true, true},
	}) {
		text := "b or_break"
		if example.continuation {text = "b or_continue"}
		end := u64(len(text))
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [3]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Kw_Or_Break, span = {1, 2, end}, origin = 1},
			{kind = .EOF, span = {1, end, end}, origin = 2},
		}
		if example.continuation {tokens[1].kind = .Kw_Or_Continue}
		nodes: [16]syntax.Node
		nodes[0] = {kind = .File, span = {1, 0, end}, tokens = {0, 3}}
		nodes[1] = {kind = .Procedure_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 2}}
		parent := syntax.Node_ID(2)
		count := 2
		expected_loop := syntax.Node_ID(0)
		if example.outer_loop {
			expected_loop = syntax.Node_ID(count + 1)
			nodes[count] = {kind = .For_Statement, parent = parent, span = {1, 0, end}, tokens = {0, 2}}
			count += 1
			parent += 1
			nodes[count] = {kind = .Block_Statement, parent = parent, span = {1, 0, end}, tokens = {0, 2}}
			count += 1
			parent += 1
		}
		nodes[count] = {kind = .Defer_Statement, parent = parent, span = {1, 0, end}, tokens = {0, 2}}
		count += 1
		parent += 1
		if example.block {
			nodes[count] = {kind = .Block_Statement, parent = parent, span = {1, 0, end}, tokens = {0, 2}}
			count += 1
			parent += 1
		}
		if example.inner_loop {
			expected_loop = syntax.Node_ID(count + 1)
			nodes[count] = {kind = .For_Statement, parent = parent, span = {1, 0, end}, tokens = {0, 2}}
			count += 1
			parent += 1
			nodes[count] = {kind = .Block_Statement, parent = parent, span = {1, 0, end}, tokens = {0, 2}}
			count += 1
			parent += 1
		}
		statement := syntax.Node_ID(count + 1)
		nodes[count] = {kind = .Expression_Statement, parent = parent, span = {1, 0, end}, tokens = {0, 2}}
		nodes[count + 1] = {kind = .Expression_List, parent = statement, span = {1, 0, end}, tokens = {0, 2}}
		nodes[count + 2] = {kind = .Or_Branch_Expression, parent = statement + 1, span = {1, 0, end}, tokens = {0, 2}}
		nodes[count + 3] = {kind = .Identifier_Expression, parent = statement + 2, span = {1, 0, 1}, tokens = {0, 1}}
		nodes[count + 4] = {kind = .Operator, parent = statement + 2, span = {1, 2, end}, tokens = {1, 2}}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:count + 5], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Procedure)
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, scope, .Block)
		signature, signature_error := retained_proc_type(artifact, params, results, "")
		if !testing.expect_value(t, signature_error, Error.None) ||
		   !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
		boolean, _ := retained_typed_basic(artifact, .Bool)
		_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "b", .Variable, {mode = .Variable, type = boolean})
		if !testing.expect_value(t, add_error, Error.None) {return}
		messages: [2]diagnostic.Message
		buffer: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		breaks := make([dynamic]syntax.Node_ID, 0, 0, context.allocator)
		statements := make([dynamic]Retained_Control_Flow_Statement, 0, 0, context.allocator)
		flow := Retained_Control_Flow_Data{break_targets = breaks, statements = statements}
		defer delete(flow.break_targets)
		defer delete(flow.statements)
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = statement, snapshot = snapshot,
			enclosing_procedure = signature, diagnostics = &sink, scratch = context.allocator,
			control_flow = Retained_Control_Flow(&flow),
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), Error.None)
		termination_break := (example.outer_loop || example.inner_loop) && !example.continuation
		testing.expect_value(t, len(flow.break_targets), 1 if termination_break else 0)
		if len(flow.break_targets) == 1 {testing.expect_value(t, flow.break_targets[0], expected_loop)}
		if !testing.expect_value(t, sink.message_count, 1 if example.target else 2) {return}
		message := "'or_break' cannot be used within a 'defer'"
		if example.continuation {message = "'or_continue' cannot be used within a 'defer'"}
		testing.expect_value(t, messages[0].message, message)
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, end})
		if !example.target {
			message = "'or_break' only allowed in non-inline loops or 'switch' statements"
			if example.continuation {message = "'or_continue' only allowed in non-inline loops"}
			testing.expect_value(t, messages[1].message, message)
			testing.expect_value(t, messages[1].primary, source.Span{1, 2, 2})
		}
		input.diagnostics = nil
		testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
	}
}
