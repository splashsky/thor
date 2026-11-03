package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3builtin_components.
@(test)
retained_builtin_components_fold_untyped_values :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(3j)", .Imaginary) {return}
	digits := [1]u8{3}
	number := literal.Number{kind = .Integer, base = 10, digits = digits[:], imaginary = .J}
	input := retained_builtin_test_input(&f)
	input.number_reader = {user_data = &number, decode = retained_literal_test_operand_number}
	for example in ([?]struct {kind: Builtin_Kind, want: string}{
		{.Real, "0"}, {.Imag, "0"}, {.Jmag, "3"}, {.Kmag, "0"},
	}) {
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		result_basic, basic_error := retained_basic_info(f.artifact, result.type)
		testing.expect_value(t, basic_error, Error.None)
		testing.expect_value(t, result_basic.untyped, Retained_Untyped_Kind.Float)
		value := (^Retained_Checker_Data)(f.checker).values[int(result.exact) - 1].value
		testing.expect_value(t, value.components[0].text, example.want)
	}
}

// Reference: m3builtin_components.
@(test)
retained_builtin_components_preserve_typed_width_and_constants :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	node, _ := syntax.node(f.tree, input.node)
	data := (^Retained_Checker_Data)(f.checker)
	exact, _ := retained_store_exact(data, 0, exact_test_components(.Quaternion, {"1", "2", "3", "4"}))
	for example in ([?]struct {kind: target.Basic_Kind, result: target.Basic_Kind}{
		{.Complex32, .F16}, {.Complex64, .F32}, {.Complex128, .F64},
		{.Quaternion64, .F16}, {.Quaternion128, .F32}, {.Quaternion256, .F64},
	}) {
		base, _ := retained_typed_basic(f.artifact, example.kind)
		distinct_type, _ := artifact_distinct(f.artifact, base)
		report: Uncovered_Report
		result, error := retained_builtin_component(input, Builtin_ID(Builtin_Kind.Real), &report, node, {mode = .Variable, type = distinct_type})
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		result_basic, _ := retained_basic_info(f.artifact, result.type)
		testing.expect_value(t, result_basic.typed, example.result)
	}
	quaternion, _ := retained_typed_basic(f.artifact, .Quaternion128)
	for example in ([?]struct {kind: Builtin_Kind, want: string}{
		{.Real, "1"}, {.Imag, "2"}, {.Jmag, "3"}, {.Kmag, "4"},
	}) {
		report: Uncovered_Report
		result, error := retained_builtin_component(input, Builtin_ID(example.kind), &report, node, {mode = .Constant, type = quaternion, exact = exact})
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		value := data.values[int(result.exact) - 1].value
		testing.expect_value(t, value.components[0].text, example.want)
	}
}

// Reference: m3builtin_real_invalid and m3builtin_jmag_invalid.
@(test)
retained_builtin_components_diagnose_basic_domains :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	node, _ := syntax.node(f.tree, input.node)
	for example in ([?]struct {kind: Builtin_Kind, basic: target.Basic_Kind, message: string}{
		{.Real, .F32, "Argument has type 'f32', expected a complex or quaternion type"},
		{.Jmag, .Complex64, "Argument has type 'complex64', expected a quaternion type"},
	}) {
		operand_type, _ := retained_typed_basic(f.artifact, example.basic)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := retained_builtin_component(input, Builtin_ID(example.kind), &report, node, {mode = .Variable, type = operand_type})
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 4})
		}
	}
}
