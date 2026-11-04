package semantic

import "../diagnostic"
import "../target"
import "core:testing"

// Reference: m3builtin_atomic_strong and m3builtin_atomic_strong_order.
@(test)
retained_builtin_atomic_strong_checks_pair :: proc(t: ^testing.T) {
	for failure in ([2]string{"0", "2"}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 4, true) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		intrinsics, _ := artifact_scope(f.artifact, f.scope, .Package)
		metadata := Retained_Intrinsics_Metadata{target_known = true, description = target.windows_amd64(), atomic_memory_order_known = true}
		testing.expect_value(t, retained_initialize_intrinsics(f.checker, intrinsics, metadata), Error.None)
		element, _ := retained_typed_basic(f.artifact, .I32)
		pointer, _ := artifact_pointer(f.artifact, element)
		integer, _ := retained_untyped_basic(f.artifact, .Integer)
		_, order_type, _ := retained_intrinsics_atomic_memory_order(f.checker)
		value, _ := retained_store_exact(data, 0, exact_test_int("7"))
		success, _ := retained_store_exact(data, 0, exact_test_int("3"))
		failed, _ := retained_store_exact(data, 0, exact_test_int(failure))
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
		_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = integer, exact = value})
		_, _ = retained_universe_add(data, "z", .Constant, {mode = .Constant, type = integer, exact = value})
		_, _ = retained_universe_add(data, "{", .Constant, {mode = .Constant, type = order_type, exact = success})
		_, _ = retained_universe_add(data, "|", .Constant, {mode = .Constant, type = order_type, exact = failed})
		messages: [1]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Compare_Exchange_Strong_Explicit), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Optional_Ok)
			if failure == "0" {
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Atomic_Read_Modify_Write)
				testing.expect_value(t, sink.message_count, 0)
			} else if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				testing.expect_value(t, messages[0].message, "Illegal memory order pairing for 'atomic_compare_exchange_strong_explicit', success = .Release, failure = .Acquire")
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
