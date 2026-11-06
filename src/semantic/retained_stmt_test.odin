package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_block_checks_nested_scopes_and_empty_statements :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "{;{}}", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [6]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}},
		{kind = .Semicolon, span = {1, 1, 2}, origin = 1},
		{kind = .Open_Brace, span = {1, 2, 3}, origin = 2},
		{kind = .Close_Brace, span = {1, 3, 4}, origin = 3},
		{kind = .Close_Brace, span = {1, 4, 5}, origin = 4},
		{kind = .EOF, span = {1, 5, 5}, origin = 5},
	}
	nodes := [4]syntax.Node{
		{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
		{kind = .Block_Statement, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
		{kind = .Empty_Statement, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Block_Statement, parent = 2, span = {1, 2, 4}, tokens = {2, 4}},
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
	input := Retained_Check_Input{checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot, description = target.windows_amd64(), scratch = context.allocator}
	report: Uncovered_Report
	testing.expect_value(t, check_retained_statement(input, &report), Error.None)
	testing.expect_value(t, report.node_total, u64(0))
	data := (^Artifact_Data)(artifact)
	if testing.expect_value(t, len(data.scopes), 3) {
		testing.expect_value(t, data.scopes[1].parent, scope)
		testing.expect_value(t, data.scopes[2].parent, Scope_ID(2))
		testing.expect_value(t, data.scopes[1].kind, Scope_Kind.Block)
		testing.expect_value(t, data.scopes[2].kind, Scope_Kind.Block)
	}
}

@(test)
retained_block_reports_uncovered_children :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "{;return}", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [5]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}},
		{kind = .Semicolon, span = {1, 1, 2}, origin = 1},
		{kind = .Kw_Return, span = {1, 2, 8}, origin = 2},
		{kind = .Close_Brace, span = {1, 8, 9}, origin = 3},
		{kind = .EOF, span = {1, 9, 9}, origin = 4},
	}
	nodes := [4]syntax.Node{
		{kind = .File, span = {1, 0, 9}, tokens = {0, 5}},
		{kind = .Block_Statement, parent = 1, span = {1, 0, 9}, tokens = {0, 4}},
		{kind = .Empty_Statement, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Return_Statement, parent = 2, span = {1, 2, 8}, tokens = {2, 3}},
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
	input := Retained_Check_Input{checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot, description = target.windows_amd64(), scratch = context.allocator}
	report: Uncovered_Report
	testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Return_Statement)], u64(1))
	testing.expect_value(t, report.node_first[int(syntax.Kind.Return_Statement)], nodes[3].span)
}

@(test)
retained_expression_statement_reports_unused_value :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "{;(1)}", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [7]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}},
		{kind = .Semicolon, span = {1, 1, 2}, origin = 1},
		{kind = .Open_Paren, span = {1, 2, 3}, origin = 2},
		{kind = .Integer, span = {1, 3, 4}, origin = 3},
		{kind = .Close_Paren, span = {1, 4, 5}, origin = 4},
		{kind = .Close_Brace, span = {1, 5, 6}, origin = 5},
		{kind = .EOF, span = {1, 6, 6}, origin = 6},
	}
	nodes := [7]syntax.Node{
		{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
		{kind = .Block_Statement, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
		{kind = .Empty_Statement, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Expression_Statement, parent = 2, span = {1, 2, 5}, tokens = {2, 5}},
		{kind = .Expression_List, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
		{kind = .Parenthesized_Expression, parent = 5, span = {1, 2, 5}, tokens = {2, 5}},
		{kind = .Literal_Expression, parent = 6, span = {1, 3, 4}, tokens = {3, 4}},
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
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	digits := [1]u8{1}
	number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot, description = target.windows_amd64(),
		diagnostics = &sink, number_reader = {user_data = &number, decode = retained_literal_test_operand_number},
		scratch = context.allocator,
	}
	report: Uncovered_Report
	testing.expect_value(t, check_retained_statement(input, &report), Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[0].primary, nodes[3].span)
		testing.expect_value(t, messages[0].message, "Expression is not used: '(1)'")
	}
	input.node, input.diagnostics = 4, nil
	testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Expression_Statement)], u64(1))
}

@(test)
retained_expression_statement_reports_type_identity :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "byte", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [2]syntax.Token{
		{kind = .Identifier, span = {1, 0, 4}},
		{kind = .EOF, span = {1, 4, 4}, origin = 1},
	}
	nodes := [4]syntax.Node{
		{kind = .File, span = {1, 0, 4}, tokens = {0, 2}},
		{kind = .Expression_Statement, parent = 1, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Expression_List, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Identifier_Expression, parent = 3, span = {1, 0, 4}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
	scope, _ := artifact_scope(artifact, universe, .Procedure)
	messages: [1]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot, description = target.windows_amd64(),
		diagnostics = &sink, scratch = context.allocator,
	}
	report: Uncovered_Report
	testing.expect_value(t, check_retained_statement(input, &report), Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, nodes[1].span)
		testing.expect_value(t, messages[0].message, "'u8' is not an expression but a type and cannot be used as a statement")
	}
}

@(test)
retained_expression_statement_preserves_child_error :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "_", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [2]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}},
		{kind = .EOF, span = {1, 1, 1}, origin = 1},
	}
	nodes := [4]syntax.Node{
		{kind = .File, span = {1, 0, 1}, tokens = {0, 2}},
		{kind = .Expression_Statement, parent = 1, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Expression_List, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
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
	data := (^Retained_Checker_Data)(checker)
	data.program_obligations = make([dynamic]Retained_Program_Obligation, 0, 0, context.allocator)
	data.program_obligations_enabled = true
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot, description = target.windows_amd64(),
		diagnostics = &sink, scratch = context.allocator,
	}
	report: Uncovered_Report
	testing.expect_value(t, check_retained_statement(input, &report), Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, nodes[3].span)
		testing.expect_value(t, messages[0].message, "'_' cannot be used as a value")
	}
	if testing.expect_value(t, len(data.program_obligations), 1) {
		testing.expect_value(t, data.program_obligations[0].kind, "Invalid_Expression_Statement")
		testing.expect_value(t, data.program_obligations[0].span, nodes[3].span)
	}
}
