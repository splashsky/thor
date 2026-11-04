package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3stmt_optional_branch_valid.
@(test)
retained_optional_branch_checks_lexical_target :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: syntax.Kind, continuation, case_value: bool, message: string}{
		{.Block_Statement, false, false, ""},
		{.Block_Statement, true, false, ""},
		{.Switch_Body, false, false, ""},
		{.Switch_Body, true, false, "'or_continue' only allowed in non-inline loops"},
		{.Switch_Body, false, true, "'or_break' only allowed in non-inline loops or 'switch' statements"},
		{.Condition, false, false, "'or_break' only allowed in non-inline loops or 'switch' statements"},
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
		nodes: [12]syntax.Node
		nodes[0] = {kind = .File, span = {1, 0, end}, tokens = {0, 3}}
		nodes[1] = {kind = .Procedure_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 2}}
		control := syntax.Kind.For_Statement
		if example.kind == .Switch_Body {control = .Switch_Statement}
		nodes[2] = {kind = control, parent = 2, span = {1, 0, end}, tokens = {0, 2}}
		nodes[3] = {kind = example.kind, parent = 3, span = {1, 0, end}, tokens = {0, 2}}
		parent := syntax.Node_ID(4)
		count := 4
		if example.kind == .Switch_Body {
			nodes[4] = {kind = .Case_Clause, parent = 4, span = {1, 0, end}, tokens = {0, 2}}
			nodes[5] = {kind = .Case_Body, parent = 5, span = {1, 0, end}, tokens = {0, 2}}
			parent, count = 6, 6
			if example.case_value {parent, count = 5, 5}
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
		messages: [1]diagnostic.Message
		buffer: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = statement, snapshot = snapshot,
			enclosing_procedure = signature, diagnostics = &sink, scratch = context.allocator,
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), Error.None)
		if example.message == "" {
			testing.expect_value(t, sink.message_count, 0)
			input.diagnostics = nil
			testing.expect_value(t, check_retained_statement(input, &report), Error.None)
		} else if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].primary, source.Span{1, 2, 2})
		}
	}
}
