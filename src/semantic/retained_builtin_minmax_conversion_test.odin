package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3builtin_minmax_incompatible_untyped and its wrapped variant.
@(test)
retained_builtin_ordered_rejects_incompatible_untyped_domains :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, typed: target.Basic_Kind, untyped: Retained_Untyped_Kind, text, message: string}{
		{.Min, .I8, .String, "hello", "Cannot convert 'y' to 'i8' from 'untyped string', got \"hello\""},
		{.Max, .String, .Integer, "42", "Cannot convert 'y' to 'string' from 'untyped integer', got 42"},
		{.Clamp, .I8, .String, "hello", "Cannot convert 'y' to 'i8' from 'untyped string', got \"hello\""},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		typed, _ := retained_typed_basic(f.artifact, example.typed)
		untyped, _ := retained_untyped_basic(f.artifact, example.untyped)
		value := exact_string(example.text) if example.untyped == .String else exact_test_int(example.text)
		exact, _ := retained_store_exact(data, 0, value)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = typed})
		_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = untyped, exact = exact})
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
				testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
