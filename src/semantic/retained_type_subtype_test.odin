package semantic

import "../target"
import "core:mem"
import "core:testing"

// Reference: m3_type_using_subtype_pointer.
@(test)
retained_pointer_subtype_records_nested_adjustment :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	i64_type, _ := retained_typed_basic(artifact, .I64)
	base_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "value", base_scope, .Variable, i64_type, false, {})
	base, _ := retained_struct_type(artifact, base_scope)
	named_base, _ := artifact_distinct(artifact, base)
	middle_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "pad_middle", middle_scope, .Variable, u8_type, false, {})
	inner, _ := artifact_symbol(artifact, "base", middle_scope, .Variable, named_base, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, middle_scope, inner, {}), Error.None)
	middle, _ := retained_struct_type(artifact, middle_scope)
	named_middle, _ := artifact_distinct(artifact, middle)
	outer_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "pad_outer", outer_scope, .Variable, u32_type, false, {})
	outer_field, _ := artifact_symbol(artifact, "middle", outer_scope, .Variable, named_middle, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, outer_scope, outer_field, {}), Error.None)
	outer, _ := retained_struct_type(artifact, outer_scope)
	outer_pointer, _ := artifact_pointer(artifact, outer)
	base_pointer, _ := artifact_pointer(artifact, named_base)
	id, found, error := retained_record_pointer_subtype(artifact, outer_pointer, base_pointer, description)
	if !testing.expect_value(t, error, Error.None) || !testing.expect(t, found) {return}
	info, info_error := retained_pointer_subtype_info(artifact, id, description)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.source, outer_pointer)
	testing.expect_value(t, info.destination, base_pointer)
	testing.expect_value(t, info.offset, u64(16))
	testing.expect_value(t, info.count, 2)
	first, first_error := retained_pointer_subtype_step(artifact, id, 0, description)
	second, second_error := retained_pointer_subtype_step(artifact, id, 1, description)
	testing.expect_value(t, first_error, Error.None)
	testing.expect_value(t, second_error, Error.None)
	testing.expect_value(t, first, outer_field)
	testing.expect_value(t, second, inner)
	_, bad_index := retained_pointer_subtype_step(artifact, id, 2, description)
	testing.expect_value(t, bad_index, Error.Invalid_Value)
	other_description := description
	other_description.layout.pointer_size += 1
	_, wrong_layout := retained_pointer_subtype_info(artifact, id, other_description)
	testing.expect_value(t, wrong_layout, Error.Invalid_Kind)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	destroy_artifact(&artifact)
	fork_info, fork_info_error := retained_pointer_subtype_info(fork, id, description)
	testing.expect_value(t, fork_info_error, Error.None)
	testing.expect_value(t, fork_info.offset, u64(16))
}

@(test)
retained_pointer_subtype_selects_first_and_rejects_stale_paths :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	byte_type, _ := retained_typed_basic(artifact, .U8)
	integer, _ := retained_typed_basic(artifact, .Int)
	base_scope, _ := artifact_scope(artifact, 0, .Block)
	base, _ := retained_struct_type(artifact, base_scope)
	named_base, _ := artifact_distinct(artifact, base)
	scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "pad", scope, .Variable, byte_type, false, {})
	first, _ := artifact_symbol(artifact, "first", scope, .Variable, named_base, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, scope, first, {}), Error.None)
	_, _ = artifact_symbol(artifact, "gap", scope, .Variable, integer, false, {})
	second, _ := artifact_symbol(artifact, "second", scope, .Variable, named_base, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, scope, second, {}), Error.None)
	record, _ := retained_struct_type(artifact, scope)
	source, _ := artifact_pointer(artifact, record)
	destination, _ := artifact_pointer(artifact, named_base)
	id, found, error := retained_record_pointer_subtype(artifact, source, destination, description)
	if !testing.expect_value(t, error, Error.None) || !testing.expect(t, found) {return}
	info, info_error := retained_pointer_subtype_info(artifact, id, description)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.offset, u64(1))
	step, step_error := retained_pointer_subtype_step(artifact, id, 0, description)
	testing.expect_value(t, step_error, Error.None)
	testing.expect_value(t, step, first)
	testing.expect_value(t, artifact_assign_symbol_type(artifact, first, integer), Error.None)
	_, stale := retained_pointer_subtype_info(artifact, id, description)
	testing.expect_value(t, stale, Error.Uncovered_Construct)
}

