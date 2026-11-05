package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_generic_record_value_template and its wrapped form.
@(test)
retained_builtin_generic_record_value_rejects_unspecialized_template :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_simd_test_make(t, &f, 1) {return}
	data := (^Retained_Checker_Data)(f.checker)
	owner, _ := artifact_symbol(f.artifact, "Box", f.scope, .Constant, 0, false, {})
	_, _ = retained_universe_add(data, "x", .Constant, {mode = .Generic_Record, generic_record_owner = owner})
	messages: [1]diagnostic.Message
	text: [192]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := retained_builtin_test_input(&f)
	input.diagnostics = &sink
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Value), &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Expected a specialized polymorphic record type for 'type_polymorphic_record_parameter_value'")
			testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
		}
	}
}
