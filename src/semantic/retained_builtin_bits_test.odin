package semantic

import "../syntax"
import "../source"
import "../target"
import "../diagnostic"
import "core:testing"

// Reference: m3builtin_bit_count_integer_like.
@(test)
retained_builtin_bit_counts_preserve_enum_and_bit_set :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{
		.Intrinsic_Count_Ones, .Intrinsic_Count_Zeros, .Intrinsic_Count_Leading_Zeros,
		.Intrinsic_Count_Trailing_Zeros, .Intrinsic_Count_Leading_Ones, .Intrinsic_Count_Trailing_Ones,
		.Intrinsic_Reverse_Bits,
	}) {
		for is_enum in ([2]bool{true, false}) {
			for constant in ([2]bool{false, true}) {
				f: Retained_Builtin_Test
				if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
				data := (^Retained_Checker_Data)(f.checker)
				base, _ := retained_typed_basic(f.artifact, .U8)
				type: Type_ID
				if is_enum {
					members, _ := artifact_scope(f.artifact, 0, .Block)
					type, _ = retained_enum_type(f.artifact, members, base, retained_builtin_test_input(&f).description)
					_, _ = retained_enum_add(f.artifact, type, 0, "One", exact_test_int("1"), false, {}, retained_builtin_test_input(&f).description, context.allocator)
					_ = retained_enum_finish(f.artifact, type)
				} else {
					type, _ = retained_range_bit_set(f.artifact, base, 0, 0, 6, retained_builtin_test_input(&f).description)
				}
				type, _ = artifact_distinct(f.artifact, type)
				operand := Retained_Operand{mode = .Variable, type = type}
				if constant {
					operand.mode = .Constant
					operand.exact, _ = retained_store_exact(data, 0, exact_test_int("1"))
				}
				_, _ = retained_universe_add(data, "x", .Variable, operand)
				entries: [1]Builtin_Uncovered
				report := Uncovered_Report{builtins = entries[:]}
				result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
				if constant && kind != .Intrinsic_Reverse_Bits {
					testing.expect_value(t, error, Error.Uncovered_Construct)
				} else if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Value)
					testing.expect_value(t, result.type, type)
				}
				retained_builtin_test_destroy(&f)
			}
		}
	}
}

