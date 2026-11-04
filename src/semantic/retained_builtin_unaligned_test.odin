package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_intrinsic_unaligned and m3builtin_intrinsic_unaligned_nonpointer.
@(test)
retained_builtin_unaligned_checks_pointer_and_value :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, pointer: bool}{
		{.Intrinsic_Unaligned_Load, true}, {.Intrinsic_Unaligned_Load, false},
		{.Intrinsic_Unaligned_Store, true}, {.Intrinsic_Unaligned_Store, false},
	}) {
		f: Retained_Builtin_Test
		store := example.kind == .Intrinsic_Unaligned_Store
		if !retained_builtin_simd_test_make(t, &f, 1 if store else 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, .I32)
		pointer, _ := artifact_pointer(f.artifact, element)
		type := pointer if example.pointer else element
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
		if store {
			integer, _ := retained_untyped_basic(f.artifact, .Integer)
			exact, _ := retained_store_exact(data, 0, exact_test_int("42"))
			_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = integer, exact = exact})
		}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [96]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			if example.pointer {
				testing.expect_value(t, result.mode, Addressing_Mode.No_Value if store else Addressing_Mode.Value)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unaligned_Store if store else Retained_Intrinsic_Effect.Unaligned_Load)
				if !store {testing.expect_value(t, result.type, element)}
				testing.expect_value(t, sink.message_count, 0)
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				if testing.expect_value(t, sink.message_count, 1) {
					message := "Expected a pointer for 'unaligned_store'" if store else "Expected a pointer for 'unaligned_load'"
					testing.expect_value(t, messages[0].message, message)
					testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_intrinsic_unaligned.
@(test)
retained_builtin_unaligned_defers_tuple_arguments :: proc(t: ^testing.T) {
	for tuple_first in ([2]bool{true, false}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, .I32)
		pointer, _ := artifact_pointer(f.artifact, element)
		tuple, _ := artifact_tuple(f.artifact, []Tuple_Element{{type = element}, {type = element}})
		x := tuple if tuple_first else pointer
		y := element if tuple_first else tuple
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Value, type = x})
		_, _ = retained_universe_add(data, "y", .Variable, {mode = .Value, type = y})
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Unaligned_Store), &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		retained_builtin_test_destroy(&f)
	}
}
