package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3expr_call_missing.
@(test)
retained_empty_calls_report_missing_parameter :: proc(t: ^testing.T) {
	for example in ([?]struct {name: string, sink, default, second: bool, message: string}{
		{"value", true, false, false, "Parameter 'value' of type 'int' is missing in procedure call"},
		{"", true, false, false, "Parameter '_' of type 'int' is missing in procedure call"},
		{"value", true, false, true, "Parameter 'value' of type 'int' is missing in procedure call"},
		{"value", false, false, false, ""},
		{"value", true, true, false, ""},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, example.name, integer, {}), Error.None)
		if example.default {
			data := (^Artifact_Data)(f.artifact)
			testing.expect_value(t, artifact_param_default(f.artifact, Symbol_ID(len(data.symbols)), 0, ""), Error.None)
		}
		if example.second {
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "other", integer, {}), Error.None)
		}
		procedure, procedure_error := retained_proc_type(f.artifact, params, results, "contextless")
		testing.expect_value(t, procedure_error, Error.None)
		_, add_error := retained_universe_add((^Retained_Checker_Data)(f.checker), "f", .Variable, {mode = .Value, type = procedure})
		testing.expect_value(t, add_error, Error.None)
		messages: [2]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		if example.sink {input.diagnostics = &sink}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if len(example.message) > 0 {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			testing.expect_value(t, sink.message_count, 1)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 3})
			testing.expect_value(t, messages[0].message, example.message)
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		}
		retained_builtin_test_destroy(&f)
	}
}
