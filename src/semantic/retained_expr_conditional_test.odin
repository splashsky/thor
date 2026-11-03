package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_conditional_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	text := (^string)(user_data)^
	if token.span.end != token.span.start + 1 || token.span.end > u64(len(text)) || len(output) == 0 {
		return {}, false, .Invalid_Value
	}
	digit := text[int(token.span.start)]
	if digit < '0' || digit > '9' {return {}, false, .Invalid_Value}
	output[0] = digit - '0'
	return literal.Number{kind = .Integer, base = 10, digits = output[:1]}, true, .None
}

// Reference: m3expr_when_lazy, m3expr_if_checks_branches.
@(test)
retained_conditional_checks_only_the_selected_when_branch :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, operator, condition_op: type_of((syntax.Token{}).kind), operator_end: u64, unknown_left: bool, hint: target.Basic_Kind, mode: Addressing_Mode, message: string}{
		{"1 when 0 == 0 else 1 / 0", .Kw_When, .Equal, 6, false, .Invalid, .Constant, ""},
		{"q when 0 != 0 else 1 / 1", .Kw_When, .Not_Equal, 6, true, .Invalid, .Constant, ""},
		{"1 if   0 == 0 else 1 / 1", .Kw_If, .Equal, 4, false, .Invalid, .Value, ""},
		{"1 if   0 == 0 else 1 / 1", .Kw_If, .Equal, 4, false, .F32, .Value, ""},
		{"1 if   0 == 0 else 1 / 1", .Kw_If, .Equal, 4, false, .Any, .Value, ""},
		{"1 if   0 == 0 else 1 / 0", .Kw_If, .Equal, 4, false, .Invalid, .Invalid, "Division by zero not allowed"},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [10]syntax.Token{
			{kind = .Integer, span = {1, 0, 1}},
			{kind = example.operator, span = {1, 2, example.operator_end}, origin = 1},
			{kind = .Integer, span = {1, 7, 8}, origin = 2},
			{kind = example.condition_op, span = {1, 9, 11}, origin = 3},
			{kind = .Integer, span = {1, 12, 13}, origin = 4},
			{kind = .Kw_Else, span = {1, 14, 18}, origin = 5},
			{kind = .Integer, span = {1, 19, 20}, origin = 6},
			{kind = .Divide, span = {1, 21, 22}, origin = 7},
			{kind = .Integer, span = {1, 23, 24}, origin = 8},
			{kind = .EOF, span = {1, 24, 24}, origin = 9},
		}
		nodes := [13]syntax.Node{
			{kind = .File, span = {1, 0, 24}, tokens = {0, 10}},
			{kind = .Conditional_Expression, parent = 1, span = {1, 0, 24}, tokens = {0, 9}},
			{kind = .Literal_Expression, parent = 2, span = tokens[0].span, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = tokens[1].span, tokens = {1, 2}},
			{kind = .Binary_Expression, parent = 2, span = {1, 7, 13}, tokens = {2, 5}},
			{kind = .Literal_Expression, parent = 5, span = tokens[2].span, tokens = {2, 3}},
			{kind = .Operator, parent = 5, span = tokens[3].span, tokens = {3, 4}},
			{kind = .Literal_Expression, parent = 5, span = tokens[4].span, tokens = {4, 5}},
			{kind = .Operator, parent = 2, span = tokens[5].span, tokens = {5, 6}},
			{kind = .Binary_Expression, parent = 2, span = {1, 19, 24}, tokens = {6, 9}},
			{kind = .Literal_Expression, parent = 10, span = tokens[6].span, tokens = {6, 7}},
			{kind = .Operator, parent = 10, span = tokens[7].span, tokens = {7, 8}},
			{kind = .Literal_Expression, parent = 10, span = tokens[8].span, tokens = {8, 9}},
		}
		if example.unknown_left {
			tokens[0].kind = .Identifier
			nodes[2].kind = .Identifier_Expression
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
		hint: Type_ID
		if example.hint != .Invalid {
			made_hint, hint_error := retained_typed_basic(artifact, example.hint)
			if !testing.expect_value(t, hint_error, Error.None) {return}
			hint = made_hint
		}
		messages: [2]diagnostic.Message
		text: [256]u8
		spelling := example.text
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), diagnostics = &sink, expected_type = hint,
			number_reader = {user_data = &spelling, decode = retained_conditional_test_number},
			scratch = context.allocator,
		}
		report: Uncovered_Report
		operand, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, report.node_total, u64(0))
		if example.message == "" {
			testing.expect_value(t, operand.mode, example.mode)
			if example.mode == .Constant {
				testing.expect_value(t, (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value.components[0].text, "1")
			} else {
				testing.expect_value(t, operand.exact, Exact_ID(0))
				basic, basic_error := retained_basic_info(artifact, operand.type)
				testing.expect_value(t, basic_error, Error.None)
				if example.hint == .F32 {
					testing.expect_value(t, basic.typed, target.Basic_Kind.F32)
				} else {
					testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Integer)
				}
			}
			testing.expect_value(t, operand.provenance, syntax.Node_Ref{2, nodes[1].span})
			testing.expect_value(t, sink.message_count, 0)
		} else {
			testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
			if !testing.expect_value(t, sink.message_count, 1) {return}
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].primary, tokens[8].span)
		}
	}
}

