package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_local_variable_checks_initializer_and_binds_name :: proc(t: ^testing.T) {
	for example in ([?]struct {text, name: string}{
		{"x := 1", "x"},
		{"_ := 1", "_"},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [5]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Colon, span = {1, 2, 3}, origin = 1},
			{kind = .Assign, span = {1, 3, 4}, origin = 2},
			{kind = .Integer, span = {1, 5, 6}, origin = 3},
			{kind = .EOF, span = {1, 6, 6}, origin = 4},
		}
		nodes := [8]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 5}},
			{kind = .Local_Declaration, parent = 1, span = {1, 0, 6}, tokens = {0, 4}},
			{kind = .Name_List, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Name, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 2, 3}, tokens = {1, 2}},
			{kind = .Operator, parent = 2, span = {1, 3, 4}, tokens = {2, 3}},
			{kind = .Expression_List, parent = 2, span = {1, 5, 6}, tokens = {3, 4}},
			{kind = .Literal_Expression, parent = 7, span = {1, 5, 6}, tokens = {3, 4}},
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
		notes: [2]string
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
		digits := [1]u8{1}
		number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), diagnostics = &sink,
			number_reader = {user_data = &number, decode = retained_literal_test_operand_number}, scratch = context.allocator,
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), Error.None)
		if example.name == "_" {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary, nodes[1].span)
				testing.expect_value(t, messages[0].message, "No new declarations on the left hand side")
				if testing.expect_value(t, len(messages[0].notes), 1) {
					testing.expect_value(t, messages[0].notes[0], "\tSuggestion: Try changing the declaration (:=) to an assignment (=)")
				}
			}
			input.diagnostics = nil
			testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, sink.message_count, 0)
			symbol, lookup_error := lookup_name(artifact, scope, example.name)
			if testing.expect_value(t, lookup_error, Error.None) {
				info, info_error := symbol_info(artifact, symbol)
				testing.expect_value(t, info_error, Error.None)
				testing.expect_value(t, info.kind, Symbol_Kind.Variable)
				basic, basic_error := retained_basic_info(artifact, info.type)
				testing.expect_value(t, basic_error, Error.None)
				testing.expect_value(t, basic.typed, target.Basic_Kind.Int)
			}
			testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
		}
	}
}

@(test)
retained_local_explicit_type_checks_conversion :: proc(t: ^testing.T) {
	for example in ([?]struct {text, name: string}{
		{"_: bool = 1", "_"},
		{"x: u128 = 1", "x"},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [6]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Colon, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 3, 7}, origin = 2},
			{kind = .Assign, span = {1, 8, 9}, origin = 3},
			{kind = .Integer, span = {1, 10, 11}, origin = 4},
			{kind = .EOF, span = {1, 11, 11}, origin = 5},
		}
		nodes := [9]syntax.Node{
			{kind = .File, span = {1, 0, 11}, tokens = {0, 6}},
			{kind = .Local_Declaration, parent = 1, span = {1, 0, 11}, tokens = {0, 5}},
			{kind = .Name_List, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Name, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 3, 7}, tokens = {2, 3}},
			{kind = .Operator, parent = 2, span = {1, 8, 9}, tokens = {3, 4}},
			{kind = .Expression_List, parent = 2, span = {1, 10, 11}, tokens = {4, 5}},
			{kind = .Literal_Expression, parent = 8, span = {1, 10, 11}, tokens = {4, 5}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Procedure)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
		messages: [2]diagnostic.Message
		notes: [2]string
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
		digits := [1]u8{1}
		number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), diagnostics = &sink,
			number_reader = {user_data = &number, decode = retained_literal_test_operand_number}, scratch = context.allocator,
		}
		report: Uncovered_Report
		error := check_retained_statement(input, &report)
		if example.name == "_" {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "No new declarations on the left hand side")
			}
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, sink.message_count, 0)
			symbol, lookup_error := lookup_name(artifact, scope, example.name)
			if testing.expect_value(t, lookup_error, Error.None) {
				info, info_error := symbol_info(artifact, symbol)
				testing.expect_value(t, info_error, Error.None)
				basic, basic_error := retained_basic_info(artifact, info.type)
				testing.expect_value(t, basic_error, Error.None)
				testing.expect_value(t, basic.typed, target.Basic_Kind.U128)
			}
		}

		@(test)
		retained_local_call_requires_known_result_arity :: proc(t: ^testing.T) {
			snapshot, snapshot_error := source.create_snapshot(1, "input", "x := (size_of(int))", context.allocator)
			if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
			defer source.destroy_snapshot(&snapshot)
			tokens := [10]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}},
				{kind = .Colon, span = {1, 2, 3}, origin = 1},
				{kind = .Assign, span = {1, 3, 4}, origin = 2},
				{kind = .Open_Paren, span = {1, 5, 6}, origin = 3},
				{kind = .Identifier, span = {1, 6, 13}, origin = 4},
				{kind = .Open_Paren, span = {1, 13, 14}, origin = 5},
				{kind = .Identifier, span = {1, 14, 17}, origin = 6},
				{kind = .Close_Paren, span = {1, 17, 18}, origin = 7},
				{kind = .Close_Paren, span = {1, 18, 19}, origin = 8},
				{kind = .EOF, span = {1, 19, 19}, origin = 9},
			}
			nodes := [12]syntax.Node{
				{kind = .File, span = {1, 0, 19}, tokens = {0, 10}},
				{kind = .Local_Declaration, parent = 1, span = {1, 0, 19}, tokens = {0, 9}},
				{kind = .Name_List, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Name, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Operator, parent = 2, span = {1, 2, 3}, tokens = {1, 2}},
				{kind = .Operator, parent = 2, span = {1, 3, 4}, tokens = {2, 3}},
				{kind = .Expression_List, parent = 2, span = {1, 5, 19}, tokens = {3, 9}},
				{kind = .Parenthesized_Expression, parent = 7, span = {1, 5, 19}, tokens = {3, 9}},
				{kind = .Call_Expression, parent = 8, span = {1, 6, 18}, tokens = {4, 8}},
				{kind = .Identifier_Expression, parent = 9, span = {1, 6, 13}, tokens = {4, 5}},
				{kind = .Argument_List, parent = 9, span = {1, 13, 18}, tokens = {5, 8}},
				{kind = .Identifier_Expression, parent = 11, span = {1, 14, 17}, tokens = {6, 7}},
			}
			tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
			if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
			defer syntax.destroy_tree(&tree)
			artifact, artifact_error := create_artifact(context.allocator)
			if !testing.expect_value(t, artifact_error, Error.None) {return}
			defer destroy_artifact(&artifact)
			universe, _ := artifact_scope(artifact, 0, .Universe)
			scope, _ := artifact_scope(artifact, universe, .Procedure)
			checker, checker_error := create_retained_checker(artifact, context.allocator)
			if !testing.expect_value(t, checker_error, Error.None) {return}
			defer destroy_retained_checker(&checker)
			testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
			input := Retained_Check_Input{
				checker = checker, tree = tree, scope = scope, node = 8, snapshot = snapshot,
				description = target.windows_amd64(), scratch = context.allocator,
			}
			report: Uncovered_Report
			operand, error := check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, operand.mode, Addressing_Mode.Constant)
			input.node = 2
			testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
			testing.expect_value(t, report.node_counts[int(syntax.Kind.Parenthesized_Expression)], u64(1))
			_, lookup_error := lookup_name(artifact, scope, "x")
			testing.expect_value(t, lookup_error, Error.Unresolved)
		}
	}
}
