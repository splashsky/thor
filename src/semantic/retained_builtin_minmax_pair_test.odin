package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_minmax_untyped_pair and its wrapped variant.
@(test)
retained_builtin_ordered_checks_untyped_pairs_in_reference_order :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, first_string, zero: bool, message: string}{
		{.Min, false, false, "Cannot convert untyped value 'x' to 'untyped string' from 'untyped integer'"},
		{.Max, true, false, "Cannot convert untyped value 'x' to 'untyped integer' from 'untyped string'"},
		{.Clamp, false, false, "Cannot convert untyped value 'x' to 'untyped string' from 'untyped integer'"},
		{.Min, false, true, "Cannot convert untyped value 'x' to 'untyped string' from 'untyped integer' - Did you want '\"\"'?"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_untyped_basic(f.artifact, .Integer)
		string_type, _ := retained_untyped_basic(f.artifact, .String)
		typed, _ := retained_typed_basic(f.artifact, .I8)
		number, _ := retained_store_exact(data, 0, exact_test_int("0" if example.zero else "1"))
		string_value, _ := retained_store_exact(data, 0, exact_string("s"))
		first := Retained_Operand{mode = .Constant, type = integer, exact = number}
		second := Retained_Operand{mode = .Constant, type = string_type, exact = string_value}
		if example.first_string {first, second = second, first}
		_, _ = retained_universe_add(data, "x", .Constant, first)
		_, _ = retained_universe_add(data, "y", .Constant, second)
		_, _ = retained_universe_add(data, "z", .Variable, {mode = .Variable, type = typed})
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [256]u8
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

		@(test)
		retained_builtin_ordered_promotes_untyped_numeric_pairs :: proc(t: ^testing.T) {
			f: Retained_Builtin_Test
			if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
			defer retained_builtin_test_destroy(&f)
			data := (^Retained_Checker_Data)(f.checker)
			integer, _ := retained_untyped_basic(f.artifact, .Integer)
			floating, _ := retained_untyped_basic(f.artifact, .Float)
			typed, _ := retained_typed_basic(f.artifact, .F32)
			one, _ := retained_store_exact(data, 0, exact_test_int("1"))
			fraction, _ := retained_store_exact(data, 0, Exact_Value{
				kind = .Rational, components = {{kind = .Rational, text = "6/5"}, {}, {}, {}},
			})
			_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = integer, exact = one})
			_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = floating, exact = fraction})
			_, _ = retained_universe_add(data, "z", .Variable, {mode = .Variable, type = typed})
			input := retained_builtin_test_input(&f)
			report: Uncovered_Report
			result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Min), &report)
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.type, typed)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
