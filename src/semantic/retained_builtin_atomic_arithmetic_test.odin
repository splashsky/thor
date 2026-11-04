package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3builtin_atomic_arithmetic and its wrapped and invalid forms.
@(test)
retained_builtin_atomic_arithmetic_checks_pointees :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, element: target.Basic_Kind, message: string}{
		{.Intrinsic_Atomic_Add, .I32, ""},
		{.Intrinsic_Atomic_Sub, .U64, ""},
		{.Intrinsic_Atomic_And, .Bool, ""},
		{.Intrinsic_Atomic_Nand, .I8, ""},
		{.Intrinsic_Atomic_Or, .U16le, ""},
		{.Intrinsic_Atomic_Xor, .I16, ""},
		{.Intrinsic_Atomic_Sub, .F32, "Expected an integer type for 'atomic_sub', got f32"},
		{.Intrinsic_Atomic_Add, .U32be, "Expected an integer type of the same platform endianness for 'atomic_add', got u32be"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, example.element)
		pointer, _ := artifact_pointer(f.artifact, element)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
		_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = element})
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, element)
			if example.message == "" {
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Atomic_Read_Modify_Write)
				testing.expect_value(t, sink.message_count, 0)
			} else {
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].message, example.message)
					testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
