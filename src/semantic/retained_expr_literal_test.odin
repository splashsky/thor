package semantic

import "../literal"
import "../source"
import "../syntax"
import "core:testing"

@(private="package")
retained_literal_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	if token.kind != .Float || len(output) < 3 {return {}, false, .Invalid_Value}
	output[0], output[1], output[2] = 2, 5, 0
	return literal.Number{kind = .Decimal, base = 10, digits = output[:1], exponent_digits = output[1:3]}, true, .None
}

@(private="package")
retained_literal_test_text :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Text_Result, bool, Error) {
	#partial switch token.kind {
	case .String:
		if len(output) < 3 {return {}, false, .Too_Small}
		output[0], output[1], output[2] = 'a', 0, 'b'
		return literal.Text_Result{byte_count = 3}, true, .None
	case .Rune:
		if len(output) < 2 {return {}, false, .Too_Small}
		output[0], output[1] = 0xce, 0xbb
		return literal.Text_Result{byte_count = 2, rune_value = 'λ'}, true, .None
	}
	return {}, false, .Invalid_Value
}

@(private="package")
retained_literal_test_operand_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	return (^literal.Number)(user_data)^, true, .None
}

@(test)
retained_literal_operands_preserve_untyped_identity :: proc(t: ^testing.T) {
	one := [?]u8{1}
	zero := [?]u8{0}
	three := [?]u8{3}
	cases := [?]struct {
		spelling: string,
		token: type_of((syntax.Token{}).kind),
		number: literal.Number,
		type: Retained_Untyped_Kind,
		exact: Exact_Kind,
	}{
		{"1", .Integer, {kind = .Integer, base = 10, digits = one[:]}, .Integer, .Integer},
		{"1e3", .Float, {kind = .Decimal, base = 10, digits = one[:], exponent_digits = three[:]}, .Integer, .Integer},
		{"1e-0", .Float, {kind = .Decimal, base = 10, digits = one[:], exponent_negative = true, exponent_digits = zero[:]}, .Float, .Rational},
		{"1.0", .Float, {kind = .Decimal, base = 10, digits = one[:], fraction_digits = 0}, .Float, .Rational},
		{"1i", .Imaginary, {kind = .Integer, base = 10, digits = one[:], imaginary = .I}, .Complex, .Complex},
		{"1j", .Imaginary, {kind = .Integer, base = 10, digits = one[:], imaginary = .J}, .Quaternion, .Quaternion},
		{"\"a\\x00b\"", .String, {}, .String, .String},
		{"'λ'", .Rune, {}, .Rune, .Integer},
		{"---", .Undefined, {}, .Uninit, .Invalid},
	}
	for &example in cases {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.spelling, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [2]syntax.Token{
			{kind = example.token, span = {1, 0, u64(len(example.spelling))}},
			{kind = .EOF, span = {1, u64(len(example.spelling)), u64(len(example.spelling))}, origin = 1},
		}
		nodes := [2]syntax.Node{
			{kind = .File, span = {1, 0, u64(len(example.spelling))}, tokens = {0, 2}},
			{kind = .Literal_Expression, parent = 1, span = {1, 0, u64(len(example.spelling))}, tokens = {0, 1}},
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
		hint, hint_error := retained_typed_basic(artifact, .U8)
		if !testing.expect_value(t, hint_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			expected_type = hint,
			number_reader = {user_data = &example.number, decode = retained_literal_test_operand_number},
			text_reader = {decode = retained_literal_test_text}, scratch = context.allocator,
		}
		report: Uncovered_Report
		operand, error := check_retained_expression(input, &report)
		if example.token == .Undefined {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, operand.mode, Addressing_Mode.Value)
			basic, basic_error := retained_basic_info(artifact, operand.type)
			testing.expect_value(t, basic_error, Error.None)
			testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Uninit)
			testing.expect_value(t, operand.exact, Exact_ID(0))
			testing.expect_value(t, operand.provenance, syntax.Node_Ref{2, nodes[1].span})
			testing.expect_value(t, report.node_total, u64(0))
			continue
		}
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, operand.mode, Addressing_Mode.Constant)
		basic, basic_error := retained_basic_info(artifact, operand.type)
		testing.expect_value(t, basic_error, Error.None)
		testing.expect_value(t, basic.untyped, example.type)
		testing.expect_value(t, (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value.kind, example.exact)
		testing.expect_value(t, operand.provenance, syntax.Node_Ref{2, nodes[1].span})
		testing.expect_value(t, report.node_total, u64(0))
	}
}

@(test)
retained_literal_exact_owns_expanded_numeric_value :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "2e50", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [2]syntax.Token{
		{kind = .Float, span = {1, 0, 4}},
		{kind = .EOF, span = {1, 4, 4}, origin = 1},
	}
	nodes := [2]syntax.Node{
		{kind = .File, span = {1, 0, 4}, tokens = {0, 2}},
		{kind = .Literal_Expression, parent = 1, span = {1, 0, 4}, tokens = {0, 1}},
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
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		number_reader = {decode = retained_literal_test_number}, scratch = context.allocator,
	}
	report: Uncovered_Report
	value, error := retained_literal_exact(input, &report)
	testing.expect_value(t, error, Error.None)
	output: [128]u8
	formatted, format_error := retained_exact_format(checker, value, 36, output[:], context.allocator)
	testing.expect_value(t, format_error, Error.None)
	testing.expect_value(t, formatted, "200000000000000000000000000000000000000000000000000")
	input.number_reader = {}
	_, missing_reader := retained_literal_exact(input, &report)
	testing.expect_value(t, missing_reader, Error.Invalid_Value)
}

@(test)
retained_literal_exact_copies_decoded_text_and_rune :: proc(t: ^testing.T) {
	for spelling, i in ([?]string{"\"a\\x00b\"", "'λ'"}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", spelling, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		tokens := [2]syntax.Token{
			{kind = .String, span = {1, 0, u64(len(spelling))}},
			{kind = .EOF, span = {1, u64(len(spelling)), u64(len(spelling))}, origin = 1},
		}
		if i == 1 {tokens[0].kind = .Rune}
		nodes := [2]syntax.Node{
			{kind = .File, span = {1, 0, u64(len(spelling))}, tokens = {0, 2}},
			{kind = .Literal_Expression, parent = 1, span = {1, 0, u64(len(spelling))}, tokens = {0, 1}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {source.destroy_snapshot(&snapshot); return}
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {
			syntax.destroy_tree(&tree)
			source.destroy_snapshot(&snapshot)
			return
		}
		scope, _ := artifact_scope(artifact, 0, .Package)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {
			destroy_artifact(&artifact)
			syntax.destroy_tree(&tree)
			source.destroy_snapshot(&snapshot)
			return
		}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			text_reader = {decode = retained_literal_test_text}, scratch = context.allocator,
		}
		report: Uncovered_Report
		id, error := retained_literal_exact(input, &report)
		if testing.expect_value(t, error, Error.None) {
			value := (^Retained_Checker_Data)(checker).values[int(id) - 1].value
			if i == 0 {
				testing.expect_value(t, value.kind, Exact_Kind.String)
				testing.expect_value(t, value.string_value, "a\x00b")
			} else {
				testing.expect_value(t, value.kind, Exact_Kind.Integer)
				testing.expect_value(t, value.components[0].text, "955")
			}
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}
