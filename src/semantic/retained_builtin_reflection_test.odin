package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_typeinfo_no_rtti and m3builtin_typeid_no_rtti.
@(test)
retained_builtin_reflection_no_rtti_precedes_argument_check :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, message: string}{
		{.Type_Info_Of, "'type_info_of' has been disallowed"},
		{.Typeid_Of, "'typeid_of' has been disallowed"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		input.runtime_scope, _ = artifact_scope(f.artifact, 0, .Package)
		input.options.no_rtti = true
		messages: [2]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 4})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_reflection_no_rtti_arity.
@(test)
retained_builtin_reflection_arity_precedes_no_rtti :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L()", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	input.options.no_rtti = true
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Type_Info_Of), &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Too few arguments for 'L', expected 1, got 0")
			testing.expect_value(t, messages[0].primary, source.Span{1, 2, 2})
		}
	}
}

@(test)
retained_builtin_reflection_other_contexts_fail_closed :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, enabled_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Typeid_Of), &report)
	testing.expect_value(t, enabled_error, Error.Uncovered_Construct)
	input.options.no_rtti = true
	input.runtime_scope = input.scope
	_, runtime_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Typeid_Of), &report)
	testing.expect_value(t, runtime_error, Error.Uncovered_Construct)
	input.runtime_scope = 0
	_, unknown_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Typeid_Of), &report)
	testing.expect_value(t, unknown_error, Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
}

@(test)
retained_builtin_reflection_checks_enclosing_package_identity :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	runtime, _ := artifact_scope(f.artifact, 0, .Package)
	runtime_file, _ := artifact_scope(f.artifact, runtime, .File)
	runtime_block, _ := artifact_scope(f.artifact, runtime_file, .Block)
	user_file, _ := artifact_scope(f.artifact, f.scope, .File)
	user_block, _ := artifact_scope(f.artifact, user_file, .Block)
	input := retained_builtin_test_input(&f)
	input.runtime_scope, input.scope, input.options.no_rtti = runtime, runtime_block, true
	messages: [2]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	entries: [2]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, runtime_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Typeid_Of), &report)
	testing.expect_value(t, runtime_error, Error.Uncovered_Construct)
	input.scope = user_block
	input.runtime_scope = 0
	_, unknown_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Typeid_Of), &report)
	testing.expect_value(t, unknown_error, Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
	input.runtime_scope = runtime
	result, result_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Typeid_Of), &report)
	if testing.expect_value(t, result_error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		testing.expect_value(t, sink.message_count, 1)
	}
}
