package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_assignment_unpacks_call_tuple :: proc(t: ^testing.T) {
	for example in ([?]struct {count: int, nonblank, wrong_type: bool, error: Error}{
		{2, false, false, .None},
		{3, false, false, .Uncovered_Construct},
		{2, true, false, .None},
		{3, true, false, .Uncovered_Construct},
		{2, true, true, .Uncovered_Construct},
	}) {
		text := "x, _ = f()" if example.nonblank else "_, _ = f()"
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [8]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Comma, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 3, 4}, origin = 2},
			{kind = .Assign, span = {1, 5, 6}, origin = 3},
			{kind = .Identifier, span = {1, 7, 8}, origin = 4},
			{kind = .Open_Paren, span = {1, 8, 9}, origin = 5},
			{kind = .Close_Paren, span = {1, 9, 10}, origin = 6},
			{kind = .EOF, span = {1, 10, 10}, origin = 7},
		}

		@(test)
		retained_blank_scalar_assignments_preserve_rhs_diagnostics :: proc(t: ^testing.T) {
			text := "_, _ = _, _"
			snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
			if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
			defer source.destroy_snapshot(&snapshot)
			tokens := [8]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}},
				{kind = .Comma, span = {1, 1, 2}, origin = 1},
				{kind = .Identifier, span = {1, 3, 4}, origin = 2},
				{kind = .Assign, span = {1, 5, 6}, origin = 3},
				{kind = .Identifier, span = {1, 7, 8}, origin = 4},
				{kind = .Comma, span = {1, 8, 9}, origin = 5},
				{kind = .Identifier, span = {1, 10, 11}, origin = 6},
				{kind = .EOF, span = {1, 11, 11}, origin = 7},
			}
			nodes := [9]syntax.Node{
				{kind = .File, span = {1, 0, 11}, tokens = {0, 8}},
				{kind = .Assignment_Statement, parent = 1, span = {1, 0, 11}, tokens = {0, 7}},
				{kind = .Expression_List, parent = 2, span = {1, 0, 4}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 3, 4}, tokens = {2, 3}},
				{kind = .Operator, parent = 2, span = {1, 5, 6}, tokens = {3, 4}},
				{kind = .Expression_List, parent = 2, span = {1, 7, 11}, tokens = {4, 7}},
				{kind = .Identifier_Expression, parent = 7, span = {1, 7, 8}, tokens = {4, 5}},
				{kind = .Identifier_Expression, parent = 7, span = {1, 10, 11}, tokens = {6, 7}},
			}
			tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
			if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
			defer syntax.destroy_tree(&tree)
			artifact, artifact_error := create_artifact(context.allocator)
			if !testing.expect_value(t, artifact_error, Error.None) {return}
			defer destroy_artifact(&artifact)
			scope, _ := artifact_scope(artifact, 0, .Procedure)
			checker, checker_error := create_retained_checker(artifact, context.allocator)
			if !testing.expect_value(t, checker_error, Error.None) {return}
			defer destroy_retained_checker(&checker)
			messages: [2]diagnostic.Message
			buffer: [128]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
			input := Retained_Check_Input{
				checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
				description = target.windows_amd64(), diagnostics = &sink, scratch = context.allocator,
			}
			report: Uncovered_Report
			testing.expect_value(t, check_retained_statement(input, &report), Error.None)
			if testing.expect_value(t, sink.message_count, 2) {
				for i in 0..<2 {
					testing.expect_value(t, messages[i].primary, nodes[7 + i].span)
					testing.expect_value(t, messages[i].message, "'_' cannot be used as a value")
				}
			}
		}
		nodes := [10]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 8}},
			{kind = .Assignment_Statement, parent = 1, span = {1, 0, 10}, tokens = {0, 7}},
			{kind = .Expression_List, parent = 2, span = {1, 0, 4}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 3, 4}, tokens = {2, 3}},
			{kind = .Operator, parent = 2, span = {1, 5, 6}, tokens = {3, 4}},
			{kind = .Expression_List, parent = 2, span = {1, 7, 10}, tokens = {4, 7}},
			{kind = .Call_Expression, parent = 7, span = {1, 7, 10}, tokens = {4, 7}},
			{kind = .Identifier_Expression, parent = 8, span = {1, 7, 8}, tokens = {4, 5}},
			{kind = .Argument_List, parent = 8, span = {1, 8, 10}, tokens = {5, 7}},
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
		integer, integer_error := retained_typed_basic(artifact, .Int)
		if !testing.expect_value(t, integer_error, Error.None) {return}
		for _ in 0..<example.count {
			testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", integer, {}), Error.None)
		}
		callee_type, callee_error := retained_proc_type(artifact, params, results, "contextless")
		if !testing.expect_value(t, callee_error, Error.None) {return}
		callee, symbol_error := artifact_symbol(artifact, "f", scope, .Variable, callee_type, false, {})
		if !testing.expect_value(t, symbol_error, Error.None) {return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		testing.expect_value(t, retained_register_lexical_operand(checker, callee, .Value), Error.None)
		if example.nonblank {
			local_type := integer
			if example.wrong_type {
				local_type, integer_error = retained_typed_basic(artifact, .F64)
				if !testing.expect_value(t, integer_error, Error.None) {return}
			}
			local, local_error := artifact_symbol(artifact, "x", scope, .Variable, local_type, false, {})
			if !testing.expect_value(t, local_error, Error.None) {return}
			testing.expect_value(t, retained_register_lexical_operand(checker, local, .Variable), Error.None)
		}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), example.error)
	}
}
