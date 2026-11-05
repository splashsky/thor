package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_constant_log2_noninteger_like and its wrapped form.
@(test)
retained_builtin_constant_log2_rejects_enum_and_bit_set :: proc(t: ^testing.T) {
	for is_enum in ([2]bool{true, false}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		input := retained_builtin_test_input(&f)
		backing, _ := retained_typed_basic(f.artifact, .U8)
		type: Type_ID
		if is_enum {
			members, _ := artifact_scope(f.artifact, 0, .Block)
			type, _ = retained_enum_type(f.artifact, members, backing, input.description)
			_, _ = retained_enum_add(f.artifact, type, 0, "One", exact_test_int("1"), false, {}, input.description, context.allocator)
			_ = retained_enum_finish(f.artifact, type)
		} else {
			type, _ = retained_range_bit_set(f.artifact, backing, backing, 0, 6, input.description)
		}
		type, _ = artifact_distinct(f.artifact, type)
		exact, _ := retained_store_exact(data, 0, exact_test_int("1"))
		_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = type, exact = exact})
		messages: [1]diagnostic.Message
		text: [96]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Constant_Log2), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Expected a constant integer for 'constant_log2'")
				testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
