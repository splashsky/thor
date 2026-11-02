package semantic

import "core:testing"
import "core:mem"

@(private="package")
Return_Failure_Allocator :: struct {
	backing: mem.Allocator,
	remaining: int,
}

@(private="package")
return_failure_allocator_proc :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old_memory: rawptr, old_size: int, loc := #caller_location) -> ([]byte, mem.Allocator_Error) {
	state := (^Return_Failure_Allocator)(data)
	if mode == .Alloc || mode == .Alloc_Non_Zeroed {
		if state.remaining == 0 {return nil, .Out_Of_Memory}
		state.remaining -= 1
	}
	return state.backing.procedure(state.backing.data, mode, size, alignment, old_memory, old_size, loc)
}

@(test)
constant_return_records_validate_and_publish :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	integer, _ := artifact_integer(artifact, true, 32)
	boolean, _ := artifact_type(artifact, .Boolean)
	_, _ = artifact_symbol(artifact, "result", results, .Variable, integer, false, {})
	proc_type, _ := artifact_proc(artifact, params, results, "c")
	procedure, _ := artifact_symbol(artifact, "f", root, .Procedure, proc_type, false, {})
	constant, _ := artifact_constant_integer(artifact, 0, "42")
	same, _ := artifact_constant_integer(artifact, 0, "42")
	other, _ := artifact_constant_integer(artifact, 0, "43")
	value := Constant_Return{procedure, integer, constant, {1, 10, 12}}
	_, before := constant_return_info(artifact, procedure)
	testing.expect_value(t, before, Error.Unresolved)
	bad := value
	bad.result_type = boolean
	testing.expect_value(t, artifact_record_constant_return(artifact, bad), Error.Invalid_Type)
	bad = value
	bad.constant = 0
	testing.expect_value(t, artifact_record_constant_return(artifact, bad), Error.Invalid_Constant)
	bad = value
	bad.span.file = 0
	testing.expect_value(t, artifact_record_constant_return(artifact, bad), Error.Invalid_Value)
	testing.expect_value(t, artifact_record_constant_return(artifact, value), Error.None)
	testing.expect_value(t, artifact_record_constant_return(artifact, value), Error.None)
	bad = value
	bad.constant = same
	testing.expect_value(t, artifact_record_constant_return(artifact, bad), Error.None)
	bad = value
	bad.constant = other
	testing.expect_value(t, artifact_record_constant_return(artifact, bad), Error.Invalid_Value)
	data := (^Artifact_Data)(artifact)
	data.constant_returns[0].constant = 99
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Constant)
	data.constant_returns[0].constant = constant
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	actual, actual_error := constant_return_info(artifact, procedure)
	testing.expect_value(t, actual_error, Error.None)
	testing.expect_value(t, actual, value)
	testing.expect_value(t, artifact_record_constant_return(artifact, value), Error.Published)
}

@(test)
constant_return_allocation_failure_keeps_artifact_valid :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	state := Return_Failure_Allocator{mem.tracking_allocator(&tracker), 1000}
	artifact, error := create_artifact(mem.Allocator{return_failure_allocator_proc, &state})
	if !testing.expect_value(t, error, Error.None) {return}
	root, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	integer, _ := artifact_integer(artifact, true, 32)
	_, _ = artifact_symbol(artifact, "result", results, .Variable, integer, false, {})
	proc_type, _ := artifact_proc(artifact, params, results, "c")
	procedure, _ := artifact_symbol(artifact, "f", root, .Procedure, proc_type, false, {})
	constant, _ := artifact_constant_integer(artifact, 0, "42")
	value := Constant_Return{procedure, integer, constant, {1, 0, 1}}
	state.remaining = 0
	testing.expect_value(t, artifact_record_constant_return(artifact, value), Error.Allocation_Failed)
	testing.expect_value(t, len((^Artifact_Data)(artifact).constant_returns), 0)
	state.remaining = 100
	testing.expect_value(t, artifact_record_constant_return(artifact, value), Error.None)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	destroy_artifact(&artifact)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}
