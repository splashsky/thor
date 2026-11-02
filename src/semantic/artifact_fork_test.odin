package semantic

import "core:mem"
import "core:testing"

@(test)
artifact_fork_keeps_existing_values_and_isolates_mutation :: proc(t: ^testing.T) {
	original, _ := create_artifact(context.allocator)
	defer destroy_artifact(&original)
	root, _ := artifact_scope(original, 0, .Package)
	integer, _ := artifact_integer(original, true, 0)
	array, _ := artifact_array(original, integer, 1)
	symbol, _ := artifact_symbol(original, "item", root, .Variable, 0, false, {})
	one, _ := artifact_constant_integer(original, integer, "1")
	literal, _ := artifact_constant_array(original, array, []Array_Constant_Element{{0, one}})
	uniform, _ := artifact_constant_array_fill(original, array, one)
	fork, err := fork_artifact(original, context.allocator)
	testing.expect_value(t, err, Error.None)
	if fork == nil { return }
	defer destroy_artifact(&fork)
	testing.expect_value(t, artifact_assign_symbol_type(fork, symbol, integer), Error.None)
	found_type, _ := symbol_type(original, symbol)
	testing.expect_value(t, found_type, Type_ID(0))
	_, err = artifact_symbol(original, "original_only", root, .Variable, integer, false, {})
	testing.expect_value(t, err, Error.None)
	missing, _ := lookup_name(fork, root, "original_only")
	testing.expect_value(t, missing, Symbol_ID(0))
	_, err = artifact_symbol(fork, "fork_only", root, .Variable, integer, false, {})
	testing.expect_value(t, err, Error.None)
	missing, _ = lookup_name(original, root, "fork_only")
	testing.expect_value(t, missing, Symbol_ID(0))
	destroy_artifact(&original)
	found: Symbol_ID
	found, err = lookup_name(fork, root, "item")
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, symbol)
	element: Constant_ID
	present: bool
	element, present, err = array_constant_element(fork, literal, 0)
	testing.expect_value(t, err, Error.None)
	testing.expect(t, present, "fork keeps array elements after original destruction")
	testing.expect_value(t, element, one)
	element, present, err = array_constant_element(fork, uniform, 0)
	testing.expect_value(t, err, Error.None)
	testing.expect(t, present, "fork keeps uniform array elements after original destruction")
	testing.expect_value(t, element, one)
	testing.expect_value(t, publish_artifact(fork), Error.None)
}

@(test)
artifact_fork_validates_inputs_and_unseals_copy :: proc(t: ^testing.T) {
	_, err := fork_artifact(nil, context.allocator)
	testing.expect_value(t, err, Error.Invalid_Artifact)
	original, _ := create_artifact(context.allocator)
	defer destroy_artifact(&original)
	_, err = fork_artifact(original, mem.Allocator{})
	testing.expect_value(t, err, Error.Invalid_Allocator)
	testing.expect_value(t, publish_artifact(original), Error.None)
	fork: Artifact
	fork, err = fork_artifact(original, context.allocator)
	testing.expect_value(t, err, Error.None)
	if fork == nil { return }
	defer destroy_artifact(&fork)
	_, err = artifact_scope(fork, 0, .Package)
	testing.expect_value(t, err, Error.None)
	_, err = artifact_scope(original, 0, .Package)
	testing.expect_value(t, err, Error.Published)
	testing.expect_value(t, publish_artifact(fork), Error.None)
}

