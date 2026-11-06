package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_bit_set_binary and its wrapped and invalid forms.
@(test)
retained_bit_set_binary_preserves_set_operations :: proc(t: ^testing.T) {
	for example in ([?]struct {
		text, spelling, left, right, expected: string,
		operator: type_of((syntax.Token{}).kind),
		comparison, boolean, runtime, invalid, different: bool,
	}{
		{"a + b", "+", "5", "6", "7", .Add, false, false, false, false, false},
		{"a - b", "-", "5", "6", "1", .Subtract, false, false, false, false, false},
		{"a & b", "&", "5", "6", "4", .And, false, false, false, false, false},
		{"a | b", "|", "5", "6", "7", .Or, false, false, false, false, false},
		{"a ~ b", "~", "5", "6", "3", .Xor, false, false, false, false, false},
		{"a &~ b", "&~", "5", "6", "1", .And_Not, false, false, false, false, false},
		{"a < b", "<", "5", "6", "", .Less, true, false, false, false, false},
		{"a < b", "<", "5", "7", "", .Less, true, true, false, false, false},
		{"a <= b", "<=", "5", "5", "", .Less_Equal, true, true, false, false, false},
		{"a > b", ">", "7", "5", "", .Greater, true, true, false, false, false},
		{"a >= b", ">=", "7", "5", "", .Greater_Equal, true, true, false, false, false},
		{"a == b", "==", "5", "5", "", .Equal, true, true, false, false, false},
		{"a != b", "!=", "5", "6", "", .Not_Equal, true, true, false, false, false},
		{"a + b", "+", "5", "6", "", .Add, false, false, true, false, false},
		{"a < b", "<", "5", "6", "", .Less, true, false, true, false, false},
		{"a * b", "*", "5", "6", "", .Multiply, false, false, false, true, false},
		{"a / b", "/", "5", "6", "", .Divide, false, false, false, true, false},
		{"a + b", "+", "5", "6", "", .Add, false, false, false, false, true},
	}) {
		snapshot, source_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		end := u64(len(example.text))
		op_end := u64(2 + len(example.spelling))
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = example.operator, span = {1, 2, op_end}},
			{kind = .Identifier, span = {1, op_end + 1, end}},
			{kind = .EOF, span = {1, end, end}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 4}},
			{kind = .Binary_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 2, span = tokens[0].span, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = tokens[1].span, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 2, span = tokens[2].span, tokens = {2, 3}},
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
		scope, _ := artifact_scope(artifact, 0, .Universe)
		data := (^Retained_Checker_Data)(checker)
		data.universe_scope = scope
		integer, _ := retained_typed_basic(artifact, .Int)
		backing, _ := retained_typed_basic(artifact, .U8)
		set, set_error := retained_range_bit_set(artifact, integer, backing, 0, 7, target.windows_amd64())
		if !testing.expect_value(t, set_error, Error.None) {return}
		other := set
		if example.different {
			other, set_error = retained_range_bit_set(artifact, integer, backing, 0, 3, target.windows_amd64())
			if !testing.expect_value(t, set_error, Error.None) {return}
		}
		left, _ := retained_store_exact(data, 0, exact_test_int(example.left))
		right, _ := retained_store_exact(data, 0, exact_test_int(example.right))
		left_mode := Addressing_Mode.Variable if example.runtime else .Constant
		left_kind := Symbol_Kind.Variable if example.runtime else .Constant
		_, left_error := retained_universe_add(data, "a", left_kind, {mode = left_mode, type = set, exact = 0 if example.runtime else left})
		_, right_error := retained_universe_add(data, "b", .Constant, {mode = .Constant, type = other, exact = right})
		if !testing.expect_value(t, left_error, Error.None) || !testing.expect_value(t, right_error, Error.None) {return}
		messages: [2]diagnostic.Message
		message_text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = message_text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator, diagnostics = &sink,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if example.different {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {continue}
		if example.invalid {
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				message := "Operator '*' is not allowed with bit sets" if example.operator == .Multiply else
				           "Operator '/' is not allowed with bit sets"
				testing.expect_value(t, sink.messages[0].message, message)
			}
			continue
		}
		if example.runtime {
			testing.expect_value(t, value.mode, Addressing_Mode.Value)
			if example.comparison {
				basic, basic_error := retained_basic_info(artifact, value.type)
				testing.expect_value(t, basic_error, Error.None)
				testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Bool)
			} else {
				testing.expect_value(t, value.type, set)
			}
			continue
		}
		if !testing.expect_value(t, value.mode, Addressing_Mode.Constant) ||
		   !testing.expect(t, value.exact != 0) {continue}
		exact := data.values[int(value.exact) - 1].value
		if example.comparison {
			testing.expect_value(t, exact.kind, Exact_Kind.Bool)
			testing.expect_value(t, exact.boolean, example.boolean)
		} else {
			testing.expect_value(t, value.type, set)
			testing.expect_value(t, exact.components[0].text, example.expected)
		}
	}
}
