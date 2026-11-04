package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_sqrt_runtime and m3builtin_sqrt_runtime_wrapped.
@(test)
retained_builtin_sqrt_runtime_float_types :: proc(t: ^testing.T) {
	for example in ([?]struct {basic: target.Basic_Kind, named, simd, constant, accepted: bool}{
		{.F32, true, false, false, true},
		{.F64, false, true, false, true},
		{.F32, true, true, false, true},
		{.F32be, false, false, false, false},
		{.I32, false, false, false, false},
		{.F64, false, false, true, false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, example.basic)
		if example.named {type, _ = artifact_distinct(f.artifact, type)}
		if example.simd {type, _ = retained_simd_type(f.artifact, type, 4)}
		mode := Addressing_Mode.Variable
		kind := Symbol_Kind.Variable
		exact: Exact_ID
		if example.constant {
			mode, kind = .Constant, .Constant
			exact, _ = retained_store_exact(data, 0, Exact_Value{kind = .Float, components = {{kind = .Float, float = 4}, {}, {}, {}}})
		}
		_, add_error := retained_universe_add(data, "x", kind, {mode = mode, type = type, exact = exact})
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Sqrt), &report)
		if example.accepted {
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
