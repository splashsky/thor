package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_entry_point and m3builtin_entry_point_absent.
@(test)
retained_builtin_entry_records_target_and_deferred_absence :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "L()", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	owner, _ := artifact_symbol(f.artifact, "caller", f.scope, .Procedure, 0, false, {})
	entry, _ := artifact_symbol(f.artifact, "main", f.scope, .Procedure, 0, false, {})
	runtime, _ := artifact_scope(f.artifact, 0, .Package)
	input := retained_builtin_test_input(&f)
	messages: [2]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics, input.retention_owner = &sink, owner
	input.entry_point_known, input.entry_point, input.runtime_scope = true, entry, runtime
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Entry_Point), &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
		testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Entry_Point)
		count, count_error := retention_dependency_count(f.artifact)
		if testing.expect(t, count_error == .None && count == 1) {
			dependency, dependency_error := retention_dependency_at(f.artifact, 0)
			testing.expect(t, dependency_error == .None && dependency.owner == owner && dependency.symbol == entry &&
				dependency.span == source.Span{1, 0, 3})
		}
	}
	input.entry_point = 0
	_, error = check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Entry_Point), &report)
	testing.expect_value(t, error, Error.None)
	data := (^Retained_Checker_Data)(f.checker)
	testing.expect(t, len(data.entry_point_uses) == 1 && data.entry_point_uses[0] == source.Span{1, 0, 3})
	testing.expect_value(t, sink.message_count, 0)
	checkpoint := retained_generic_checkpoint(f.checker)
	_, error = check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Entry_Point), &report)
	testing.expect_value(t, error, Error.None)
	retained_generic_rollback(f.checker, checkpoint)
	testing.expect_value(t, len(data.entry_point_uses), 1)
	fork, fork_error := fork_artifact(f.artifact, context.allocator)
	if testing.expect_value(t, fork_error, Error.None) {
		trial, trial_error := retained_generic_trial_checker(f.checker, fork, context.allocator)
		if testing.expect_value(t, trial_error, Error.None) {
			testing.expect_value(t, len((^Retained_Checker_Data)(trial).entry_point_uses), 1)
			destroy_retained_checker(&trial)
		}
		destroy_artifact(&fork)
	}
	input.scope = runtime
	_, error = check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Entry_Point), &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, len(data.entry_point_uses), 1)
}

// Reference: m3builtin_entry_point_arity.
@(test)
retained_builtin_entry_checks_arity_before_entry_evidence :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	input := retained_builtin_test_input(&f)
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Entry_Point), &report)
	testing.expect(t, error == .None && result.mode == .Invalid && result.intrinsic_effect == .Unknown)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Too many arguments for 'L', expected 0, got 1")
		testing.expect_value(t, messages[0].primary, source.Span{1, 3, 3})
	}
}
