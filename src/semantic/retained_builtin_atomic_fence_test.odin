package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3cross_atomic_fence and m3cross_atomic_fence_reject.
@(test)
retained_atomic_fence_checks_order_and_effect :: proc(t: ^testing.T) {
	for name in ([2]string{"atomic_thread_fence", "atomic_signal_fence"}) {
		for order in 0..<9 {
			f: Retained_Builtin_Test
			if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
			universe, _ := artifact_scope(f.artifact, 0, .Universe)
			f.scope, _ = artifact_scope(f.artifact, universe, .Package)
			testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
			intrinsics, _ := artifact_scope(f.artifact, universe, .Package)
			metadata := Retained_Intrinsics_Metadata{target_known = true, description = target.windows_amd64(), atomic_memory_order_known = true}
			testing.expect_value(t, retained_initialize_intrinsics(f.checker, intrinsics, metadata), Error.None)
			data := (^Retained_Checker_Data)(f.checker)
			artifact := (^Artifact_Data)(f.artifact)
			symbol := scope_member(artifact, intrinsics, name, false)
			builtin, builtin_error := retained_intrinsics_operand(f.checker, symbol)
			testing.expect_value(t, builtin_error, Error.None)
			_, order_type, _ := retained_intrinsics_atomic_memory_order(f.checker)
			if order == 8 {order_type, _ = retained_typed_basic(f.artifact, .I32)}
			digits: [32]u8
			exact, _ := retained_store_exact(data, 0, exact_test_int(render_u64(u64(order if order < 7 else 2), digits[:])))
			mode := Addressing_Mode.Variable if order == 7 else .Constant
			kind := Symbol_Kind.Variable if order == 7 else .Constant
			_, _ = retained_universe_add(data, "x", kind, {mode = mode, type = order_type, exact = exact})
			messages: [1]diagnostic.Message
			buffer: [512]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
			input := retained_builtin_test_input(&f)
			input.diagnostics = &sink
			report: Uncovered_Report
			result, error := check_retained_builtin(input, builtin.builtin, &report)
			testing.expectf(t, error == .None, "%s order %v: %v", name, order, error)
			if order <= 1 {
				testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				if testing.expect_value(t, sink.message_count, 1) {
					expected := "Illegal memory ordering for 'atomic_thread_fence', got .Relaxed"
					if name == "atomic_thread_fence" && order == 1 {expected = "Illegal memory ordering for 'atomic_thread_fence', got .Consume"}
					if name == "atomic_signal_fence" && order == 0 {expected = "Illegal memory ordering for 'atomic_signal_fence', got .Relaxed"}
					if name == "atomic_signal_fence" && order == 1 {expected = "Illegal memory ordering for 'atomic_signal_fence', got .Consume"}
					testing.expect_value(t, messages[0].message, expected)
					testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
				}
			} else if order <= 5 {
				testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
				testing.expect_value(t, sink.message_count, 0)
				expected_effect := Retained_Intrinsic_Effect.Atomic_Thread_Fence
				if name == "atomic_signal_fence" {expected_effect = .Atomic_Signal_Fence}
				testing.expect_value(t, result.intrinsic_effect, expected_effect)
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				if testing.expect_value(t, sink.message_count, 1) {
					expected := "Illegal Atomic_Memory_Order value, got 6"
					if order == 7 {
						expected = "Expected a constant Atomic_Memory_Order value for 'atomic_thread_fence', got Atomic_Memory_Order"
						if name == "atomic_signal_fence" {expected = "Expected a constant Atomic_Memory_Order value for 'atomic_signal_fence', got Atomic_Memory_Order"}
					} else if order == 8 {
						expected = "Expected a constant Atomic_Memory_Order value for 'atomic_thread_fence', got i32"
						if name == "atomic_signal_fence" {expected = "Expected a constant Atomic_Memory_Order value for 'atomic_signal_fence', got i32"}
					}

					@(test)
					retained_atomic_fence_checks_arity_before_order_identity :: proc(t: ^testing.T) {
						for has_argument in ([2]bool{false, true}) {
							f: Retained_Builtin_Test
							if !retained_builtin_test_make(t, &f, "L(x)" if has_argument else "L()", .Identifier) {
								retained_builtin_test_destroy(&f)
								return
							}
							messages: [1]diagnostic.Message
							text: [256]u8
							sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
							input := retained_builtin_test_input(&f)
							input.diagnostics = &sink
							entries: [1]Builtin_Uncovered
							report := Uncovered_Report{builtins = entries[:]}
							result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Thread_Fence), &report)
							if has_argument {
								testing.expect_value(t, error, Error.Uncovered_Construct)
								testing.expect_value(t, sink.message_count, 0)
							} else {
								testing.expect_value(t, error, Error.None)
								testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
								if testing.expect_value(t, sink.message_count, 1) {
									testing.expect_value(t, messages[0].message, "Too few arguments for 'L', expected 1, got 0")
								}
							}
							retained_builtin_test_destroy(&f)
						}
					}
					testing.expect_value(t, messages[0].message, expected)
				}
			}
			retained_builtin_test_destroy(&f)
		}
	}
}
