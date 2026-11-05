package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_generic_record_count_nonrecord and m3builtin_generic_record_value_nonrecord.
@(test)
retained_builtin_generic_record_queries_report_nonrecord_types :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Intrinsic_Type_Polymorphic_Record_Parameter_Count, .Intrinsic_Type_Polymorphic_Record_Parameter_Value}) {
		f: Retained_Builtin_Test
		count := 0 if kind == .Intrinsic_Type_Polymorphic_Record_Parameter_Count else 1
		if !retained_builtin_simd_test_make(t, &f, count) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = integer})
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(kind), &report)
		if testing.expect_value(t, error, Error.None) {
			if kind == .Intrinsic_Type_Polymorphic_Record_Parameter_Count {
				testing.expect_value(t, result.mode, Addressing_Mode.Constant)
				testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, "0")
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			}
			if testing.expect_value(t, sink.message_count, 1) {
				expected := "Expected a record type for 'type_polymorphic_record_parameter_count'" if count == 0 else
				            "Expected a specialized polymorphic record type for 'type_polymorphic_record_parameter_value'"
				testing.expect_value(t, messages[0].message, expected)
				testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
