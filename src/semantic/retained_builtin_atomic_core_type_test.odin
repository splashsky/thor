package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_atomic_explicit_core_types and its wrapped form.
@(test)
retained_builtin_atomic_explicit_accepts_enum_and_bit_field :: proc(t: ^testing.T) {
	for is_enum in ([2]bool{true, false}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		intrinsics, _ := artifact_scope(f.artifact, f.scope, .Package)
		description := target.windows_amd64()
		metadata := Retained_Intrinsics_Metadata{target_known = true, description = description, atomic_memory_order_known = true}
		if !testing.expect_value(t, retained_initialize_intrinsics(f.checker, intrinsics, metadata), Error.None) {
			retained_builtin_test_destroy(&f); return
		}
		backing, _ := retained_typed_basic(f.artifact, .U16)
		element: Type_ID
		if is_enum {
			members, _ := artifact_scope(f.artifact, 0, .Block)
			element, _ = retained_enum_type(f.artifact, members, backing, description)
			_, _ = retained_enum_add(f.artifact, element, 0, "One", exact_test_int("1"), false, {}, description, context.allocator)
			_ = retained_enum_finish(f.artifact, element)
		} else {
			fields := [1]Retained_Bit_Field{{"field", backing, 3, {}}}
			element, _ = retained_bit_field_type(f.artifact, backing, fields[:], description)
		}
		element, _ = artifact_distinct(f.artifact, element)
		pointer, _ := artifact_pointer(f.artifact, element)
		_, order_type, _ := retained_intrinsics_atomic_memory_order(f.checker)
		order, _ := retained_store_exact(data, 0, exact_test_int("2"))
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
		_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = order_type, exact = order})
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Load_Explicit), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, element)
			testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Atomic_Load)
		}
		retained_builtin_test_destroy(&f)
	}
}
