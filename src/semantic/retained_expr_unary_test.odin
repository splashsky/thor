package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "core:testing"

@(private="package")
retained_unary_test_text :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Text_Result, bool, Error) {
	if token.kind != .String || len(output) < 3 {return {}, false, .Invalid_Value}
	copy(output, "abc")
	return literal.Text_Result{byte_count = 3}, true, .None
}

@(test)
retained_unary_constants_and_reference_diagnostics :: proc(t: ^testing.T) {
	for example in ([?]struct {
		text: string,
		operator, literal: type_of((syntax.Token{}).kind),
		value, message: string,
	}{
		{"-1", .Subtract, .Integer, "-1", ""},
		{"+1", .Add, .Integer, "1", ""},
		{"~1", .Xor, .Integer, "", "Bitwise not cannot be applied to untyped constants '~1'"},
		{"!1", .Not, .Integer, "", "Operator '!' is only allowed on boolean expressions"},
		{"-\"abc\"", .Subtract, .String, "", "Operator '-' is not allowed with '\"abc\"'"},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		size := u64(len(example.text))
		tokens := [3]syntax.Token{
			{kind = example.operator, span = {1, 0, 1}},
			{kind = example.literal, span = {1, 1, size}, origin = 1},
			{kind = .EOF, span = {1, size, size}, origin = 2},
		}
		nodes := [4]syntax.Node{
			{kind = .File, span = {1, 0, size}, tokens = {0, 3}},
			{kind = .Unary_Expression, parent = 1, span = {1, 0, size}, tokens = {0, 2}},
			{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Literal_Expression, parent = 2, span = {1, 1, size}, tokens = {1, 2}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		scope, _ := artifact_scope(artifact, 0, .Package)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		digits := [?]u8{1}
		number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
		messages: [1]diagnostic.Message
		notes: [3]string
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			diagnostics = &sink, number_reader = {user_data = &number, decode = retained_literal_test_operand_number},
			text_reader = {decode = retained_unary_test_text}, scratch = context.allocator,
		}
		report: Uncovered_Report
		operand, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, report.node_total, u64(0))
		if example.message == "" {
			testing.expect_value(t, operand.mode, Addressing_Mode.Constant)
			testing.expect_value(t, sink.message_count, 0)
			value := (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value
			testing.expect_value(t, value.components[0].text, example.value)
		} else {
			testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
			if !testing.expect_value(t, sink.message_count, 1) {return}
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 0})
			if example.operator == .Not {
				testing.expect_value(t, len(messages[0].notes), 3)
				testing.expect_value(t, messages[0].notes[0], "\tSuggestion: Did you mean to do one of the following?")
				testing.expect_value(t, messages[0].notes[1], "\t\t'1 == 0'?")
				testing.expect_value(t, messages[0].notes[2], "\t\tUse of the bitwise not operator '~'?")
			}
		}

	}
}

@(test)
retained_unary_diagnostic_normalizes_parentheses :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "( \"abc\" )", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [4]syntax.Token{
		{kind = .Open_Paren, span = {1, 0, 1}},
		{kind = .String, span = {1, 2, 7}, origin = 1},
		{kind = .Close_Paren, span = {1, 8, 9}, origin = 2},
		{kind = .EOF, span = {1, 9, 9}, origin = 3},
	}
	nodes := [3]syntax.Node{
		{kind = .File, span = {1, 0, 9}, tokens = {0, 4}},
		{kind = .Parenthesized_Expression, parent = 1, span = {1, 0, 9}, tokens = {0, 3}},
		{kind = .Literal_Expression, parent = 2, span = {1, 2, 7}, tokens = {1, 2}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	output: [9]u8
	text, error := retained_simple_expression_text({tree = tree, snapshot = snapshot}, 2, output[:])
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, text, "(\"abc\")")
}
