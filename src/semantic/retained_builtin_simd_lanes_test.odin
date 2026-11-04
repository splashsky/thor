package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_simd_lanes_comparisons.
@(test)
retained_builtin_simd_lanes_comparisons_check_element_domains :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Intrinsic_SIMD_Lanes_Eq, .Intrinsic_SIMD_Lanes_Lt, .Intrinsic_SIMD_Lanes_Le, .Intrinsic_SIMD_Lanes_Gt, .Intrinsic_SIMD_Lanes_Ge}) {
		for basic in ([?]target.Basic_Kind{.Bool, .I16, .F32}) {
			f: Retained_Builtin_Test
			if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
			data := (^Retained_Checker_Data)(f.checker)
			element, _ := retained_typed_basic(f.artifact, basic)
			vector, _ := retained_simd_type(f.artifact, element, 4)
			for name in ([2]string{"x", "y"}) {
				_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = vector})
			}
			entries: [1]Builtin_Uncovered
			report := Uncovered_Report{builtins = entries[:]}
			result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
			if basic == .Bool && kind != .Intrinsic_SIMD_Lanes_Eq {
				testing.expect_value(t, error, Error.Uncovered_Construct)
			} else if testing.expect_value(t, error, Error.None) {
				mask_kind: target.Basic_Kind = .U8
				if basic == .I16 {mask_kind = .U16}
				if basic == .F32 {mask_kind = .U32}
				mask_element, _ := retained_typed_basic(f.artifact, mask_kind)
				expected, _ := retained_simd_type(f.artifact, mask_element, 4)
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				same, same_error := types_equal(f.artifact, result.type, expected)
				testing.expect_value(t, same_error, Error.None)
				testing.expect(t, same)
			}
			retained_builtin_test_destroy(&f)
		}
	}
}

// Reference: m3builtin_simd_lanes_ne.
@(test)
retained_builtin_simd_lanes_ne_checks_mask_types :: proc(t: ^testing.T) {
	for example in ([?]struct {element, mask: target.Basic_Kind, count: u64, named: bool}{
		{.U8, .U8, 8, false}, {.I16, .U16, 4, false}, {.F32, .U32, 4, false},
		{.F64, .U64, 2, false}, {.Bool, .U8, 8, false}, {.U16, .U16, 4, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, example.element)
		if example.named {element, _ = artifact_distinct(f.artifact, element)}
		vector, _ := retained_simd_type(f.artifact, element, example.count)
		for name in ([2]string{"x", "y"}) {
			_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = vector})
		}
		result_element, _ := retained_typed_basic(f.artifact, example.mask)
		expected, _ := retained_simd_type(f.artifact, result_element, example.count)
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Ne), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			same, same_error := types_equal(f.artifact, result.type, expected)
			testing.expect_value(t, same_error, Error.None)
			testing.expect(t, same)
		}
		retained_builtin_test_destroy(&f)
	}
}

@(test)
retained_builtin_simd_lanes_ne_defers_mismatched_operands :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_simd_test_make(t, &f, 1) {return}
	data := (^Retained_Checker_Data)(f.checker)
	element, _ := retained_typed_basic(f.artifact, .U8)
	x, _ := retained_simd_type(f.artifact, element, 4)
	y, _ := retained_simd_type(f.artifact, element, 8)
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = x})
	_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = y})
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Ne), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}

@(test)
retained_builtin_simd_lanes_ne_defers_distinct_vector :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_simd_test_make(t, &f, 1) {return}
	data := (^Retained_Checker_Data)(f.checker)
	element, _ := retained_typed_basic(f.artifact, .U8)
	vector, _ := retained_simd_type(f.artifact, element, 4)
	named, _ := artifact_distinct(f.artifact, vector)
	for name in ([2]string{"x", "y"}) {
		_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = named})
	}
	entries: [4]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	for kind in ([4]Builtin_Kind{.Intrinsic_SIMD_Lanes_Ne, .Intrinsic_SIMD_Bit_Xor, .Intrinsic_SIMD_Shl, .Intrinsic_SIMD_Shr}) {
		_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
}
