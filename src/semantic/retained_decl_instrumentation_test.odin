package semantic

import "core:testing"

@(test)
retained_instrumentation_policy_follows_trial_and_rollback :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "work", scope, .Procedure, 0, false, {})
	saved := retained_generic_checkpoint(checker)
	testing.expect_value(t, retained_record_instrumentation(checker, owner, .Enabled, 3), Error.None)
	testing.expect_value(t, retained_record_instrumentation(checker, owner, .Enabled, 3), Error.None)
	testing.expect_value(t, retained_record_instrumentation(checker, owner, .Disabled), Error.Invalid_Value)
	testing.expect(t, retained_instrumentation_enabled(checker, owner))
	entries := (^Retained_Checker_Data)(checker).procedure_instrumentation
	if !testing.expect_value(t, len(entries), 1) {return}
	testing.expect_value(t, entries[0].no_sanitize, u8(3))
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if testing.expect_value(t, trial_error, Error.None) {
		testing.expect(t, retained_instrumentation_enabled(trial, owner))
		trial_entries := (^Retained_Checker_Data)(trial).procedure_instrumentation
		if testing.expect_value(t, len(trial_entries), 1) {
			testing.expect_value(t, trial_entries[0].no_sanitize, u8(3))
		}
		destroy_retained_checker(&trial)
	}
	destroy_artifact(&fork)
	retained_generic_rollback(checker, saved)
	testing.expect(t, !retained_instrumentation_enabled(checker, owner))
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).procedure_instrumentation), 0)
	testing.expect_value(t, retained_record_instrumentation(checker, owner, .Disabled), Error.None)
	testing.expect(t, !retained_instrumentation_enabled(checker, owner))
	nested_scope, _ := artifact_scope(artifact, scope, .Block)
	nested, _ := artifact_symbol(artifact, "nested", nested_scope, .Constant, 0, false, {})
	nested_saved := retained_generic_checkpoint(checker)
	testing.expect_value(t, retained_record_instrumentation(checker, nested, .Enabled), Error.None)
	testing.expect(t, retained_instrumentation_enabled(checker, nested))
	retained_generic_rollback(checker, nested_saved)
	testing.expect(t, !retained_instrumentation_enabled(checker, nested))
}
