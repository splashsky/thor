package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_target_feature_procedure and its plain-procedure rejection.
@(test)
retained_builtin_target_feature_accepts_procedure_operands :: proc(t: ^testing.T) {
	for example in ([?]struct {required, enabled: string, type_operand, expected, diagnostic: bool}{
		{enabled = "avx2", expected = false},
		{required = "sse2", type_operand = true, expected = true},
		{diagnostic = true, expected = true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		procedure, procedure_error := retained_proc_type(f.artifact, params, results, "contextless")
		if !testing.expect_value(t, procedure_error, Error.None) {retained_builtin_test_destroy(&f); return}
		testing.expect_value(t, retained_proc_set_target_features(f.artifact, procedure, example.required, example.enabled), Error.None)
		data := (^Retained_Checker_Data)(f.checker)
		kind := Symbol_Kind.Type_Name if example.type_operand else .Variable
		mode := Addressing_Mode.Type if example.type_operand else .Value
		_, add_error := retained_universe_add(data, "x", kind, {mode = mode, type = procedure})
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		input.target_features_proven = true
		messages: [1]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Has_Target_Feature), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			if testing.expect(t, result.exact != 0) {
				testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, example.expected)
			}
			testing.expect_value(t, sink.message_count, 1 if example.diagnostic else 0)
			if example.diagnostic && sink.message_count == 1 {
				testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
				testing.expect_value(t, messages[0].message, "Expected the procedure type given to 'has_target_feature' to have @(require_target_feature=\"...\") or @(enable_target_feature=\"...\")")
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
