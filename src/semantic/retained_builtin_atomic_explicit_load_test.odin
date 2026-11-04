package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3builtin_atomic_load_explicit and m3builtin_atomic_load_explicit_order.
@(test)
retained_builtin_atomic_explicit_load_checks_order :: proc(t: ^testing.T) {
	for order in 0..<6 {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		intrinsics, _ := artifact_scope(f.artifact, f.scope, .Package)
		metadata := Retained_Intrinsics_Metadata{target_known = true, description = target.windows_amd64(), atomic_memory_order_known = true}
		testing.expect_value(t, retained_initialize_intrinsics(f.checker, intrinsics, metadata), Error.None)
		element, _ := retained_typed_basic(f.artifact, .I32)
		pointer, _ := artifact_pointer(f.artifact, element)
		_, order_type, _ := retained_intrinsics_atomic_memory_order(f.checker)
		digits: [32]u8
		exact, _ := retained_store_exact(data, 0, exact_test_int(render_u64(u64(order), digits[:])))
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
		_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = order_type, exact = exact})
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Load_Explicit), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, element)
			if order == 3 || order == 4 {
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				if testing.expect_value(t, sink.message_count, 1) {
					message := "Illegal memory order .Release for 'atomic_load_explicit'" if order == 3 else "Illegal memory order .Acq_Rel for 'atomic_load_explicit'"
					testing.expect_value(t, messages[0].message, message)
					testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
				}
			} else {
				testing.expect_value(t, sink.message_count, 0)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Atomic_Load)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
