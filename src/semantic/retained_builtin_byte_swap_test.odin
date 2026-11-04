package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3builtin_byte_swap_integer_like and m3builtin_byte_swap_small_enum.
@(test)
retained_builtin_byte_swap_preserves_enum_and_bit_set :: proc(t: ^testing.T) {
	for is_enum in ([2]bool{true, false}) {
		for basic in ([2]target.Basic_Kind{.U8, .U16}) {
			for constant in ([2]bool{false, true}) {
				f: Retained_Builtin_Test
				if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
				data := (^Retained_Checker_Data)(f.checker)
				base, _ := retained_typed_basic(f.artifact, basic)
				type: Type_ID
				if is_enum {
					members, _ := artifact_scope(f.artifact, 0, .Block)
					type, _ = retained_enum_type(f.artifact, members, base, retained_builtin_test_input(&f).description)
					_, _ = retained_enum_add(f.artifact, type, 0, "One", exact_test_int("1"), false, {}, retained_builtin_test_input(&f).description, context.allocator)
					_ = retained_enum_finish(f.artifact, type)
				} else {
					type, _ = retained_range_bit_set(f.artifact, base, base, 0, 6, retained_builtin_test_input(&f).description)
				}
				operand := Retained_Operand{mode = .Variable, type = type}
				if constant {
					operand.mode = .Constant
					operand.exact, _ = retained_store_exact(data, 0, exact_test_int("1"))
				}
				_, _ = retained_universe_add(data, "x", .Variable, operand)
				entries: [1]Builtin_Uncovered
				report := Uncovered_Report{builtins = entries[:]}
				result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Byte_Swap), &report)
				if basic == .U8 {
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

// Reference: m3builtin_byte_swap and m3builtin_byte_swap_small.
@(test)
retained_builtin_byte_swap_checks_scalar_extent :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: target.Basic_Kind, named: bool, message: string}{
		{.U32, true, ""},
		{.F32, false, ""},
		{.U8, false, "Type passed to 'byte_swap' must be at least 2 bytes, got u8 with size of 1"},
		{.Byte, false, "Type passed to 'byte_swap' must be at least 2 bytes, got u8 with size of 1"},
		{.Bool, false, "Type passed to 'byte_swap' must be at least 2 bytes, got bool with size of 1"},
		{.B8, false, "Type passed to 'byte_swap' must be at least 2 bytes, got b8 with size of 1"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, example.kind)
		if example.named {type, _ = artifact_distinct(f.artifact, type)}
		_, add_error := retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Byte_Swap), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.type, type)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, 4}})
			if example.message == "" {
				testing.expect_value(t, sink.message_count, 0)
			} else if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_byte_swap.
@(test)
retained_builtin_byte_swap_defaults_untyped_value :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(7)", .Integer) {return}
	input := retained_builtin_test_input(&f)
	spelling := "L(7)"
	input.number_reader = {user_data = &spelling, decode = retained_conditional_test_number}
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Byte_Swap), &report)
	if !testing.expect_value(t, error, Error.None) {return}
	basic, basic_error := retained_basic_info(f.artifact, result.type)
	testing.expect_value(t, basic_error, Error.None)
	testing.expect_value(t, basic.typed, target.Basic_Kind.Int)
	testing.expect_value(t, result.mode, Addressing_Mode.Value)
	testing.expect_value(t, result.exact, Exact_ID(0))
}

// Reference: m3builtin_byte_swap_simd.
@(test)
retained_builtin_byte_swap_preserves_simd_type :: proc(t: ^testing.T) {
	for kind in ([?]target.Basic_Kind{.U8, .U32, .Bool, .F32}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, kind)
		vector, _ := retained_simd_type(f.artifact, element, 4)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = vector})
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Byte_Swap), &report)
		if kind == .F32 {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			messages: [1]diagnostic.Message
			text: [192]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input := retained_builtin_test_input(&f)
			input.diagnostics = &sink
			result, error = check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Byte_Swap), &report)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.type, vector)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "#simd values passed to 'byte_swap' must have an element of an integer-like type (integer, boolean, enum, bit_set), got #simd[4]f32")
				testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
			}
		} else if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.type, vector)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
		}
		retained_builtin_test_destroy(&f)
	}
}
