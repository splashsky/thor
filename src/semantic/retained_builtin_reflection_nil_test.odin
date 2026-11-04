package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_reflection_nil and its wrapped variant.
@(test)
retained_builtin_reflection_rejects_untyped_nil :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, message: string}{
		{.Type_Info_Of, "Expected a type or typeid for 'type_info_of'"},
		{.Typeid_Of, "Expected a type for 'typeid_of'"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		pkg, _ := artifact_scope(f.artifact, f.scope, .Package)
		scope, _ := artifact_scope(f.artifact, pkg, .Procedure)
		runtime, _ := artifact_scope(f.artifact, f.scope, .Package)
		members, _ := artifact_scope(f.artifact, runtime, .Block)
		info_type, _ := retained_struct_type(f.artifact, members)
		_, _ = artifact_symbol(f.artifact, "Type_Info", runtime, .Type_Name, info_type, false, {})
		nil_type, _ := retained_untyped_basic(f.artifact, .Nil)
		_, _ = retained_universe_add(data, "x", .Constant, {mode = .Value, type = nil_type})
		input := retained_builtin_test_input(&f)
		input.scope, input.runtime_scope = scope, runtime
		input.retention_owner, _ = artifact_symbol(f.artifact, "owner", pkg, .Procedure, 0, false, {})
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
				testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
			}
			dependencies, dependency_error := retention_dependency_count(f.artifact)
			testing.expect_value(t, dependency_error, Error.None)
			testing.expect_value(t, dependencies, 0)
			input.diagnostics = nil
			_, without_sink := check_retained_builtin(input, Builtin_ID(example.kind), &report)
			testing.expect_value(t, without_sink, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
