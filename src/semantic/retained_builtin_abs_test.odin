package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3builtin_abs and m3builtin_abs_overflow.
@(test)
retained_builtin_abs_folds_exact_and_checks_overflow :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	node, _ := syntax.node(f.tree, input.node)
	data := (^Retained_Checker_Data)(f.checker)
	untyped_integer, _ := retained_untyped_basic(f.artifact, .Integer)
	untyped_float, _ := retained_untyped_basic(f.artifact, .Float)
	rational := Exact_Value{kind = .Rational, components = {{kind = .Rational, text = "-7/2"}, {}, {}, {}}}
	for example in ([?]struct {type: Type_ID, value: Exact_Value, want: string}{
		{untyped_integer, exact_test_int("-1234567890123456789012345678901234567890"), "1234567890123456789012345678901234567890"},
		{untyped_integer, exact_test_int("3"), "3"},
		{untyped_float, rational, "7/2"},
	}) {
		exact, _ := retained_store_exact(data, 0, example.value)
		report: Uncovered_Report
		result, error := retained_builtin_abs(input, Builtin_ID(Builtin_Kind.Abs), &report, node, {mode = .Constant, type = example.type, exact = exact})
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		testing.expect_value(t, result.type, example.type)
		testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, example.want)
	}
	i8_type, _ := retained_typed_basic(f.artifact, .I8)
	minimum, _ := retained_store_exact(data, 0, exact_test_int("-128"))
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, error := retained_builtin_abs(input, Builtin_ID(Builtin_Kind.Abs), &report, node, {mode = .Constant, type = i8_type, exact = minimum})
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, report.builtin_total, u64(1))
}

// Reference: m3builtin_abs.
@(test)
retained_builtin_abs_preserves_float_width_and_clears_zero_sign :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	node, _ := syntax.node(f.tree, input.node)
	data := (^Retained_Checker_Data)(f.checker)
	float_type, _ := retained_typed_basic(f.artifact, .F64)
	distinct_type, _ := artifact_distinct(f.artifact, float_type)
	negative_zero := transmute(f64)u64(0x8000_0000_0000_0000)
	value := Exact_Value{kind = .Float, components = {{kind = .Float, float = negative_zero}, {}, {}, {}}}
	exact, _ := retained_store_exact(data, 0, value)
	report: Uncovered_Report
	result, error := retained_builtin_abs(input, Builtin_ID(Builtin_Kind.Abs), &report, node, {mode = .Constant, type = distinct_type, exact = exact})
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, result.type, distinct_type)
	testing.expect_value(t, result.mode, Addressing_Mode.Constant)
	testing.expect_value(t, transmute(u64)data.values[int(result.exact) - 1].value.components[0].float, u64(0))
	runtime, runtime_error := retained_builtin_abs(input, Builtin_ID(Builtin_Kind.Abs), &report, node, {mode = .Variable, type = distinct_type})
	testing.expect_value(t, runtime_error, Error.None)
	testing.expect_value(t, runtime.mode, Addressing_Mode.Value)
	testing.expect_value(t, runtime.type, distinct_type)
}

// Reference: m3builtin_abs_invalid.
@(test)
retained_builtin_abs_rejects_basic_nonnumeric_values :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(\"a\")", .String) {return}
	input := retained_builtin_test_input(&f)
	input.text_reader = {decode = retained_literal_test_text}
	messages: [1]diagnostic.Message
	text: [192]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Abs), &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Expected a numeric type to 'abs', got 'untyped string'")
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 6})
	}
}
