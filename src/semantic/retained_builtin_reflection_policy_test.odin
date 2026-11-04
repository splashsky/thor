package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_reflection_no_rtti_procedure and its wrapped variant.
@(test)
retained_builtin_reflection_no_rtti_does_not_require_runtime_in_procedure :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, message: string}{
		{.Type_Info_Of, "'type_info_of' has been disallowed"},
		{.Typeid_Of, "'typeid_of' has been disallowed"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
		procedure, _ := artifact_scope(f.artifact, f.scope, .Procedure)
		block, _ := artifact_scope(f.artifact, procedure, .Block)
		input := retained_builtin_test_input(&f)
		input.scope, input.options.no_rtti = block, true
		messages: [1]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		uncovered: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = uncovered[:]}
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 4})
			}
			input.diagnostics = nil
			_, without_sink := check_retained_builtin(input, Builtin_ID(example.kind), &report)
			testing.expect_value(t, without_sink, Error.Uncovered_Construct)
			input.options.no_rtti = false
			_, without_runtime := check_retained_builtin(input, Builtin_ID(example.kind), &report)
			testing.expect_value(t, without_runtime, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
