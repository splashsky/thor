package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_bare_return_uses_signature_and_defer_context :: proc(t: ^testing.T) {
	for example in ([?]struct {name: string, result, deferred: bool, message: string}{
		{"", false, false, ""},
		{"", true, false, "Expected 1 return values, got 0"},
		{"value", true, false, ""},
		{"", false, true, "'return' cannot be used within a defer statement"},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "return", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [2]syntax.Token{
			{kind = .Kw_Return, span = {1, 0, 6}},
			{kind = .EOF, span = {1, 6, 6}, origin = 1},
		}
		nodes: [5]syntax.Node
		nodes[0] = {kind = .File, span = {1, 0, 6}, tokens = {0, 2}}
		nodes[1] = {kind = .Procedure_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 1}}
		return_id := syntax.Node_ID(3)
		if example.deferred {
			nodes[2] = {kind = .Defer_Statement, parent = 2, span = {1, 0, 6}, tokens = {0, 1}}
			return_id = 4
		}
		nodes[int(return_id) - 1] = {
			kind = .Return_Statement, parent = return_id - 1, span = {1, 0, 6}, tokens = {0, 1},
		}
		nodes[int(return_id)] = {
			kind = .Operator, parent = return_id, span = {1, 0, 6}, tokens = {0, 1},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:int(return_id) + 1], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		scope, _ := artifact_scope(artifact, 0, .Procedure)
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, params, .Block)
		if example.result {
			integer, integer_error := retained_typed_basic(artifact, .Int)
			if !testing.expect_value(t, integer_error, Error.None) {return}
			testing.expect_value(t, retained_proc_add(artifact, params, results, true, example.name, integer, {}), Error.None)
		}
		signature, signature_error := retained_proc_type(artifact, params, results, "")
		if !testing.expect_value(t, signature_error, Error.None) {return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		messages: [2]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = return_id, snapshot = snapshot,
			enclosing_procedure = signature, diagnostics = &sink, scratch = context.allocator,
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), Error.None)
		if example.message == "" {
			testing.expect_value(t, sink.message_count, 0)
		} else if testing.expect_value(t, sink.message_count, 1) {
			expected_span := source.Span{1, 0, 6}
			if example.deferred {expected_span.end = expected_span.start}
			testing.expect_value(t, messages[0].primary, expected_span)
			testing.expect_value(t, messages[0].message, example.message)
			input.diagnostics = nil
			testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
		}
		input.enclosing_procedure = 0
		testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
	}
}

@(test)
retained_single_return_value_checks_signature :: proc(t: ^testing.T) {
	for example in ([?]struct {result: target.Basic_Kind, error: Error, message: string}{
		{.Invalid, .None, "No return values expected"},
		{.Int, .None, ""},
		{.Bool, .Uncovered_Construct, ""},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "return 1", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [3]syntax.Token{
			{kind = .Kw_Return, span = {1, 0, 6}},
			{kind = .Integer, span = {1, 7, 8}, origin = 1},
			{kind = .EOF, span = {1, 8, 8}, origin = 2},
		}
		nodes := [6]syntax.Node{
			{kind = .File, span = {1, 0, 8}, tokens = {0, 3}},
			{kind = .Procedure_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 2}},
			{kind = .Return_Statement, parent = 2, span = {1, 0, 8}, tokens = {0, 2}},
			{kind = .Operator, parent = 3, span = {1, 0, 6}, tokens = {0, 1}},
			{kind = .Expression_List, parent = 3, span = {1, 7, 8}, tokens = {1, 2}},
			{kind = .Literal_Expression, parent = 5, span = {1, 7, 8}, tokens = {1, 2}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		scope, _ := artifact_scope(artifact, 0, .Procedure)
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, params, .Block)
		if example.result != .Invalid {
			result_type, type_error := retained_typed_basic(artifact, example.result)
			if !testing.expect_value(t, type_error, Error.None) {return}
			testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", result_type, {}), Error.None)
		}
		signature, signature_error := retained_proc_type(artifact, params, results, "")
		if !testing.expect_value(t, signature_error, Error.None) {return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		messages: [2]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		digits := [1]u8{1}
		number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 3, snapshot = snapshot,
			description = target.windows_amd64(), enclosing_procedure = signature, diagnostics = &sink,
			number_reader = {user_data = &number, decode = retained_literal_test_operand_number}, scratch = context.allocator,
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), example.error)
		if example.message == "" {
			testing.expect_value(t, sink.message_count, 0)
		} else if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].primary, nodes[5].span)
			testing.expect_value(t, messages[0].message, example.message)
		}
	}
}

