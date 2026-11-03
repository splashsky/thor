package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3builtin_type_limits.
@(test)
retained_builtin_type_limits_use_target_and_preserve_type :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: target.Basic_Kind, builtin: Builtin_Kind, want: string}{
		{.I8, .Min, "-128"}, {.I8, .Max, "127"},
		{.U128, .Min, "0"}, {.U128, .Max, "340282366920938463463374607431768211455"},
		{.Int, .Min, "-9223372036854775808"}, {.Int, .Max, "9223372036854775807"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
		base, _ := retained_typed_basic(f.artifact, example.kind)
		distinct_type, _ := artifact_distinct(f.artifact, base)
		_, symbol_error := artifact_symbol(f.artifact, "x", f.scope, .Type_Name, distinct_type, false, {1, 2, 3})
		if !testing.expect_value(t, symbol_error, Error.None) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.builtin), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			testing.expect_value(t, result.type, distinct_type)
			value := (^Retained_Checker_Data)(f.checker).values[int(result.exact) - 1].value
			testing.expect_value(t, value.components[0].text, example.want)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_type_limits.
@(test)
retained_builtin_type_limits_cover_float_and_enum :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	node, _ := syntax.node(f.tree, input.node)
	data := (^Retained_Checker_Data)(f.checker)
	for example in ([?]struct {kind: target.Basic_Kind, builtin: Builtin_Kind, bits: u64}{
		{.F16, .Max, transmute(u64)f64(65504)},
		{.F32, .Min, transmute(u64)f64(-f32(transmute(f32)u32(0x7f7f_ffff)))},
		{.F64, .Max, 0x7fef_ffff_ffff_ffff},
	}) {
		type, _ := retained_typed_basic(f.artifact, example.kind)
		report: Uncovered_Report
		result, error := retained_builtin_type_limit(input, Builtin_ID(example.builtin), &report, node, type, 1)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.type, type)
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		value := data.values[int(result.exact) - 1].value
		testing.expect_value(t, transmute(u64)value.components[0].float, example.bits)
	}
	members, _ := artifact_scope(f.artifact, f.scope, .Block)
	base, _ := retained_typed_basic(f.artifact, .I16)
	enum_type, enum_error := retained_enum_type(f.artifact, members, base, input.description)
	if !testing.expect_value(t, enum_error, Error.None) {return}
	_, low_error := retained_enum_add(f.artifact, enum_type, 0, "Low", exact_test_int("-3"), false, {}, input.description, input.scratch)
	_, high_error := retained_enum_add(f.artifact, enum_type, 0, "High", exact_test_int("9"), false, {}, input.description, input.scratch)
	testing.expect_value(t, low_error, Error.None)
	testing.expect_value(t, high_error, Error.None)
	testing.expect_value(t, retained_enum_finish(f.artifact, enum_type), Error.None)
	for example in ([?]struct {builtin: Builtin_Kind, want: string}{{.Min, "-3"}, {.Max, "9"}}) {
		report: Uncovered_Report
		result, error := retained_builtin_type_limit(input, Builtin_ID(example.builtin), &report, node, enum_type, 1)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.type, enum_type)
		testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, example.want)
	}
}

// Reference: m3builtin_type_limits_extra.
@(test)
retained_builtin_type_limit_rejects_extra_arguments_before_checking_them :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_minmax_test_make(t, &f) {return}
	type, _ := retained_typed_basic(f.artifact, .I32)
	_, symbol_error := artifact_symbol(f.artifact, "x", f.scope, .Type_Name, type, false, {1, 2, 3})
	if !testing.expect_value(t, symbol_error, Error.None) {return}
	input := retained_builtin_test_input(&f)
	messages: [1]diagnostic.Message
	text: [192]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Min), &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "If 'min' gets a type, only 1 arguments is allowed, got 3")
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 8})
	}
}