// Reference: m3builtin_bit_count.
@(test)
retained_builtin_bit_counts_fold_with_selected_width :: proc(t: ^testing.T) {
	for example in ([?]struct{kind: Builtin_Kind, type: target.Basic_Kind, value, expected: string}{
		{.Intrinsic_Count_Ones, .U8, "255", "8"},
		{.Intrinsic_Count_Zeros, .U8, "1", "7"},
		{.Intrinsic_Count_Leading_Zeros, .U8, "1", "7"},
		{.Intrinsic_Count_Trailing_Zeros, .U8, "8", "3"},
		{.Intrinsic_Count_Leading_Ones, .U8, "255", "8"},
		{.Intrinsic_Count_Trailing_Ones, .U8, "3", "2"},
		{.Intrinsic_Count_Ones, .I8, "-1", "1"},
		{.Intrinsic_Count_Ones, .U128, "1267650600228229401496703205376", "1"},
		{.Intrinsic_Count_Leading_Zeros, .U128, "1267650600228229401496703205376", "27"},
		{.Intrinsic_Count_Trailing_Zeros, .U128, "0", "128"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, example.type)
		exact, _ := retained_store_exact(data, 0, exact_test_int(example.value))
		_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = type, exact = exact})
		report: Uncovered_Report
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.type, type)
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, 4}})
			if testing.expect(t, result.exact != 0) {
				testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, example.expected)
			}

			// Reference: m3builtin_bit_count_bad_scalar and m3builtin_bit_count_bad_simd.
			@(test)
			retained_builtin_bit_counts_report_float_types :: proc(t: ^testing.T) {
				for simd in ([2]bool{false, true}) {
					f: Retained_Builtin_Test
					if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
					data := (^Retained_Checker_Data)(f.checker)
					type, _ := retained_typed_basic(f.artifact, .F32)
					if simd {type, _ = retained_simd_type(f.artifact, type, 4)}
					_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
					entries: [1]Builtin_Uncovered
					report := Uncovered_Report{builtins = entries[:]}
					input := retained_builtin_test_input(&f)
					kind := Builtin_Kind.Intrinsic_Reverse_Bits if simd else Builtin_Kind.Intrinsic_Count_Ones
					_, error := check_retained_builtin(input, Builtin_ID(kind), &report)
					testing.expect_value(t, error, Error.Uncovered_Construct)
					messages: [1]diagnostic.Message
					text: [256]u8
					sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
					input.diagnostics = &sink
					result, checked := check_retained_builtin(input, Builtin_ID(kind), &report)
					testing.expect_value(t, checked, Error.None)
					testing.expect_value(t, result.mode, Addressing_Mode.Value)
					testing.expect_value(t, result.type, type)
					if testing.expect_value(t, sink.message_count, 1) {
						expected := "#simd values passed to 'reverse_bits' must have an element of an integer-like type (integer, boolean, enum, bit_set), got #simd[4]f32" if simd else
						            "Values passed to 'count_ones' must be an integer-like type (integer, boolean, enum, bit_set), got f32"
						testing.expect_value(t, messages[0].message, expected)
						testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
						testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
					}
					retained_builtin_test_destroy(&f)
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

@(test)
retained_builtin_bit_counts_preserve_runtime_result_type :: proc(t: ^testing.T) {
	for example in ([?]struct{kind: Builtin_Kind, type: target.Basic_Kind, constant: bool}{
		{.Intrinsic_Count_Ones, .U32, false},
		{.Intrinsic_Count_Zeros, .Bool, true},
		{.Intrinsic_Reverse_Bits, .U32, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, example.type)
		if example.type == .U32 {type, _ = artifact_distinct(f.artifact, type)}
		operand := Retained_Operand{mode = .Variable, type = type}
		if example.constant {
			operand.mode = .Constant
			value := exact_test_int("7") if example.type == .U32 else exact_bool(true)
			operand.exact, _ = retained_store_exact(data, 0, value)
		}

		// Reference: m3builtin_bit_count_simd.
		@(test)
		retained_builtin_bit_counts_preserve_simd_type :: proc(t: ^testing.T) {
			for kind in ([?]Builtin_Kind{
				.Intrinsic_Count_Ones, .Intrinsic_Count_Zeros, .Intrinsic_Count_Leading_Zeros,
				.Intrinsic_Count_Trailing_Zeros, .Intrinsic_Count_Leading_Ones,
				.Intrinsic_Count_Trailing_Ones, .Intrinsic_Reverse_Bits,
			}) {
				for element_kind in ([?]target.Basic_Kind{.U32, .Bool, .F32}) {
					f: Retained_Builtin_Test
					if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
					data := (^Retained_Checker_Data)(f.checker)
					element, _ := retained_typed_basic(f.artifact, element_kind)
					vector, _ := retained_simd_type(f.artifact, element, 4)
					_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = vector})
					entries: [1]Builtin_Uncovered
					report := Uncovered_Report{builtins = entries[:]}
					result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
					if element_kind == .F32 {
						testing.expect_value(t, error, Error.Uncovered_Construct)
					} else if testing.expect_value(t, error, Error.None) {
						testing.expect_value(t, result.type, vector)
						testing.expect_value(t, result.mode, Addressing_Mode.Value)
					}
					retained_builtin_test_destroy(&f)
				}
			}
		}
		_, _ = retained_universe_add(data, "x", .Variable, operand)
		report: Uncovered_Report
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, type)
			testing.expect_value(t, result.exact, Exact_ID(0))
		}
		retained_builtin_test_destroy(&f)
	}
}
