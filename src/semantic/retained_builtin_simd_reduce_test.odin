package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_simd_reduce_minmax and m3builtin_simd_reduce_numeric.
@(test)
retained_builtin_simd_reduce_minmax_preserves_numeric_element :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{
		.Intrinsic_SIMD_Reduce_Min, .Intrinsic_SIMD_Reduce_Max,
		.Intrinsic_SIMD_Reduce_Add_Bisect, .Intrinsic_SIMD_Reduce_Mul_Bisect,
		.Intrinsic_SIMD_Reduce_Add_Ordered, .Intrinsic_SIMD_Reduce_Mul_Ordered,
		.Intrinsic_SIMD_Reduce_Add_Pairs, .Intrinsic_SIMD_Reduce_Mul_Pairs,
	}) {
		for example in ([?]struct {basic: target.Basic_Kind, named: bool, accepted: bool}{
			{.I32, true, true}, {.F32, false, true}, {.Bool, false, false},
		}) {
			f: Retained_Builtin_Test
			if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
			data := (^Retained_Checker_Data)(f.checker)
			element, _ := retained_typed_basic(f.artifact, example.basic)
			if example.named {element, _ = artifact_distinct(f.artifact, element)}
			vector, _ := retained_simd_type(f.artifact, element, 4)
			_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = vector})
			entries: [1]Builtin_Uncovered
			report := Uncovered_Report{builtins = entries[:]}
			result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
			if example.accepted {
				if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Value)
					testing.expect_value(t, result.type, element)
				}
			} else {
				testing.expect_value(t, error, Error.Uncovered_Construct)
			}
			retained_builtin_test_destroy(&f)
		}
	}
}

// Reference: m3builtin_simd_reduce_or.
@(test)
retained_builtin_simd_reduce_or_preserves_element_type :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: target.Basic_Kind, named: bool}{
		{.I32, false}, {.Bool, false}, {.U16, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, example.kind)
		if example.named {element, _ = artifact_distinct(f.artifact, element)}
		vector, _ := retained_simd_type(f.artifact, element, 4)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = vector})
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Or), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, element)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_simd_reduce_bitwise.
@(test)
retained_builtin_simd_reduce_bitwise_checks_elements :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Intrinsic_SIMD_Reduce_And, .Intrinsic_SIMD_Reduce_Xor}) {
		for example in ([?]struct {basic: target.Basic_Kind, named, valid: bool}{
			{.U16, true, true}, {.Bool, false, true}, {.F32, false, false},
		}) {
			f: Retained_Builtin_Test
			if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
			data := (^Retained_Checker_Data)(f.checker)
			element, _ := retained_typed_basic(f.artifact, example.basic)
			if example.named {element, _ = artifact_distinct(f.artifact, element)}
			vector, _ := retained_simd_type(f.artifact, element, 4)
			_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = vector})
			entries: [1]Builtin_Uncovered
			report := Uncovered_Report{builtins = entries[:]}
			result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
			if example.valid {
				if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Value)
					testing.expect_value(t, result.type, element)
				}
			} else {
				testing.expect_value(t, error, Error.Uncovered_Construct)
			}
			retained_builtin_test_destroy(&f)
		}
	}
}

@(test)
retained_builtin_simd_reduce_or_defers_float :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_simd_test_make(t, &f, 0) {return}
	data := (^Retained_Checker_Data)(f.checker)
	element, _ := retained_typed_basic(f.artifact, .F32)
	vector, _ := retained_simd_type(f.artifact, element, 4)
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = vector})
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Or), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}

@(test)
retained_builtin_simd_reduce_or_defers_distinct_vector :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_simd_test_make(t, &f, 0) {return}
	data := (^Retained_Checker_Data)(f.checker)
	element, _ := retained_typed_basic(f.artifact, .U8)
	vector, _ := retained_simd_type(f.artifact, element, 4)
	named, _ := artifact_distinct(f.artifact, vector)
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = named})
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Or), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
