package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3builtin_overflow_mixed_untyped.
@(test)
retained_builtin_overflow_promotes_mixed_untyped_diagnostics :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Intrinsic_Overflow_Add, .Intrinsic_Overflow_Sub, .Intrinsic_Overflow_Mul}) {
		for example in ([?]struct {float_first, rune: bool}{
			{true, false}, {false, false}, {true, true}, {false, true},
		}) {
			f: Retained_Builtin_Test
			if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
			data := (^Retained_Checker_Data)(f.checker)
			integer, _ := retained_untyped_basic(f.artifact, .Rune if example.rune else .Integer)
			float, _ := retained_untyped_basic(f.artifact, .Float)
			integer_value, _ := retained_store_exact(data, 0, exact_test_int("1"))
			float_value, _ := retained_store_exact(data, 0, exact_test_int("2"))
			a := Retained_Operand{mode = .Constant, type = integer, exact = integer_value}
			b := Retained_Operand{mode = .Constant, type = float, exact = float_value}
			_, _ = retained_universe_add(data, "x", .Constant, b if example.float_first else a)
			_, _ = retained_universe_add(data, "y", .Constant, a if example.float_first else b)
			input := retained_builtin_test_input(&f)
			messages: [1]diagnostic.Message
			text: [128]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input.diagnostics = &sink
			report: Uncovered_Report
			result, error := check_retained_builtin(input, Builtin_ID(kind), &report)
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				if testing.expect_value(t, sink.message_count, 1) {
					message := "Expected a typed integer for 'overflow_add', got untyped float"
					if kind == .Intrinsic_Overflow_Sub {message = "Expected a typed integer for 'overflow_sub', got untyped float"}
					if kind == .Intrinsic_Overflow_Mul {message = "Expected a typed integer for 'overflow_mul', got untyped float"}
					if example.rune {
						message = "Expected a typed integer for 'overflow_add', got untyped rune"
						if kind == .Intrinsic_Overflow_Sub {message = "Expected a typed integer for 'overflow_sub', got untyped rune"}
						if kind == .Intrinsic_Overflow_Mul {message = "Expected a typed integer for 'overflow_mul', got untyped rune"}
					}
					testing.expect_value(t, messages[0].message, message)
				}
			}
			retained_builtin_test_destroy(&f)
		}
	}
}

// Reference: m3builtin_intrinsic_overflow.
@(test)
retained_builtin_overflow_returns_value_and_boolean_tuple :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, typed: target.Basic_Kind, x_untyped, y_untyped: bool}{
		{.Intrinsic_Overflow_Add, .I32, false, false},
		{.Intrinsic_Overflow_Sub, .U64, false, true},
		{.Intrinsic_Overflow_Mul, .Int, true, false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		typed, _ := retained_typed_basic(f.artifact, example.typed)
		untyped, _ := retained_untyped_basic(f.artifact, .Integer)
		exact, _ := retained_store_exact(data, 0, exact_test_int("2"))
		for item in ([2]struct {name: string, untyped: bool}{{"x", example.x_untyped}, {"y", example.y_untyped}}) {
			operand := Retained_Operand{mode = .Value, type = typed}
			if item.untyped {operand = {mode = .Constant, type = untyped, exact = exact}}
			_, _ = retained_universe_add(data, item.name, .Variable, operand)
		}
		report: Uncovered_Report
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			count, count_error := tuple_count(f.artifact, result.type)
			testing.expect_value(t, count_error, Error.None)
			testing.expect_value(t, count, 2)
			first, first_error := tuple_element(f.artifact, result.type, 0)
			second, second_error := tuple_element(f.artifact, result.type, 1)
			testing.expect_value(t, first_error, Error.None)
			testing.expect_value(t, second_error, Error.None)
			testing.expect_value(t, first, typed)
			basic, basic_error := retained_basic_info(f.artifact, second)
			testing.expect_value(t, basic_error, Error.None)
			testing.expect_value(t, basic.typed, target.Basic_Kind.Bool)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_intrinsic_overflow_untyped, m3builtin_intrinsic_overflow_float,
// m3builtin_intrinsic_overflow_endian, and m3builtin_intrinsic_overflow_mismatch.
@(test)
retained_builtin_overflow_reports_basic_domain_errors :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, x, y: target.Basic_Kind, untyped: bool, message: string}{
		{.Intrinsic_Overflow_Add, .Invalid, .Invalid, true, "Expected a typed integer for 'overflow_add', got untyped integer"},
		{.Intrinsic_Overflow_Mul, .F32, .F32, false, "Expected an integer for 'overflow_mul', got f32"},
		{.Intrinsic_Overflow_Add, .U32be, .U32be, false, "Expected an integer type of the same platform endianness for 'overflow_add', got u32be"},
		{.Intrinsic_Overflow_Sub, .I32, .U32, false, "Mismatched types for 'overflow_sub', got i32 vs u32"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		for item in ([2]struct {name: string, kind: target.Basic_Kind}{{"x", example.x}, {"y", example.y}}) {
			type: Type_ID
			operand := Retained_Operand{mode = .Value}
			if example.untyped {
				type, _ = retained_untyped_basic(f.artifact, .Integer)
				exact, _ := retained_store_exact(data, 0, exact_test_int("2"))
				operand.mode, operand.exact = .Constant, exact
			} else {
				type, _ = retained_typed_basic(f.artifact, item.kind)
			}
			operand.type = type
			_, _ = retained_universe_add(data, item.name, .Variable, operand)
		}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_intrinsic_overflow.
@(test)
retained_builtin_overflow_defers_tuple_arguments :: proc(t: ^testing.T) {
	for tuple_first in ([2]bool{true, false}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		tuple, _ := artifact_tuple(f.artifact, []Tuple_Element{{type = integer}, {type = integer}})
		x := tuple if tuple_first else integer
		y := integer if tuple_first else tuple
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Value, type = x})
		_, _ = retained_universe_add(data, "y", .Variable, {mode = .Value, type = y})
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Add), &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		retained_builtin_test_destroy(&f)
	}
}

@(test)
retained_builtin_overflow_defers_mixed_untyped_arguments :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_simd_test_make(t, &f, 1) {return}
	data := (^Retained_Checker_Data)(f.checker)
	integer, _ := retained_untyped_basic(f.artifact, .Integer)
	float, _ := retained_untyped_basic(f.artifact, .Float)
	x, _ := retained_store_exact(data, 0, exact_test_int("1"))
	y, _ := retained_store_exact(data, 0, Exact_Value{kind = .Float, components = {Exact_Scalar{kind = .Float, float = exact_bit_float(64, 0x3ff0000000000000)}, {}, {}, {}}})
	_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = integer, exact = x})
	_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = float, exact = y})
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Add), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