@(test)
artifact_fork_keeps_checked_return_and_call_records :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	original, error := create_artifact(allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	root, _ := artifact_scope(original, 0, .Package)
	params, _ := artifact_scope(original, root, .Block)
	results, _ := artifact_scope(original, root, .Block)
	integer, _ := artifact_integer(original, true, 32)
	_, _ = artifact_symbol(original, "result", results, .Variable, integer, false, {})
	proc_type, _ := artifact_proc(original, params, results, "c")
	caller, _ := artifact_symbol(original, "caller", root, .Procedure, proc_type, false, {})
	callee, _ := artifact_symbol(original, "callee", root, .Procedure, proc_type, false, {})
	other, _ := artifact_symbol(original, "other", root, .Procedure, proc_type, false, {})
	constant, _ := artifact_constant_integer(original, 0, "42")
	call := Call_Return{caller, callee, integer, {1, 2, 3}}
	value := Constant_Return{callee, integer, constant, {1, 4, 5}}
	testing.expect_value(t, artifact_record_call_return(original, call), Error.None)
	testing.expect_value(t, artifact_record_constant_return(original, value), Error.None)
	draft, draft_error := fork_artifact(original, allocator)
	if testing.expect_value(t, draft_error, Error.None) {
		testing.expect_value(t, publish_artifact(draft), Error.None)
		draft_call, draft_call_error := call_return_info(draft, caller)
		testing.expect_value(t, draft_call_error, Error.None)
		testing.expect_value(t, draft_call, call)
		draft_value, draft_value_error := constant_return_info(draft, callee)
		testing.expect_value(t, draft_value_error, Error.None)
		testing.expect_value(t, draft_value, value)
	}
	destroy_artifact(&draft)
	testing.expect_value(t, publish_artifact(original), Error.None)
	fork, fork_error := fork_artifact(original, allocator)
	if !testing.expect_value(t, fork_error, Error.None) {destroy_artifact(&original); return}
	defer destroy_artifact(&fork)
	testing.expect_value(t, artifact_record_call_return(fork, {caller, other, integer, {1, 2, 3}}), Error.Invalid_Value)
	testing.expect_value(t, artifact_record_constant_return(fork, {callee, integer, constant, {1, 8, 9}}), Error.Invalid_Value)
	testing.expect_value(t, artifact_record_call_return(fork, call), Error.None)
	testing.expect_value(t, artifact_record_constant_return(fork, value), Error.None)
	testing.expect_value(t, artifact_record_constant_return(fork, {other, integer, constant, {1, 6, 7}}), Error.None)
	_, absent := constant_return_info(original, other)
	testing.expect_value(t, absent, Error.Unresolved)
	destroy_artifact(&original)
	testing.expect_value(t, publish_artifact(fork), Error.None)
	copied_call, call_error := call_return_info(fork, caller)
	testing.expect_value(t, call_error, Error.None)
	testing.expect_value(t, copied_call, call)
	copied_value, value_error := constant_return_info(fork, callee)
	testing.expect_value(t, value_error, Error.None)
	testing.expect_value(t, copied_value, value)
	destroy_artifact(&fork)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
artifact_fork_return_records_release_partial_allocations :: proc(t: ^testing.T) {
	original, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&original)
	root, _ := artifact_scope(original, 0, .Package)
	params, _ := artifact_scope(original, root, .Block)
	results, _ := artifact_scope(original, root, .Block)
	integer, _ := artifact_integer(original, true, 32)
	_, _ = artifact_symbol(original, "result", results, .Variable, integer, false, {})
	proc_type, _ := artifact_proc(original, params, results, "c")
	caller, _ := artifact_symbol(original, "caller", root, .Procedure, proc_type, false, {})
	callee, _ := artifact_symbol(original, "callee", root, .Procedure, proc_type, false, {})
	empty_results, _ := artifact_scope(original, root, .Block)
	empty_type, _ := artifact_proc(original, params, empty_results, "c")
	empty, _ := artifact_symbol(original, "empty", root, .Procedure, empty_type, false, {})
	constant, _ := artifact_constant_integer(original, 0, "42")
	testing.expect_value(t, artifact_record_call_return(original, {caller, callee, integer, {1, 2, 3}}), Error.None)
	testing.expect_value(t, artifact_record_constant_return(original, {callee, integer, constant, {1, 4, 5}}), Error.None)
	testing.expect_value(t, artifact_record_empty_procedure(original, {empty, {1, 6, 8}}), Error.None)
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	succeeded := false
	for limit in 0..<128 {
		state := Return_Failure_Allocator{mem.tracking_allocator(&tracker), limit}
		fork, fork_error := fork_artifact(original, mem.Allocator{return_failure_allocator_proc, &state})
		if fork_error == .None {
			succeeded = true
			destroy_artifact(&fork)
		} else {
			testing.expect_value(t, fork_error, Error.Allocation_Failed)
			testing.expect(t, fork == nil)
		}
		testing.expect_value(t, len(tracker.allocation_map), 0)
		if succeeded {break}
	}
	testing.expect(t, succeeded)
}