// Reference: m3expr_if_condition, m3expr_question_condition.
@(test)
retained_conditional_nonboolean_conditions :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, operator, separator: type_of((syntax.Token{}).kind), operator_end, separator_end: u64, condition: int, mode: Addressing_Mode, message: string}{
		{"1 if   1 else 2", .Kw_If, .Kw_Else, 4, 13, 2, .Value, "Non-boolean condition in ternary if expression"},
		{"1 when 1 else 2", .Kw_When, .Kw_Else, 6, 13, 2, .Invalid, "Expected a constant boolean condition in ternary when expression"},
		{"1 ?    2 :    3", .Question, .Colon, 3, 10, 0, .Value, "Non-boolean condition in ternary if expression"},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [6]syntax.Token{
			{kind = .Integer, span = {1, 0, 1}},
			{kind = example.operator, span = {1, 2, example.operator_end}, origin = 1},
			{kind = .Integer, span = {1, 7, 8}, origin = 2},
			{kind = example.separator, span = {1, 9, example.separator_end}, origin = 3},
			{kind = .Integer, span = {1, 14, 15}, origin = 4},
			{kind = .EOF, span = {1, 15, 15}, origin = 5},
		}
		nodes := [7]syntax.Node{
			{kind = .File, span = {1, 0, 15}, tokens = {0, 6}},
			{kind = .Conditional_Expression, parent = 1, span = {1, 0, 15}, tokens = {0, 5}},
			{kind = .Literal_Expression, parent = 2, span = tokens[0].span, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = tokens[1].span, tokens = {1, 2}},
			{kind = .Literal_Expression, parent = 2, span = tokens[2].span, tokens = {2, 3}},
			{kind = .Operator, parent = 2, span = tokens[3].span, tokens = {3, 4}},
			{kind = .Literal_Expression, parent = 2, span = tokens[4].span, tokens = {4, 5}},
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
		messages: [1]diagnostic.Message
		text: [128]u8
		spelling := example.text
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), diagnostics = &sink,
			number_reader = {user_data = &spelling, decode = retained_conditional_test_number},
			scratch = context.allocator,
		}
		report: Uncovered_Report
		operand, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, operand.mode, example.mode)
		if !testing.expect_value(t, sink.message_count, 1) {return}
		testing.expect_value(t, messages[0].message, example.message)
		testing.expect_value(t, messages[0].primary, tokens[example.condition].span)
		input.diagnostics = nil
		_, without_sink := check_retained_expression(input, &report)
		testing.expect_value(t, without_sink, Error.Uncovered_Construct)
		testing.expect_value(t, report.node_total, u64(1))
	}
}
