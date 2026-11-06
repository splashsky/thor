package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3call_target_feature and m3call_target_feature_invalid.
@(test)
retained_call_feature_policy_checks_target_and_inline_scope :: proc(t: ^testing.T) {
	for example in ([?]struct {
		required, enabled, caller, overrides: string,
		policy: Retained_Procedure_Inline_Policy,
		message, note: string,
	}{
		{enabled = "avx2", caller = "avx2,bmi", policy = .Force_Inline},
		{enabled = "avx2", policy = .Force_No_Inline},
		{enabled = "avx2", policy = .Force_Inline,
		 message = "Inlined procedure enables target feature 'avx2', this requires the calling procedure to at least enable the same feature",
		 note = "\tSuggested Example: @(enable_target_feature=\"avx2\")"},
		{enabled = "+avx2", caller = "avx2", policy = .Force_Inline,
		 message = "Inlined procedure enables target feature '+avx2', this requires the calling procedure to at least enable the same feature",
		 note = "\tSuggested Example: @(enable_target_feature=\"+avx2\")"},
		{required = "sse2", overrides = "-sse2",
		 message = "Calling this procedure requires target feature 'sse2' to be enabled"},
		{enabled = "neon", message = "Called procedure enables target feature 'neon' which is invalid for the build target"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		callee, _ := retained_proc_type(f.artifact, params, results, "contextless")
		caller_params, _ := artifact_scope(f.artifact, f.scope, .Block)
		caller_results, _ := artifact_scope(f.artifact, f.scope, .Block)
		caller, _ := retained_proc_type(f.artifact, caller_params, caller_results, "contextless")
		testing.expect_value(t, retained_proc_set_target_features(f.artifact, callee, example.required, example.enabled), Error.None)
		testing.expect_value(t, retained_proc_set_target_features(f.artifact, caller, "", example.caller), Error.None)
		messages: [2]diagnostic.Message
		notes: [2]string
		text: [512]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics, input.enclosing_procedure = &sink, caller
		input.description.feature_overrides = example.overrides
		report: Uncovered_Report
		_, unknown := retained_call_target_features(input, &report, {mode = .Value, type = callee}, example.policy, false)
		testing.expect_value(t, unknown, Error.Uncovered_Construct)
		input.target_features_proven = true
		report = {}
		reported, error := retained_call_target_features(input, &report, {mode = .Value, type = callee}, example.policy, false)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, reported, example.message != "")
		testing.expect_value(t, sink.message_count, 1 if example.message != "" else 0)
		if example.message != "" && sink.message_count == 1 {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 3})
			if example.note != "" && testing.expect_value(t, len(messages[0].notes), 1) {
				testing.expect_value(t, messages[0].notes[0], example.note)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