@(test)
retained_pointer_subtype_fails_closed_for_pointer_carriers :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	base_scope, _ := artifact_scope(artifact, 0, .Block)
	base, _ := retained_struct_type(artifact, base_scope)
	named_base, _ := artifact_distinct(artifact, base)
	base_pointer, _ := artifact_pointer(artifact, named_base)
	scope, _ := artifact_scope(artifact, 0, .Block)
	member, _ := artifact_symbol(artifact, "base", scope, .Variable, base_pointer, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, scope, member, {}), Error.None)
	outer, _ := retained_struct_type(artifact, scope)
	outer_pointer, _ := artifact_pointer(artifact, outer)
	_, found, error := retained_record_pointer_subtype(artifact, outer_pointer, base_pointer, target.windows_amd64())
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect(t, !found)
	unrelated_scope, _ := artifact_scope(artifact, 0, .Block)
	unrelated, _ := retained_struct_type(artifact, unrelated_scope)
	unrelated_pointer, _ := artifact_pointer(artifact, unrelated)
	_, found, error = retained_record_pointer_subtype(artifact, unrelated_pointer, base_pointer, target.windows_amd64())
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !found)
	_, _, error = retained_record_pointer_subtype(artifact, unrelated_pointer, base_pointer, {})
	testing.expect_value(t, error, Error.Invalid_Kind)
}

@(test)
retained_pointer_subtype_fails_closed_for_cycles :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	left, _ := artifact_reserve_named(artifact)
	right, _ := artifact_reserve_named(artifact)
	left_scope, _ := artifact_scope(artifact, 0, .Block)
	right_scope, _ := artifact_scope(artifact, 0, .Block)
	left_member, _ := artifact_symbol(artifact, "right", left_scope, .Variable, right, false, {})
	right_member, _ := artifact_symbol(artifact, "left", right_scope, .Variable, left, false, {})
	left_struct, _ := retained_struct_type(artifact, left_scope)
	right_struct, _ := retained_struct_type(artifact, right_scope)
	testing.expect_value(t, artifact_complete_named(artifact, left, left_struct), Error.None)
	testing.expect_value(t, artifact_complete_named(artifact, right, right_struct), Error.None)
	testing.expect_value(t, artifact_using(artifact, left_scope, right_scope, left_member, {}), Error.None)
	testing.expect_value(t, artifact_using(artifact, right_scope, left_scope, right_member, {}), Error.None)
	goal_scope, _ := artifact_scope(artifact, 0, .Block)
	goal, _ := retained_struct_type(artifact, goal_scope)
	source, _ := artifact_pointer(artifact, left)
	destination, _ := artifact_pointer(artifact, goal)
	_, found, error := retained_record_pointer_subtype(artifact, source, destination, target.windows_amd64())
	testing.expect(t, error != .None)
	testing.expect(t, !found)
}

@(test)
retained_pointer_subtype_allocation_failure_keeps_records_valid :: proc(t: ^testing.T) {
	state := Return_Failure_Allocator{context.allocator, 1000}
	artifact, artifact_error := create_artifact(mem.Allocator{return_failure_allocator_proc, &state})
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	base_scope, _ := artifact_scope(artifact, 0, .Block)
	base, _ := retained_struct_type(artifact, base_scope)
	base_pointer, _ := artifact_pointer(artifact, base)
	outer_scope, _ := artifact_scope(artifact, 0, .Block)
	field, _ := artifact_symbol(artifact, "base", outer_scope, .Variable, base, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, outer_scope, field, {}), Error.None)
	outer, _ := retained_struct_type(artifact, outer_scope)
	outer_pointer, _ := artifact_pointer(artifact, outer)
	state.remaining = 0
	_, found, failure := retained_record_pointer_subtype(artifact, outer_pointer, base_pointer, target.windows_amd64())
	testing.expect_value(t, failure, Error.Allocation_Failed)
	testing.expect(t, !found)
	testing.expect_value(t, len((^Artifact_Data)(artifact).pointer_subtypes), 0)
	state.remaining = 100
	id: Retained_Pointer_Subtype_ID
	error: Error
	id, found, error = retained_record_pointer_subtype(artifact, outer_pointer, base_pointer, target.windows_amd64())
	testing.expect_value(t, error, Error.None)
	testing.expect(t, found)
	info, info_error := retained_pointer_subtype_info(artifact, id, target.windows_amd64())
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.offset, u64(0))
}
