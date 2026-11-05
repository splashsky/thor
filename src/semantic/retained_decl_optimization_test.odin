package semantic

import "core:testing"

@(test)
retained_optimization_policy_follows_trial_and_rollback :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "work", scope, .Procedure, 0, false, {})
	saved := retained_generic_checkpoint(checker)
	testing.expect_value(t, retained_record_optimization(checker, owner, .Favor_Size), Error.None)
	testing.expect_value(t, retained_record_optimization(checker, owner, .Favor_Size), Error.None)
	testing.expect_value(t, retained_record_optimization(checker, owner, .None), Error.Invalid_Value)
	testing.expect_value(t, retained_record_cold(checker, owner, .Enabled), Error.None)
	testing.expect_value(t, retained_record_cold(checker, owner, .Enabled), Error.None)
	testing.expect_value(t, retained_record_cold(checker, owner, .Disabled), Error.Invalid_Value)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if testing.expect_value(t, trial_error, Error.None) {
		entries := (^Retained_Checker_Data)(trial).procedure_optimizations
		if testing.expect_value(t, len(entries), 1) {
			testing.expect_value(t, entries[0].symbol, owner)
			testing.expect_value(t, entries[0].mode, Retained_Procedure_Optimization_Mode.Favor_Size)
		}
		cold := (^Retained_Checker_Data)(trial).procedure_cold
		if testing.expect_value(t, len(cold), 1) {
			testing.expect_value(t, cold[0].symbol, owner)
			testing.expect_value(t, cold[0].policy, Retained_Cold_Policy.Enabled)
		}
		destroy_retained_checker(&trial)
	}
	destroy_artifact(&fork)
	retained_generic_rollback(checker, saved)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).procedure_optimizations), 0)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).procedure_cold), 0)
}