@(test)
retained_procedure_block_checks_final_return :: proc(t: ^testing.T) {
	for example in ([?]struct {nested, following: bool, error: Error}{
		{false, false, .None},
		{false, true, .Uncovered_Construct},
		{true, false, .None},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "{;return;}", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [6]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}},
			{kind = .Semicolon, span = {1, 1, 2}, origin = 1},
			{kind = .Kw_Return, span = {1, 2, 8}, origin = 2},
			{kind = .Semicolon, span = {1, 8, 9}, origin = 3},
			{kind = .Close_Brace, span = {1, 9, 10}, origin = 4},
			{kind = .EOF, span = {1, 10, 10}, origin = 5},
		}
		nodes := [8]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 6}},
			{kind = .Procedure_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 5}},
			{kind = .Region, parent = 2, span = {1, 0, 10}, tokens = {0, 5}},
			{kind = .Block_Statement, parent = 3, span = {1, 0, 10}, tokens = {0, 5}},
			{kind = .Empty_Statement, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Return_Statement, parent = 4, span = {1, 2, 8}, tokens = {2, 3}},
			{kind = .Operator, parent = 6, span = {1, 2, 8}, tokens = {2, 3}},
			{kind = .Empty_Statement, parent = 4, span = {1, 8, 9}, tokens = {3, 4}},
		}
		if example.nested {nodes[2].kind = .Block_Statement}
		if example.following {nodes[7].kind = .Expression_Statement}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		scope, _ := artifact_scope(artifact, 0, .Procedure)
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, params, .Block)
		signature, signature_error := retained_proc_type(artifact, params, results, "")
		if !testing.expect_value(t, signature_error, Error.None) {return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 4, snapshot = snapshot,
			enclosing_procedure = signature, scratch = context.allocator,
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), example.error)
		if example.error == .Uncovered_Construct {
			testing.expect_value(t, report.node_first[int(syntax.Kind.Return_Statement)], nodes[5].span)
		} else {
			testing.expect_value(t, report.node_total, u64(0))
		}
	}

	@(test)
	retained_block_checks_nested_and_deferred_returns :: proc(t: ^testing.T) {
		for deferred in ([2]bool{false, true}) {
			snapshot, snapshot_error := source.create_snapshot(1, "input", "return;return", context.allocator)
			if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
			defer source.destroy_snapshot(&snapshot)
			tokens := [4]syntax.Token{
				{kind = .Kw_Return, span = {1, 0, 6}},
				{kind = .Semicolon, span = {1, 6, 7}, origin = 1},
				{kind = .Kw_Return, span = {1, 7, 13}, origin = 2},
				{kind = .EOF, span = {1, 13, 13}, origin = 3},
			}
			nodes := [8]syntax.Node{
				{kind = .File, span = {1, 0, 13}, tokens = {0, 4}},
				{kind = .Procedure_Expression, parent = 1, span = {1, 0, 13}, tokens = {0, 3}},
				{kind = .Block_Statement, parent = 2, span = {1, 0, 13}, tokens = {0, 3}},
				{kind = .Block_Statement, parent = 3, span = {1, 0, 13}, tokens = {0, 3}},
				{kind = .Return_Statement, parent = 4, span = {1, 0, 6}, tokens = {0, 1}},
				{kind = .Operator, parent = 5, span = {1, 0, 6}, tokens = {0, 1}},
				{kind = .Return_Statement, parent = 4, span = {1, 7, 13}, tokens = {2, 3}},
				{kind = .Operator, parent = 7, span = {1, 7, 13}, tokens = {2, 3}},
			}
			if deferred {nodes[2].kind = .Defer_Statement}
			tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
			if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
			defer syntax.destroy_tree(&tree)
			artifact, artifact_error := create_artifact(context.allocator)
			if !testing.expect_value(t, artifact_error, Error.None) {return}
			defer destroy_artifact(&artifact)
			checker, checker_error := create_retained_checker(artifact, context.allocator)
			if !testing.expect_value(t, checker_error, Error.None) {return}
			defer destroy_retained_checker(&checker)
			scope, _ := artifact_scope(artifact, 0, .Procedure)
			params, _ := artifact_scope(artifact, scope, .Block)
			results, _ := artifact_scope(artifact, scope, .Block)
			signature, signature_error := retained_proc_type(artifact, params, results, "")
			if !testing.expect_value(t, signature_error, Error.None) {return}
			messages: [2]diagnostic.Message
			text: [128]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input := Retained_Check_Input{
				checker = checker, tree = tree, scope = scope, node = 4, snapshot = snapshot,
				enclosing_procedure = signature, diagnostics = &sink, scratch = context.allocator,
			}
			report: Uncovered_Report
			testing.expect_value(t, check_retained_statement(input, &report), Error.None)
			if deferred {
				if testing.expect_value(t, sink.message_count, 2) {
					for message, index in messages {
						testing.expect_value(t, message.message, "'return' cannot be used within a defer statement")
						testing.expect_value(t, message.primary, source.Span{1, u64(index * 7), u64(index * 7)})
					}
				}
			} else if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Statements after this 'return' are never executed")
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 6})
			}
			input.diagnostics = nil
			testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
		}
	}
}
