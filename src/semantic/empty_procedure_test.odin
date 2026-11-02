package semantic

import "core:mem"
import "core:testing"

@(test)
empty_procedure_records_are_validated_owned_and_forked :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	artifact, error := create_artifact(allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	root, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	proc_type, _ := artifact_proc(artifact, params, results, "c")
	procedure, _ := artifact_symbol(artifact, "f", root, .Procedure, proc_type, false, {})
	variable, _ := artifact_symbol(artifact, "v", root, .Variable, proc_type, false, {})
	nested_scope, _ := artifact_scope(artifact, root, .Block)
	nested, _ := artifact_symbol(artifact, "nested", nested_scope, .Procedure, proc_type, false, {})
	integer, _ := artifact_integer(artifact, true, 32)
	value_results, _ := artifact_scope(artifact, root, .Block)
	_, _ = artifact_symbol(artifact, "result", value_results, .Variable, integer, false, {})
	value_type, _ := artifact_proc(artifact, params, value_results, "c")
	with_result, _ := artifact_symbol(artifact, "value", root, .Procedure, value_type, false, {})
	value := Empty_Procedure{procedure, {1, 10, 12}}
	_, unpublished := empty_procedure_info(artifact, procedure)
	testing.expect_value(t, unpublished, Error.Unresolved)
	testing.expect_value(t, artifact_record_empty_procedure(artifact, {0, {1, 0, 0}}), Error.Invalid_Symbol)
	testing.expect_value(t, artifact_record_empty_procedure(artifact, {variable, {1, 0, 0}}), Error.Invalid_Kind)
	testing.expect_value(t, artifact_record_empty_procedure(artifact, {nested, {1, 0, 0}}), Error.Invalid_Scope)
	testing.expect_value(t, artifact_record_empty_procedure(artifact, {with_result, {1, 0, 0}}), Error.Invalid_Kind)
	testing.expect_value(t, artifact_record_empty_procedure(artifact, {procedure, {0, 0, 0}}), Error.Invalid_Value)
	testing.expect_value(t, artifact_record_empty_procedure(artifact, {procedure, {1, 2, 1}}), Error.Invalid_Value)
	testing.expect_value(t, artifact_record_empty_procedure(artifact, value), Error.None)
	testing.expect_value(t, artifact_record_empty_procedure(artifact, value), Error.None)
	testing.expect_value(t, artifact_record_empty_procedure(artifact, {procedure, {1, 10, 13}}), Error.Invalid_Value)
	data := (^Artifact_Data)(artifact)
	data.symbols[int(procedure) - 1].type = value_type
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
	data.symbols[int(procedure) - 1].type = proc_type
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	fork, fork_error := fork_artifact(artifact, allocator)
	if !testing.expect_value(t, fork_error, Error.None) {destroy_artifact(&artifact); return}
	destroy_artifact(&artifact)
	testing.expect_value(t, publish_artifact(fork), Error.None)
	copy, copy_error := empty_procedure_info(fork, procedure)
	testing.expect_value(t, copy_error, Error.None)
	testing.expect_value(t, copy, value)
	testing.expect_value(t, artifact_record_empty_procedure(fork, value), Error.Published)
	destroy_artifact(&fork)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
empty_procedure_allocation_failure_keeps_artifact_valid :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	state := Return_Failure_Allocator{mem.tracking_allocator(&tracker), 1000}
	artifact, error := create_artifact(mem.Allocator{return_failure_allocator_proc, &state})
	if !testing.expect_value(t, error, Error.None) {return}
	root, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	proc_type, _ := artifact_proc(artifact, params, results, "c")
	procedure, _ := artifact_symbol(artifact, "f", root, .Procedure, proc_type, false, {})
	value := Empty_Procedure{procedure, {1, 0, 2}}
	state.remaining = 0
	testing.expect_value(t, artifact_record_empty_procedure(artifact, value), Error.Allocation_Failed)
	testing.expect_value(t, len((^Artifact_Data)(artifact).empty_procedures), 0)
	state.remaining = 100
	testing.expect_value(t, artifact_record_empty_procedure(artifact, value), Error.None)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	destroy_artifact(&artifact)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}
