package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3builtin_intrinsic_bit_set_underlying.
@(test)
retained_builtin_bit_set_underlying_preserves_backing :: proc(t: ^testing.T) {
	for example in ([?]struct {count: i64, explicit, array: bool, want: u32}{
		{0, false, false, 8}, {8, false, false, 8},
		{9, false, false, 16}, {33, false, false, 64},
		{8, true, false, 16}, {100, true, true, 64},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		element, _ := retained_typed_basic(f.artifact, .Int)
		backing: Type_ID
		if example.explicit {
			integer, _ := retained_typed_basic(f.artifact, .U64 if example.array else .U16)
			if example.array {
				backing, _ = artifact_array(f.artifact, integer, 2)
			} else {
				backing, _ = artifact_distinct(f.artifact, integer)
			}
		}
		set, set_error := retained_range_bit_set(f.artifact, element, backing, 0, example.count - 1, input.description)
		if !testing.expect_value(t, set_error, Error.None) {retained_builtin_test_destroy(&f); return}
		_, _ = artifact_symbol(f.artifact, "x", f.scope, .Type_Name, set, false, {})
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Bit_Set_Underlying_Type), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Type)
			if example.explicit {
				testing.expect_value(t, result.type, backing)
			} else {
				basic, basic_error := retained_basic_info(f.artifact, result.type)
				testing.expect_value(t, basic_error, Error.None)
				want: target.Basic_Kind = .U8
				switch example.want {
				case 16: want = .U16
				case 64: want = .U64
				case:
				}
				testing.expect_value(t, basic.typed, want)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_intrinsic_bit_set_invalid_type and m3builtin_intrinsic_bit_set_non_type.
@(test)
retained_builtin_bit_set_underlying_reports_invalid_operands :: proc(t: ^testing.T) {
	for example in ([?]struct {mode: Addressing_Mode, kind: Symbol_Kind, message: string}{
		{.Type, .Type_Name, "Expected a bit_set type for 'type_bit_set_underlying_type'"},
		{.Variable, .Variable, "Expected a type for 'type_bit_set_underlying_type'"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		integer, _ := retained_typed_basic(f.artifact, .I32)
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "x", example.kind, {mode = example.mode, type = integer})
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [96]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Bit_Set_Underlying_Type), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
