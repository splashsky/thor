package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_simd_shuffle, m3builtin_simd_shuffle_negative and m3builtin_simd_shuffle_count.
@(test)
retained_builtin_simd_shuffle_checks_indices_and_result :: proc(t: ^testing.T) {
	for example in ([?]struct {indices: int, index: string, message: string}{
		{4, "0", ""},
		{2, "-1", "Negative 'simd_shuffle' index"},
		{2, "8", "'simd_shuffle' index exceeds length"},
		{3, "0", "'simd_shuffle' must have a power of two index arguments, got 3"},
		{0, "0", "'simd_shuffle' must have a power of two index arguments, got 0"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, example.indices + 1, true) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, .U32)
		vector, _ := retained_simd_type(f.artifact, element, 4)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = vector})
		_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = vector})
		integer, _ := retained_untyped_basic(f.artifact, .Integer)
		exact, _ := retained_store_exact(data, 0, exact_test_int(example.index))
		names := [?]string{"z", "{", "|", "}"}
		for name in names[:example.indices] {
			_, _ = retained_universe_add(data, name, .Constant, {mode = .Constant, type = integer, exact = exact})
		}

		// Reference: m3builtin_simd_shuffle_mismatch and its wrapped form.
		@(test)
		retained_builtin_simd_shuffle_reports_mismatched_vectors :: proc(t: ^testing.T) {
			f: Retained_Builtin_Test
			if !retained_builtin_simd_test_make(t, &f, 3, true) {retained_builtin_test_destroy(&f); return}
			defer retained_builtin_test_destroy(&f)
			data := (^Retained_Checker_Data)(f.checker)
			unsigned, _ := retained_typed_basic(f.artifact, .U32)
			signed, _ := retained_typed_basic(f.artifact, .I32)
			a, _ := retained_simd_type(f.artifact, unsigned, 4)
			b, _ := retained_simd_type(f.artifact, signed, 4)
			_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = a})
			_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = b})
			input := retained_builtin_test_input(&f)
			messages: [1]diagnostic.Message
			text: [256]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input.diagnostics = &sink
			report: Uncovered_Report
			result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Shuffle), &report)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
				testing.expect_value(t, messages[0].message, "'simd_shuffle' expected 2 arguments of the same type, got '#simd[4]u32' vs '#simd[4]i32'")
			}
		}
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Shuffle), &report)
		if testing.expect_value(t, error, Error.None) {
			if example.message == "" {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				info, info_error := type_info(f.artifact, result.type)
				testing.expect_value(t, info_error, Error.None)
				testing.expect(t, info.kind == .SIMD && info.elem_a == element && info.count == u64(example.indices))
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].message, example.message)
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
