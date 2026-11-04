package semantic

import "core:mem"
import "core:testing"

// Reference: m3_type_proc_target_feature_identity.
@(test)
retained_procedure_target_features_are_owned_and_do_not_change_identity :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	required_proc, _ := retained_assign_test_proc(artifact, integer, 0, "")
	enabled_proc, _ := retained_assign_test_proc(artifact, integer, 0, "")
	plain_proc, _ := retained_assign_test_proc(artifact, integer, 0, "")
	required := [4]u8{'s', 's', 'e', '2'}
	testing.expect_value(t, retained_proc_set_target_features(artifact, required_proc, string(required[:]), ""), Error.None)
	required[0] = 'x'
	testing.expect_value(t, retained_proc_set_target_features(artifact, enabled_proc, "", "avx,sse2"), Error.None)
	testing.expect_value(t, retained_proc_set_target_features(artifact, required_proc, "sse2", ""), Error.None)
	testing.expect_value(t, retained_proc_set_target_features(artifact, required_proc, "avx", ""), Error.Invalid_Value)
	testing.expect_value(t, retained_proc_set_target_features(artifact, plain_proc, "sse2", "avx"), Error.Invalid_Value)
	for pair in ([?][2]Type_ID{{required_proc, enabled_proc}, {required_proc, plain_proc}}) {
		equal, equal_error := types_equal(artifact, pair[0], pair[1])
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
		assignable, assign_error := retained_type_assignable(artifact, pair[0], pair[1])
		testing.expect_value(t, assign_error, Error.None)
		testing.expect(t, assignable)
	}
	alias, _ := artifact_alias(artifact, required_proc)
	named, _ := artifact_distinct(artifact, alias)
	required_out, enabled_out: [16]u8
	r, e, query_error := retained_proc_target_features(artifact, named, required_out[:], enabled_out[:])
	testing.expect_value(t, query_error, Error.None)
	testing.expect_value(t, string(required_out[:r]), "sse2")
	testing.expect_value(t, e, 0)
	required_out[0] = '!'
	enabled_out[0] = '?'
	r, e, query_error = retained_proc_target_features(artifact, enabled_proc, required_out[:], enabled_out[:3])
	testing.expect_value(t, query_error, Error.Too_Small)
	testing.expect_value(t, r, 0)
	testing.expect_value(t, e, 8)
	testing.expect_value(t, required_out[0], u8('!'))
	testing.expect_value(t, enabled_out[0], u8('?'))
	r, e, query_error = retained_proc_target_features(artifact, enabled_proc, required_out[:], enabled_out[:])
	testing.expect_value(t, query_error, Error.None)
	testing.expect_value(t, string(enabled_out[:e]), "avx,sse2")
	r, e, query_error = retained_proc_target_features(artifact, plain_proc, nil, nil)
	testing.expect_value(t, query_error, Error.None)
	testing.expect(t, r == 0 && e == 0)
	_, _, query_error = retained_proc_target_features(artifact, integer, nil, nil)
	testing.expect_value(t, query_error, Error.Invalid_Kind)
	testing.expect_value(t, retained_proc_set_target_features(artifact, named, "", "avx"), Error.Invalid_Kind)
	copy_artifact, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&copy_artifact)
	destroy_artifact(&artifact)
	r, _, query_error = retained_proc_target_features(copy_artifact, named, required_out[:], enabled_out[:])
	testing.expect_value(t, query_error, Error.None)
	testing.expect_value(t, string(required_out[:r]), "sse2")
}

@(test)
retained_procedure_target_features_handle_pool_alias_and_allocation_failure :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	state := Return_Failure_Allocator{mem.tracking_allocator(&tracker), 1000}
	artifact, error := create_artifact(mem.Allocator{return_failure_allocator_proc, &state})
	if !testing.expect_value(t, error, Error.None) {return}
	integer, _ := retained_typed_basic(artifact, .Int)
	first, _ := retained_assign_test_proc(artifact, integer, 0, "")
	second, _ := retained_assign_test_proc(artifact, integer, 0, "")
	state.remaining = 0
	testing.expect_value(t, retained_proc_set_target_features(artifact, first, "sse2", ""), Error.Allocation_Failed)
	_, _, query_error := retained_proc_target_features(artifact, first, nil, nil)
	testing.expect_value(t, query_error, Error.None)
	state.remaining = 1
	testing.expect_value(t, retained_proc_set_target_features(artifact, first, "sse2", ""), Error.Allocation_Failed)
	_, _, query_error = retained_proc_target_features(artifact, first, nil, nil)
	testing.expect_value(t, query_error, Error.None)
	state.remaining = 100
	testing.expect_value(t, retained_proc_set_target_features(artifact, first, "sse2", ""), Error.None)
	data := (^Artifact_Data)(artifact)
	for len(data.pool) < cap(data.pool) {append(&data.pool, byte('x'))}
	record := data.proc_target_features[0]
	borrowed := pool_text(data, record.required_off, record.required_len)
	testing.expect_value(t, retained_proc_set_target_features(artifact, second, "", borrowed), Error.None)
	output: [4]u8
	_, length, result := retained_proc_target_features(artifact, second, nil, output[:])
	testing.expect_value(t, result, Error.None)
	testing.expect_value(t, string(output[:length]), "sse2")
	destroy_artifact(&artifact)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}
