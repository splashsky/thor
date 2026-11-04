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
		{.F32, true, false, true, true},
		{.F32be, false, false, false, false},
		{.I32, false, false, false, false},
		{.F64, false, false, true, true},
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
				expected_mode := Addressing_Mode.Value
				if example.constant {expected_mode = .Constant}
				testing.expect_value(t, result.mode, expected_mode)
				testing.expect_value(t, result.type, type)
				if example.constant {
					testing.expect_value(t, data.values[int(result.exact)-1].value.components[0].float, f64(2))
				}
			}

			// Reference: m3builtin_sqrt_constant and m3builtin_sqrt_constant_wrapped.
			@(test)
			retained_sqrt_positive_float_rounding :: proc(t: ^testing.T) {
				for example in ([?]struct {input, output: u64}{
					{0, 0},
					{0x8000000000000000, 0x8000000000000000},
					{1, 0x1e60000000000000},
					{0x0010000000000000, 0x2000000000000000},
					{0x4000000000000000, 0x3ff6a09e667f3bcd},
					{0x7fefffffffffffff, 0x5fefffffffffffff},
					{0x7ff0000000000000, 0x7ff0000000000000},
				}) {
					result, ok := retained_sqrt_positive_float(transmute(f64)example.input)
					testing.expect(t, ok)
					testing.expect_value(t, transmute(u64)result, example.output)
				}
				for input in ([?]u64{0xbff0000000000000, 0xfff0000000000000, 0x7ff8000000000000}) {
					_, ok := retained_sqrt_positive_float(transmute(f64)input)
					testing.expect(t, !ok)
				}
			}
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_sqrt_negative and its wrapped variant.
@(test)
retained_builtin_sqrt_negative_uses_proven_float_environment :: proc(t: ^testing.T) {
	for bits in ([?]u64{0xbff0000000000000, 0xfff0000000000000}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, .F64)
		exact, _ := retained_store_exact(data, 0, Exact_Value{
			kind = .Float, components = {{kind = .Float, float = transmute(f64)bits}, {}, {}, {}},
		})
		_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = type, exact = exact})
		input := retained_builtin_test_input(&f)
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		_, unknown_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Sqrt), &report)
		testing.expect_value(t, unknown_error, Error.Uncovered_Construct)
		input.sqrt_negative_nan_bits = 0xfff8000000000000
		report = Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Sqrt), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			testing.expect_value(t, result.type, type)
			if testing.expect(t, result.exact != 0) {
				testing.expect_value(t, transmute(u64)data.values[int(result.exact) - 1].value.components[0].float, input.sqrt_negative_nan_bits)
			}
		}

		// Reference: m3builtin_sqrt_nan and its wrapped variant.
		@(test)
		retained_builtin_sqrt_nan_uses_proven_float_environment :: proc(t: ^testing.T) {
			for bits in ([?]u64{0x7ff8000000000123, 0xfff8000000000456, 0x7ff0000000000789}) {
				f: Retained_Builtin_Test
				if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
				data := (^Retained_Checker_Data)(f.checker)
				type, _ := retained_typed_basic(f.artifact, .F64)
				exact, _ := retained_store_exact(data, 0, Exact_Value{
					kind = .Float, components = {{kind = .Float, float = transmute(f64)bits}, {}, {}, {}},
				})
				_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = type, exact = exact})
				input := retained_builtin_test_input(&f)
				entries: [1]Builtin_Uncovered
				report := Uncovered_Report{builtins = entries[:]}
				_, unknown_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Sqrt), &report)
				testing.expect_value(t, unknown_error, Error.Uncovered_Construct)
				input.sqrt_quiets_nan_preserving_bits = true
				report = Uncovered_Report{builtins = entries[:]}
				result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Sqrt), &report)
				if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Constant)
					testing.expect_value(t, result.type, type)
					if testing.expect(t, result.exact != 0) {
						testing.expect_value(t, transmute(u64)data.values[int(result.exact) - 1].value.components[0].float, bits | 0x0008000000000000)
					}
				}
				retained_builtin_test_destroy(&f)
			}
		}
		input.sqrt_negative_nan_bits = 0x7ff0000000000000
		_, invalid_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Sqrt), &report)
		testing.expect_value(t, invalid_error, Error.Invalid_Value)
		retained_builtin_test_destroy(&f)
	}
}
