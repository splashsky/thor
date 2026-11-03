package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
Retained_Binary_Test_Numbers :: struct {
	left, right: literal.Number,
}

@(private="package")
retained_binary_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	numbers := (^Retained_Binary_Test_Numbers)(user_data)
	return numbers.left if token.span.start == 0 else numbers.right, true, .None
}

// Reference: m3expr_division_by_zero, m3expr_float_division_by_zero, m3expr_zero_division_policy,
// m3expr_mixed_zero_policy, m3expr_complex_zero_divisor.
@(test)
retained_binary_constants_and_zero_division :: proc(t: ^testing.T) {
	zero := [?]u8{0}
	one := [?]u8{1}
	two := [?]u8{2}
	large := [?]u8{1, 0, 2, 5}
	one_zero := [?]u8{1, 0}
	one_five := [?]u8{1, 5}
	zero_zero := [?]u8{0, 0}
	int_zero := literal.Number{kind = .Integer, base = 10, digits = zero[:]}
	int_one := literal.Number{kind = .Integer, base = 10, digits = one[:]}
	int_two := literal.Number{kind = .Integer, base = 10, digits = two[:]}
	int_large := literal.Number{kind = .Integer, base = 10, digits = large[:]}
	float_one := literal.Number{kind = .Decimal, base = 10, digits = one_zero[:], fraction_digits = 1}
	float_one_five := literal.Number{kind = .Decimal, base = 10, digits = one_five[:], fraction_digits = 1}
	float_zero := literal.Number{kind = .Decimal, base = 10, digits = zero_zero[:], fraction_digits = 1}
	one_i := literal.Number{kind = .Integer, base = 10, digits = one[:], imaginary = .I}
	two_i := literal.Number{kind = .Integer, base = 10, digits = two[:], imaginary = .I}
	zero_i := literal.Number{kind = .Integer, base = 10, digits = zero[:], imaginary = .I}
	one_j := literal.Number{kind = .Integer, base = 10, digits = one[:], imaginary = .J}
	zero_j := literal.Number{kind = .Integer, base = 10, digits = zero[:], imaginary = .J}
	for example in ([?]struct {
		text, left, operator, right: string,
		left_kind, right_kind, op_kind: type_of((syntax.Token{}).kind),
		numbers: Retained_Binary_Test_Numbers,
		policy: Integer_Division_By_Zero,
		error: Error,
		value_kind: Exact_Kind,
		untyped: Retained_Untyped_Kind,
		value, message: string,
		boolean: bool,
	}{
		{"1 + 2", "1", "+", "2", .Integer, .Integer, .Add, {int_one, int_two}, .Unspecified, .None, .Integer, .Integer, "3", "", false},
		{"1 + 1.5", "1", "+", "1.5", .Integer, .Float, .Add, {int_one, float_one_five}, .Unspecified, .None, .Rational, .Float, "5/2", "", false},
		{"1 < 2", "1", "<", "2", .Integer, .Integer, .Less, {int_one, int_two}, .Unspecified, .None, .Bool, .Bool, "", "", true},
		{"1i < 2i", "1i", "<", "2i", .Imaginary, .Imaginary, .Less, {one_i, two_i}, .Unspecified, .None, .Invalid, .Invalid, "", "Cannot compare expression. Operator '<' not defined between the types 'untyped complex' and 'untyped complex'.", false},
		{"1 == 2", "1", "==", "2", .Integer, .Integer, .Equal, {int_one, int_two}, .Unspecified, .None, .Bool, .Bool, "", "", false},
		{"1 << 2", "1", "<<", "2", .Integer, .Integer, .Shift_Left, {int_one, int_two}, .Unspecified, .None, .Integer, .Integer, "4", "", false},
		{"1 << 1025", "1", "<<", "1025", .Integer, .Integer, .Shift_Left, {int_one, int_large}, .Unspecified, .None, .Invalid, .Invalid, "", "Shift amount '1025' must be <= 1024", false},
		{"1 / 0", "1", "/", "0", .Integer, .Integer, .Divide, {int_one, int_zero}, .Unspecified, .None, .Invalid, .Invalid, "", "Division by zero not allowed", false},
		{"1 % 0", "1", "%", "0", .Integer, .Integer, .Remainder, {int_one, int_zero}, .Trap, .None, .Invalid, .Invalid, "", "Division by zero through '%' not allowed", false},
		{"1 %% 0", "1", "%%", "0", .Integer, .Integer, .Modulo, {int_one, int_zero}, .Trap, .None, .Invalid, .Invalid, "", "Division by zero through '%%' not allowed", false},
		{"1.0 % 1.5", "1.0", "%", "1.5", .Float, .Float, .Remainder, {float_one, float_one_five}, .Trap, .None, .Invalid, .Invalid, "", "Operator '%' is only allowed with integers", false},
		{"1 && 2", "1", "&&", "2", .Integer, .Integer, .Logical_And, {int_one, int_two}, .Trap, .None, .Invalid, .Invalid, "", "Operator '&&' is only allowed with boolean expressions", false},
		{"1 / 0", "1", "/", "0", .Integer, .Integer, .Divide, {int_one, int_zero}, .Zero, .None, .Integer, .Integer, "0", "", false},
		{"1 / 0", "1", "/", "0", .Integer, .Integer, .Divide, {int_one, int_zero}, .Self, .None, .Integer, .Integer, "1", "", false},
		{"1 / 0", "1", "/", "0", .Integer, .Integer, .Divide, {int_one, int_zero}, .All_Bits, .None, .Integer, .Integer, "-1", "", false},
		{"1.0 / 0.0", "1.0", "/", "0.0", .Float, .Float, .Divide, {float_one, float_zero}, .Zero, .None, .Invalid, .Invalid, "", "Division by zero not allowed", false},
		{"1 / 0.0", "1", "/", "0.0", .Integer, .Float, .Divide, {int_one, float_zero}, .Zero, .Uncovered_Construct, .Invalid, .Invalid, "", "", false},
		{"1i / 0i", "1i", "/", "0i", .Imaginary, .Imaginary, .Divide, {one_i, zero_i}, .Trap, .None, .Complex, .Complex, "0", "", false},
		{"1j / 0j", "1j", "/", "0j", .Imaginary, .Imaginary, .Divide, {one_j, zero_j}, .Trap, .None, .Quaternion, .Quaternion, "0", "", false},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		op_start := u64(len(example.left) + 1)
		right_start := op_start + u64(len(example.operator) + 1)
		end := u64(len(example.text))
		tokens := [4]syntax.Token{
			{kind = example.left_kind, span = {1, 0, u64(len(example.left))}},
			{kind = example.op_kind, span = {1, op_start, op_start + u64(len(example.operator))}, origin = 1},
			{kind = example.right_kind, span = {1, right_start, end}, origin = 2},
			{kind = .EOF, span = {1, end, end}, origin = 3},
		}
		nodes := [5]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 4}},
			{kind = .Binary_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 3}},
			{kind = .Literal_Expression, parent = 2, span = tokens[0].span, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = tokens[1].span, tokens = {1, 2}},
			{kind = .Literal_Expression, parent = 2, span = tokens[2].span, tokens = {2, 3}},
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
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		numbers := example.numbers
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), options = {integer_division_by_zero = example.policy},
			diagnostics = &sink, number_reader = {user_data = &numbers, decode = retained_binary_test_number},
			scratch = context.allocator,
		}
		report: Uncovered_Report
		operand, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, example.error) {return}
		if error != .None {
			testing.expect_value(t, report.node_total, u64(1))
			testing.expect_value(t, sink.message_count, 0)
			continue
		}
		testing.expect_value(t, report.node_total, u64(0))
		if example.message != "" {
			testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
			if !testing.expect_value(t, sink.message_count, 1) {return}
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			expected_span := tokens[2].span
			if example.op_kind == .Logical_And || example.op_kind == .Remainder && example.left_kind == .Float {
				expected_span = {1, op_start, op_start}
			} else if example.op_kind == .Less {
				expected_span = nodes[1].span
			}
			testing.expect_value(t, messages[0].primary, expected_span)
			continue
		}
		testing.expect_value(t, sink.message_count, 0)
		testing.expect_value(t, operand.mode, Addressing_Mode.Constant)
		basic, basic_error := retained_basic_info(artifact, operand.type)
		testing.expect_value(t, basic_error, Error.None)
		testing.expect_value(t, basic.untyped, example.untyped)
		value := (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value
		testing.expect_value(t, value.kind, example.value_kind)
		if value.kind == .Bool {
			testing.expect_value(t, value.boolean, example.boolean)
		} else {
			testing.expect_value(t, value.components[0].text, example.value)
		}
	}

	// Reference: m3expr_shift_negative.
	@(test)
	retained_binary_negative_shift_reports_operand :: proc(t: ^testing.T) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "1 << -1", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [5]syntax.Token{
			{kind = .Integer, span = {1, 0, 1}},
			{kind = .Shift_Left, span = {1, 2, 4}, origin = 1},
			{kind = .Subtract, span = {1, 5, 6}, origin = 2},
			{kind = .Integer, span = {1, 6, 7}, origin = 3},
			{kind = .EOF, span = {1, 7, 7}, origin = 4},
		}
		nodes := [7]syntax.Node{
			{kind = .File, span = {1, 0, 7}, tokens = {0, 5}},
			{kind = .Binary_Expression, parent = 1, span = {1, 0, 7}, tokens = {0, 4}},
			{kind = .Literal_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 2, 4}, tokens = {1, 2}},
			{kind = .Unary_Expression, parent = 2, span = {1, 5, 7}, tokens = {2, 4}},
			{kind = .Operator, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
			{kind = .Literal_Expression, parent = 5, span = {1, 6, 7}, tokens = {3, 4}},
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
		numbers := Retained_Binary_Test_Numbers{number, number}
		messages: [1]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), diagnostics = &sink,
			number_reader = {user_data = &numbers, decode = retained_binary_test_number}, scratch = context.allocator,
		}
		report: Uncovered_Report
		operand, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, report.node_total, u64(0))
		testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
		if !testing.expect_value(t, sink.message_count, 1) {return}
		testing.expect_value(t, messages[0].message, "Shift amount '-1' cannot be negative")
		testing.expect_value(t, messages[0].primary, source.Span{1, 5, 7})
	}
}
