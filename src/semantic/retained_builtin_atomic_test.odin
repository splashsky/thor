package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3builtin_atomic_load and m3builtin_atomic_load_invalid.
@(test)
retained_builtin_atomic_load_checks_pointee :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: target.Basic_Kind, invalid_struct, nonpointer, pointer_element: bool}{
		{.I32, false, false, false}, {.Bool, false, false, false}, {.F32, false, false, false},
		{.Rawptr, false, false, false}, {.CString, false, false, false},
		{.I32, false, false, true}, {.I32, true, false, false}, {.I32, false, true, false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, example.kind)
		if example.invalid_struct {
			members, _ := artifact_scope(f.artifact, 0, .Block)
			element, _ = retained_struct_type(f.artifact, members)
		} else if example.kind == .I32 && !example.nonpointer {
			element, _ = artifact_distinct(f.artifact, element)
		}

		// Reference: m3builtin_atomic_explicit_arity.
		@(test)
		retained_builtin_atomic_explicit_checks_arity_before_arguments :: proc(t: ^testing.T) {
			for example in ([2]struct {kind: Builtin_Kind, message: string}{
				{.Intrinsic_Atomic_Exchange_Explicit, "Too few arguments for 'L', expected 3, got 0"},
				{.Intrinsic_Atomic_Compare_Exchange_Weak_Explicit, "Too few arguments for 'L', expected 5, got 0"},
			}) {
				f: Retained_Builtin_Test
				if !retained_builtin_test_make(t, &f, "L()", .Identifier) {retained_builtin_test_destroy(&f); return}
				input := retained_builtin_test_input(&f)
				messages: [1]diagnostic.Message
				text: [128]u8
				sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
				input.diagnostics = &sink
				report: Uncovered_Report
				result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
				if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
					if testing.expect_value(t, sink.message_count, 1) {
						testing.expect_value(t, messages[0].message, example.message)
						testing.expect_value(t, messages[0].primary, source.Span{1, 2, 2})
					}
				}
				retained_builtin_test_destroy(&f)
			}
		}
		if example.pointer_element {element, _ = artifact_pointer(f.artifact, element)}
		pointer, _ := artifact_pointer(f.artifact, element)
		type := element if example.nonpointer else pointer
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Load), &report)
		if testing.expect_value(t, error, Error.None) {
			if example.invalid_struct || example.nonpointer {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				if testing.expect_value(t, sink.message_count, 1) {
					message := "Expected a pointer for 'atomic_load'" if example.nonpointer else "Only an integer, floating-point, boolean, or pointer can be used as an atomic for 'atomic_load'"
					testing.expect_value(t, messages[0].message, message)
					testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
					testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
				}
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.type, element)
				testing.expect_value(t, sink.message_count, 0)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
