package semantic

import "core:mem"
import "core:testing"

@(test)
retained_trial_exact_values_are_independent_and_amortized :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	empty := retained_generic_checkpoint(checker)
	data := (^Retained_Checker_Data)(checker)
	for i in 0..<128 {
		value := Exact_Value{kind = .String, string_value = "hello"}
		value.components[0] = {kind = .Integer, text = "123"}
		value.components[2] = {kind = .Rational, text = "4/5"}
		_, error := retained_store_exact(data, Symbol_ID(i + 1), value, []Exact_ID{1, 0, 3})
		if !testing.expect_value(t, error, Error.None) {return}
	}
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	succeeded := false
	for limit in 0..<32 {
		state := Return_Failure_Allocator{mem.tracking_allocator(&tracker), limit}
		trial, error := retained_generic_trial_checker(checker, fork, {return_failure_allocator_proc, &state})
		if error != .None {
			testing.expect_value(t, error, Error.Allocation_Failed)
			testing.expect(t, trial == nil)
			testing.expect_value(t, len(tracker.allocation_map), 0)
			continue
		}
		succeeded = true
		trial_data := (^Retained_Checker_Data)(trial)
		data.values[0].storage[0] = 'X'
		destroy_retained_checker(&checker)
		testing.expect_value(t, len(trial_data.values), 128)
		testing.expect_value(t, trial_data.values[0].symbol, Symbol_ID(1))
		testing.expect_value(t, trial_data.values[0].value.string_value, "hello")
		testing.expect_value(t, trial_data.values[0].value.components[0].text, "123")
		testing.expect_value(t, trial_data.values[0].value.components[2].text, "4/5")
		if testing.expect_value(t, len(trial_data.values[0].compound_elements), 3) {
			testing.expect_value(t, trial_data.values[0].compound_elements[1], Exact_ID(0))
			testing.expect_value(t, trial_data.values[0].compound_elements[2], Exact_ID(3))
		}
		nested, nested_error := retained_generic_trial_checker(trial, fork, context.allocator)
		testing.expect_value(t, nested_error, Error.None)
		empty.values = 64
		retained_generic_rollback(trial, empty)
		state.remaining = 100
		id, append_error := retained_store_exact(trial_data, 0, exact_test_int("7"))
		testing.expect_value(t, append_error, Error.None)
		testing.expect_value(t, id, Exact_ID(65))
		if append_error == .None {
			testing.expect_value(t, trial_data.values[64].value.components[0].text, "7")
		}
		empty.values = 0
		retained_generic_rollback(trial, empty)
		id, append_error = retained_store_exact(trial_data, 0, exact_test_int("8"))
		testing.expect_value(t, append_error, Error.None)
		testing.expect_value(t, id, Exact_ID(1))
		destroy_retained_checker(&trial)
		testing.expect_value(t, len(tracker.allocation_map), 0)
		if nested_error == .None {
			nested_data := (^Retained_Checker_Data)(nested)
			testing.expect_value(t, nested_data.values[0].value.string_value, "hello")
			testing.expect_value(t, nested_data.values[127].value.components[2].text, "4/5")
			destroy_retained_checker(&nested)
		}
		break
	}
	testing.expect(t, succeeded)
}
