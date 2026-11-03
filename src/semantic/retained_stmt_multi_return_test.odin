package semantic

import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_multiple_return_values_check_result_tuple :: proc(t: ^testing.T) {
	for example in ([?]struct {count: int, named, bool_second: bool, error: Error}{
		{2, false, false, .None},
		{2, true, false, .None},
		{2, false, true, .Uncovered_Construct},
		{3, false, false, .Uncovered_Construct},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "return 1, 1", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [5]syntax.Token{
			{kind = .Kw_Return, span = {1, 0, 6}},
			{kind = .Integer, span = {1, 7, 8}, origin = 1},
			{kind = .Comma, span = {1, 8, 9}, origin = 2},
			{kind = .Integer, span = {1, 10, 11}, origin = 3},
			{kind = .EOF, span = {1, 11, 11}, origin = 4},
		}
		nodes := [7]syntax.Node{
			{kind = .File, span = {1, 0, 11}, tokens = {0, 5}},
			{kind = .Procedure_Expression, parent = 1, span = {1, 0, 11}, tokens = {0, 4}},
			{kind = .Return_Statement, parent = 2, span = {1, 0, 11}, tokens = {0, 4}},
			{kind = .Operator, parent = 3, span = {1, 0, 6}, tokens = {0, 1}},
			{kind = .Expression_List, parent = 3, span = {1, 7, 11}, tokens = {1, 4}},
			{kind = .Literal_Expression, parent = 5, span = {1, 7, 8}, tokens = {1, 2}},
			{kind = .Literal_Expression, parent = 5, span = {1, 10, 11}, tokens = {3, 4}},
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
		for i in 0..<example.count {
			name := ""
			if example.named {name = "first" if i == 0 else "second"}
			result_type := integer
			if example.bool_second && i == 1 {
				result_type, integer_error = retained_typed_basic(artifact, .Bool)
				if !testing.expect_value(t, integer_error, Error.None) {return}
			}
			testing.expect_value(t, retained_proc_add(artifact, params, results, true, name, result_type, {}), Error.None)
		}
		signature, signature_error := retained_proc_type(artifact, params, results, "")
		if !testing.expect_value(t, signature_error, Error.None) {return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		digits := [1]u8{1}
		number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 3, snapshot = snapshot,
			description = target.windows_amd64(), enclosing_procedure = signature,
			number_reader = {user_data = &number, decode = retained_literal_test_operand_number}, scratch = context.allocator,
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), example.error)
	}
}

@(test)
retained_return_unpacks_matching_call_tuple :: proc(t: ^testing.T) {
	for example in ([?]struct {count: int, bool_second: bool, error: Error}{
		{2, false, .None},
		{2, true, .Uncovered_Construct},
		{3, false, .Uncovered_Construct},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "return f()", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [5]syntax.Token{
			{kind = .Kw_Return, span = {1, 0, 6}},
			{kind = .Identifier, span = {1, 7, 8}, origin = 1},
			{kind = .Open_Paren, span = {1, 8, 9}, origin = 2},
			{kind = .Close_Paren, span = {1, 9, 10}, origin = 3},
			{kind = .EOF, span = {1, 10, 10}, origin = 4},
		}
		nodes := [8]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 5}},
			{kind = .Procedure_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 4}},
			{kind = .Return_Statement, parent = 2, span = {1, 0, 10}, tokens = {0, 4}},
			{kind = .Operator, parent = 3, span = {1, 0, 6}, tokens = {0, 1}},
			{kind = .Expression_List, parent = 3, span = {1, 7, 10}, tokens = {1, 4}},
			{kind = .Call_Expression, parent = 5, span = {1, 7, 10}, tokens = {1, 4}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 7, 8}, tokens = {1, 2}},
			{kind = .Argument_List, parent = 6, span = {1, 8, 10}, tokens = {2, 4}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		scope, _ := artifact_scope(artifact, 0, .Procedure)
		integer, integer_error := retained_typed_basic(artifact, .Int)
		if !testing.expect_value(t, integer_error, Error.None) {return}
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, params, .Block)
		for i in 0..<2 {
			name := "first" if i == 0 else "second"
			testing.expect_value(t, retained_proc_add(artifact, params, results, true, name, integer, {}), Error.None)
		}
		callee_type, callee_error := retained_proc_type(artifact, params, results, "contextless")
		if !testing.expect_value(t, callee_error, Error.None) {return}
		callee, symbol_error := artifact_symbol(artifact, "f", scope, .Variable, callee_type, false, {})
		if !testing.expect_value(t, symbol_error, Error.None) {return}
		params, _ = artifact_scope(artifact, scope, .Block)
		results, _ = artifact_scope(artifact, params, .Block)
		for i in 0..<example.count {
			result_type := integer
			if example.bool_second && i == 1 {
				result_type, integer_error = retained_typed_basic(artifact, .Bool)
				if !testing.expect_value(t, integer_error, Error.None) {return}
			}
			testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", result_type, {}), Error.None)
		}
		signature, signature_error := retained_proc_type(artifact, params, results, "contextless")
		if !testing.expect_value(t, signature_error, Error.None) {return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		testing.expect_value(t, retained_register_lexical_operand(checker, callee, .Value), Error.None)
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 3, snapshot = snapshot,
			description = target.windows_amd64(), enclosing_procedure = signature, scratch = context.allocator,
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), example.error)
	}
}
