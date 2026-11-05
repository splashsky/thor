package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_atomic_explicit_bit_set and its wrapped form.
@(test)
retained_builtin_atomic_explicit_accepts_bit_set_pointees :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Intrinsic_Atomic_Load_Explicit, .Intrinsic_Atomic_Store_Explicit, .Intrinsic_Atomic_Exchange_Explicit}) {
		f: Retained_Builtin_Test
		count := 1 if kind == .Intrinsic_Atomic_Load_Explicit else 2
		if !retained_builtin_simd_test_make(t, &f, count, count == 2) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		intrinsics, _ := artifact_scope(f.artifact, f.scope, .Package)
		description := target.windows_amd64()
		metadata := Retained_Intrinsics_Metadata{target_known = true, description = description, atomic_memory_order_known = true}
		if !testing.expect_value(t, retained_initialize_intrinsics(f.checker, intrinsics, metadata), Error.None) {
			retained_builtin_test_destroy(&f); return
		}
		element, _ := retained_typed_basic(f.artifact, .Int)
		backing, _ := retained_typed_basic(f.artifact, .U8)
		set, _ := retained_range_bit_set(f.artifact, element, backing, 0, 6, description)
		set, _ = artifact_distinct(f.artifact, set)
		pointer, _ := artifact_pointer(f.artifact, set)
		_, order_type, _ := retained_intrinsics_atomic_memory_order(f.checker)
		order, _ := retained_store_exact(data, 0, exact_test_int("5"))
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
		if count == 2 {
			_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = set})
			_, _ = retained_universe_add(data, "z", .Constant, {mode = .Constant, type = order_type, exact = order})
		} else {
			_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = order_type, exact = order})
		}
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
		if testing.expect_value(t, error, Error.None) {
			if kind == .Intrinsic_Atomic_Store_Explicit {
				testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Atomic_Store)
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.type, set)
				effect := Retained_Intrinsic_Effect.Atomic_Load if count == 1 else .Atomic_Read_Modify_Write
				testing.expect_value(t, result.intrinsic_effect, effect)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
