package semantic

import "core:mem"
import "core:testing"

@(test)
call_return_records_validate_dependency_and_publish :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	state := Return_Failure_Allocator{mem.tracking_allocator(&tracker), 1000}
	artifact, error := create_artifact(mem.Allocator{return_failure_allocator_proc, &state})
	if !testing.expect_value(t, error, Error.None) {return}
	root, _ := artifact_scope(artifact, 0, .Package)
	other_scope, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	integer, _ := artifact_integer(artifact, true, 32)
	boolean, _ := artifact_type(artifact, .Boolean)
	_, _ = artifact_symbol(artifact, "result", results, .Variable, integer, false, {})
	proc_type, _ := artifact_proc(artifact, params, results, "c")
	caller, _ := artifact_symbol(artifact, "caller", root, .Procedure, proc_type, false, {})
	callee, _ := artifact_symbol(artifact, "callee", root, .Procedure, proc_type, false, {})
	foreign_scope, _ := artifact_symbol(artifact, "foreign", other_scope, .Procedure, proc_type, false, {})
	variable, _ := artifact_symbol(artifact, "variable", root, .Variable, proc_type, false, {})
	block_scope, _ := artifact_scope(artifact, root, .Block)
	local_caller, _ := artifact_symbol(artifact, "local_caller", block_scope, .Procedure, proc_type, false, {})
	local_callee, _ := artifact_symbol(artifact, "local_callee", block_scope, .Procedure, proc_type, false, {})
	arg_scope, _ := artifact_scope(artifact, root, .Block)
	_, _ = artifact_symbol(artifact, "arg", arg_scope, .Variable, integer, false, {})
	arg_type, _ := artifact_proc(artifact, arg_scope, results, "c")
	with_arg, _ := artifact_symbol(artifact, "with_arg", root, .Procedure, arg_type, false, {})
	constant, _ := artifact_constant_integer(artifact, 0, "42")
	value := Call_Return{caller, callee, integer, {1, 10, 14}}
	_, before := call_return_info(artifact, caller)
	testing.expect_value(t, before, Error.Unresolved)
	bad := value
	bad.callee = 0
	testing.expect_value(t, artifact_record_call_return(artifact, bad), Error.Invalid_Symbol)
	bad.callee = caller
	testing.expect_value(t, artifact_record_call_return(artifact, bad), Error.Invalid_Value)
	bad.callee = foreign_scope
	testing.expect_value(t, artifact_record_call_return(artifact, bad), Error.Invalid_Scope)
	bad.callee = variable
	testing.expect_value(t, artifact_record_call_return(artifact, bad), Error.Invalid_Kind)
	bad = value
	bad.callee = with_arg
	testing.expect_value(t, artifact_record_call_return(artifact, bad), Error.Invalid_Kind)
	bad = {local_caller, local_callee, integer, value.span}
	testing.expect_value(t, artifact_record_call_return(artifact, bad), Error.Invalid_Scope)
	bad = value
	bad.result_type = boolean
	testing.expect_value(t, artifact_record_call_return(artifact, bad), Error.Invalid_Type)
	bad = value
	bad.span.file = 0
	testing.expect_value(t, artifact_record_call_return(artifact, bad), Error.Invalid_Value)
	state.remaining = 0
	testing.expect_value(t, artifact_record_call_return(artifact, value), Error.Allocation_Failed)
	testing.expect_value(t, len((^Artifact_Data)(artifact).call_returns), 0)
	state.remaining = 100
	testing.expect_value(t, artifact_record_call_return(artifact, value), Error.None)
	testing.expect_value(t, artifact_record_call_return(artifact, value), Error.None)
	bad = value
	bad.span.end += 1
	testing.expect_value(t, artifact_record_call_return(artifact, bad), Error.Invalid_Value)
	testing.expect_value(t, artifact_record_constant_return(artifact, {caller, integer, constant, value.span}), Error.Invalid_Value)
	testing.expect_value(t, artifact_record_constant_return(artifact, {callee, integer, constant, value.span}), Error.None)
	testing.expect_value(t, artifact_record_call_return(artifact, {callee, caller, integer, value.span}), Error.Invalid_Value)
	data := (^Artifact_Data)(artifact)
	data.call_returns[0].callee = variable
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
	data.call_returns[0] = value
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	actual, actual_error := call_return_info(artifact, caller)
	testing.expect_value(t, actual_error, Error.None)
	testing.expect_value(t, actual, value)
	testing.expect_value(t, artifact_record_call_return(artifact, value), Error.Published)
	destroy_artifact(&artifact)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
void_call_record_preserves_effectful_dependency_and_rejects_conflicts :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	proc_type, _ := artifact_proc(artifact, params, results, "c")
	caller, _ := artifact_symbol(artifact, "caller", root, .Procedure, proc_type, false, {})
	callee, _ := artifact_symbol(artifact, "callee", root, .Procedure, proc_type, false, {})
	empty, _ := artifact_symbol(artifact, "empty", root, .Procedure, proc_type, false, {})
	integer, _ := artifact_integer(artifact, true, 32)
	value_results, _ := artifact_scope(artifact, root, .Block)
	_, _ = artifact_symbol(artifact, "result", value_results, .Variable, integer, false, {})
	value_type, _ := artifact_proc(artifact, params, value_results, "c")
	value_proc, _ := artifact_symbol(artifact, "value", root, .Procedure, value_type, false, {})
	call := Call_Return{caller, callee, 0, {1, 4, 9}}
	testing.expect_value(t, artifact_record_call_return(artifact, {caller, caller, 0, {1, 4, 9}}), Error.Invalid_Value)
	testing.expect_value(t, artifact_record_call_return(artifact, {caller, value_proc, 0, {1, 4, 9}}), Error.Invalid_Kind)
	testing.expect_value(t, artifact_record_call_return(artifact, {value_proc, callee, 0, {1, 4, 9}}), Error.Invalid_Kind)
	testing.expect_value(t, artifact_record_call_return(artifact, call), Error.None)
	testing.expect_value(t, artifact_record_call_return(artifact, call), Error.None)
	testing.expect_value(t, artifact_record_empty_procedure(artifact, {caller, {1, 1, 3}}), Error.Invalid_Value)
	testing.expect_value(t, artifact_record_empty_procedure(artifact, {empty, {1, 1, 3}}), Error.None)
	testing.expect_value(t, artifact_record_call_return(artifact, {empty, callee, 0, {1, 4, 9}}), Error.Invalid_Value)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	testing.expect_value(t, publish_artifact(fork), Error.None)
	copy, copy_error := call_return_info(fork, caller)
	testing.expect_value(t, copy_error, Error.None)
	testing.expect_value(t, copy, call)
}
