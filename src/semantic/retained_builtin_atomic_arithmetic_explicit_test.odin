package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3builtin_atomic_arithmetic_explicit and its order and type cases.
@(test)
retained_builtin_atomic_explicit_arithmetic_checks_order :: proc(t: ^testing.T) {
	for example in ([?]struct {name: string, element: target.Basic_Kind, order, message: string, invalid, variable: bool}{
		{"atomic_add_explicit", .I32, "0", "", false, false},
		{"atomic_sub_explicit", .I32, "1", "", false, false},
		{"atomic_and_explicit", .Bool, "2", "", false, false},
		{"atomic_nand_explicit", .I8, "3", "", false, false},
		{"atomic_or_explicit", .U16le, "4", "", false, false},
		{"atomic_xor_explicit", .I16, "5", "", false, false},
		{"atomic_add_explicit", .F32, "6", "Illegal Atomic_Memory_Order value, got 6", true, false},
		{"atomic_sub_explicit", .F32, "0", "Expected an integer type for 'atomic_sub_explicit', got f32", false, false},
		{"atomic_or_explicit", .U32be, "5", "Expected an integer type of the same platform endianness for 'atomic_or_explicit', got u32be", false, false},
		{"atomic_xor_explicit", .I32, "0", "Expected a constant Atomic_Memory_Order value for 'atomic_xor_explicit', got Atomic_Memory_Order", true, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 2, true) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		intrinsics, _ := artifact_scope(f.artifact, f.scope, .Package)
		metadata := Retained_Intrinsics_Metadata{target_known = true, description = target.windows_amd64(), atomic_memory_order_known = true}
		if !testing.expect_value(t, retained_initialize_intrinsics(f.checker, intrinsics, metadata), Error.None) {
			retained_builtin_test_destroy(&f); return
		}
		symbol, exported, lookup_error := lookup_package_member(f.artifact, intrinsics, example.name)
		if !testing.expect(t, lookup_error == .None && exported) {retained_builtin_test_destroy(&f); return}
		builtin, builtin_error := retained_intrinsics_operand(f.checker, symbol)
		if !testing.expect_value(t, builtin_error, Error.None) {retained_builtin_test_destroy(&f); return}
		element, _ := retained_typed_basic(f.artifact, example.element)
		pointer, _ := artifact_pointer(f.artifact, element)
		_, order_type, _ := retained_intrinsics_atomic_memory_order(f.checker)
		order, _ := retained_store_exact(data, 0, exact_test_int(example.order))
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
		_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = element})
		order_mode := Addressing_Mode.Variable if example.variable else Addressing_Mode.Constant
		order_kind := Symbol_Kind.Variable if example.variable else Symbol_Kind.Constant
		_, _ = retained_universe_add(data, "z", order_kind, {mode = order_mode, type = order_type, exact = order})
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, builtin.builtin, &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid if example.invalid else Addressing_Mode.Value)
			if example.message == "" {
				testing.expect_value(t, result.type, element)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Atomic_Read_Modify_Write)
				testing.expect_value(t, sink.message_count, 0)
			} else if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				expected_span := source.Span{1, 6, 7} if example.invalid else source.Span{1, 2, 3}
				testing.expect_value(t, messages[0].primary, expected_span)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
