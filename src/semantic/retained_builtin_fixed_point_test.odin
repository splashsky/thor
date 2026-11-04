package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_fixed_point and m3builtin_fixed_point_bad_scale.
@(test)
retained_builtin_fixed_point_checks_scale_and_width :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Intrinsic_Fixed_Point_Mul, .Intrinsic_Fixed_Point_Div, .Intrinsic_Fixed_Point_Mul_Sat, .Intrinsic_Fixed_Point_Div_Sat}) {
		for example in ([?]struct {basic: target.Basic_Kind, scale: string, valid: bool}{
			{.I16, "1", true}, {.I16, "16", true}, {.I16, "0", false},
			{.I16, "17", false}, {.I64, "1", false}, {.F32, "1", false},
		}) {
			f: Retained_Builtin_Test
			if !retained_builtin_simd_test_make(t, &f, 2, true) {retained_builtin_test_destroy(&f); return}
			data := (^Retained_Checker_Data)(f.checker)
			type, _ := retained_typed_basic(f.artifact, example.basic)
			for name in ([2]string{"x", "y"}) {
				_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = type})
			}

			@(test)
			retained_builtin_fixed_point_converts_untyped_operand :: proc(t: ^testing.T) {
				for left in ([2]bool{true, false}) {
					f: Retained_Builtin_Test
					if !retained_builtin_simd_test_make(t, &f, 2, true) {retained_builtin_test_destroy(&f); return}
					data := (^Retained_Checker_Data)(f.checker)
					type, _ := retained_typed_basic(f.artifact, .I16)
					untyped, _ := retained_untyped_basic(f.artifact, .Integer)
					exact, _ := retained_store_exact(data, 0, exact_test_int("2"))
					constant := Retained_Operand{mode = .Constant, type = untyped, exact = exact}
					variable := Retained_Operand{mode = .Variable, type = type}
					_, _ = retained_universe_add(data, "x", .Variable, constant if left else variable)
					_, _ = retained_universe_add(data, "y", .Variable, variable if left else constant)
					_, _ = retained_universe_add(data, "z", .Constant, constant)
					entries: [1]Builtin_Uncovered
					report := Uncovered_Report{builtins = entries[:]}
					result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Mul), &report)
					if testing.expect_value(t, error, Error.None) {
						testing.expect_value(t, result.mode, Addressing_Mode.Value)
						testing.expect_value(t, result.type, type)
					}

					// Reference: m3builtin_fixed_point_named.
					@(test)
					retained_builtin_fixed_point_preserves_distinct_integer :: proc(t: ^testing.T) {
						f: Retained_Builtin_Test
						defer retained_builtin_test_destroy(&f)
						if !retained_builtin_simd_test_make(t, &f, 2, true) {return}
						data := (^Retained_Checker_Data)(f.checker)
						base, _ := retained_typed_basic(f.artifact, .I16)
						type, _ := artifact_distinct(f.artifact, base)
						for name in ([2]string{"x", "y"}) {
							_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = type})
						}
						untyped, _ := retained_untyped_basic(f.artifact, .Integer)
						exact, _ := retained_store_exact(data, 0, exact_test_int("8"))
						_, _ = retained_universe_add(data, "z", .Constant, {mode = .Constant, type = untyped, exact = exact})
						entries: [1]Builtin_Uncovered
						report := Uncovered_Report{builtins = entries[:]}
						for kind in ([?]Builtin_Kind{.Intrinsic_Fixed_Point_Mul, .Intrinsic_Fixed_Point_Div, .Intrinsic_Fixed_Point_Mul_Sat, .Intrinsic_Fixed_Point_Div_Sat}) {
							result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
							if testing.expect_value(t, error, Error.None) {
								testing.expect_value(t, result.mode, Addressing_Mode.Value)
								testing.expect_value(t, result.type, type)
							}
						}
					}
					retained_builtin_test_destroy(&f)
				}
			}
			untyped, _ := retained_untyped_basic(f.artifact, .Integer)
			exact, _ := retained_store_exact(data, 0, exact_test_int(example.scale))
			_, _ = retained_universe_add(data, "z", .Constant, {mode = .Constant, type = untyped, exact = exact})
			entries: [1]Builtin_Uncovered
			report := Uncovered_Report{builtins = entries[:]}
			result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
			if example.valid {
				if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Value)
					testing.expect_value(t, result.type, type)
				}
			} else {
				testing.expect_value(t, error, Error.Uncovered_Construct)
			}
			retained_builtin_test_destroy(&f)
		}
	}
}
