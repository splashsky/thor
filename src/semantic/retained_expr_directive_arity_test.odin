package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_directive_arity and m3expr_assert_arity.
@(test)
retained_directive_arity_precedes_argument_checking :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "#defined() #config((x)) #assert()", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 8}, origin = 1},
		{kind = .Open_Paren, span = {1, 8, 9}, origin = 2}, {kind = .Close_Paren, span = {1, 9, 10}, origin = 3},
		{kind = .Hash, span = {1, 11, 12}, origin = 4}, {kind = .Identifier, span = {1, 12, 18}, origin = 5},
		{kind = .Open_Paren, span = {1, 18, 19}, origin = 6}, {kind = .Open_Paren, span = {1, 19, 20}, origin = 7},
		{kind = .Identifier, span = {1, 20, 21}, origin = 8}, {kind = .Close_Paren, span = {1, 21, 22}, origin = 9},
		{kind = .Close_Paren, span = {1, 22, 23}, origin = 10},
		{kind = .Hash, span = {1, 24, 25}, origin = 11}, {kind = .Identifier, span = {1, 25, 31}, origin = 12},
		{kind = .Open_Paren, span = {1, 31, 32}, origin = 13}, {kind = .Close_Paren, span = {1, 32, 33}, origin = 14},
		{kind = .EOF, span = {1, 33, 33}, origin = 15},
	}

	// Reference: m3expr_assert_arity_operand.
	@(test)
	retained_assert_arity_checks_first_argument :: proc(t: ^testing.T) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "#assert(size_of(&x), true, true)", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 7}, origin = 1},
			{kind = .Open_Paren, span = {1, 7, 8}, origin = 2}, {kind = .Identifier, span = {1, 8, 15}, origin = 3},
			{kind = .Open_Paren, span = {1, 15, 16}, origin = 4}, {kind = .And, span = {1, 16, 17}, origin = 5},
			{kind = .Identifier, span = {1, 17, 18}, origin = 6}, {kind = .Close_Paren, span = {1, 18, 19}, origin = 7},
			{kind = .Comma, span = {1, 19, 20}, origin = 8}, {kind = .Identifier, span = {1, 21, 25}, origin = 9},
			{kind = .Comma, span = {1, 25, 26}, origin = 10}, {kind = .Identifier, span = {1, 27, 31}, origin = 11},
			{kind = .Close_Paren, span = {1, 31, 32}, origin = 12}, {kind = .EOF, span = {1, 32, 32}, origin = 13},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 32}, tokens = {0, 14}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 32}, tokens = {0, 13}},
			{kind = .Basic_Directive, parent = 2, span = {1, 0, 7}, tokens = {0, 2}},
			{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Name, parent = 3, span = {1, 1, 7}, tokens = {1, 2}},
			{kind = .Argument_List, parent = 2, span = {1, 7, 32}, tokens = {2, 13}},
			{kind = .Call_Expression, parent = 6, span = {1, 8, 19}, tokens = {3, 8}},
			{kind = .Identifier_Expression, parent = 7, span = {1, 8, 15}, tokens = {3, 4}},
			{kind = .Argument_List, parent = 7, span = {1, 15, 19}, tokens = {4, 8}},
			{kind = .Unary_Expression, parent = 9, span = {1, 16, 18}, tokens = {5, 7}},
			{kind = .Operator, parent = 10, span = {1, 16, 17}, tokens = {5, 6}},
			{kind = .Identifier_Expression, parent = 10, span = {1, 17, 18}, tokens = {6, 7}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 21, 25}, tokens = {9, 10}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 27, 31}, tokens = {11, 12}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		integer, _ := retained_typed_basic(artifact, .Int)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
		messages: [2]diagnostic.Message
		notes: [1]string
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = universe, node = 2, snapshot = snapshot,
			description = description, diagnostics = &sink, scratch = context.allocator,
		}
		report: Uncovered_Report
		operand, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 2) {
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Warning)
			testing.expect_value(t, messages[0].primary, source.Span{1, 16, 18})
			testing.expect_value(t, messages[1].message, "'#assert' expects either 1 or 2 arguments, got 3")
			testing.expect_value(t, messages[1].primary, source.Span{1, 0, 32})
		}
		empty_scope, _ := artifact_scope(artifact, 0, .Package)
		input.scope = empty_scope
		sink.message_count, sink.note_count, sink.text_count = 0, 0, 0
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		testing.expect_value(t, sink.message_count, 0)
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 33}, tokens = {0, 16}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 4}},
		{kind = .Basic_Directive, parent = 2, span = {1, 0, 8}, tokens = {0, 2}},
		{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 3, span = {1, 1, 8}, tokens = {1, 2}},
		{kind = .Argument_List, parent = 2, span = {1, 8, 10}, tokens = {2, 4}},
		{kind = .Call_Expression, parent = 1, span = {1, 11, 23}, tokens = {4, 11}},
		{kind = .Basic_Directive, parent = 7, span = {1, 11, 18}, tokens = {4, 6}},
		{kind = .Operator, parent = 8, span = {1, 11, 12}, tokens = {4, 5}},
		{kind = .Name, parent = 8, span = {1, 12, 18}, tokens = {5, 6}},
		{kind = .Argument_List, parent = 7, span = {1, 18, 23}, tokens = {6, 11}},
		{kind = .Parenthesized_Expression, parent = 11, span = {1, 19, 22}, tokens = {7, 10}},
		{kind = .Identifier_Expression, parent = 12, span = {1, 20, 21}, tokens = {8, 9}},
		{kind = .Call_Expression, parent = 1, span = {1, 24, 33}, tokens = {11, 15}},
		{kind = .Basic_Directive, parent = 14, span = {1, 24, 31}, tokens = {11, 13}},
		{kind = .Operator, parent = 15, span = {1, 24, 25}, tokens = {11, 12}},
		{kind = .Name, parent = 15, span = {1, 25, 31}, tokens = {12, 13}},
		{kind = .Argument_List, parent = 14, span = {1, 31, 33}, tokens = {13, 15}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Package)
	messages: [3]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = snapshot,
		diagnostics = &sink, scratch = context.allocator,
	}
	report: Uncovered_Report
	for node in ([3]syntax.Node_ID{2, 7, 14}) {
		input.node = node
		result, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	}
	if testing.expect_value(t, sink.message_count, 3) {
		testing.expect_value(t, messages[0].message, "'#defined' expects 1 argument, got 0")
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 10})
		testing.expect_value(t, messages[1].message, "'#config' expects 2 arguments, got 1")
		testing.expect_value(t, messages[1].primary, source.Span{1, 11, 23})
		testing.expect_value(t, messages[2].message, "'#assert' expects either 1 or 2 arguments, got 0")
		testing.expect_value(t, messages[2].primary, source.Span{1, 24, 33})
	}
	input.node, input.diagnostics = 2, nil
	_, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
