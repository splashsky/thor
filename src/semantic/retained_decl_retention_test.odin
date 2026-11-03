package semantic

import "core:mem"
import "core:testing"

@(test)
retention_records_survive_publication_and_fork :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 32)
	entry, _ := artifact_symbol(artifact, "entry", scope, .Procedure, 0, false, {1, 0, 5})
	helper, _ := artifact_symbol(artifact, "helper", scope, .Procedure, 0, false, {1, 6, 12})
	root := Retention_Root{symbol = entry, reason = .Entry, span = {1, 0, 5}}
	reflection := Retention_Root{type = integer, reason = .Reflection}
	call := Retention_Dependency{owner = entry, symbol = helper, reason = .Runtime_Support, span = {1, 20, 23}}
	type_info := Retention_Dependency{owner = helper, type = integer, reason = .Type_Info, span = {1, 25, 30}}
	cycle := Retention_Dependency{owner = helper, symbol = entry, reason = .Reference}
	for item in ([?]Retention_Root{root, reflection, root}) {
		if !testing.expect_value(t, artifact_record_retention_root(artifact, item), Error.None) {return}
	}
	for item in ([?]Retention_Dependency{call, type_info, cycle, call}) {
		if !testing.expect_value(t, artifact_record_retention_dependency(artifact, item), Error.None) {return}
	}
	invalid := Retention_Dependency{owner = entry, type = integer, reason = .Runtime_Support}
	testing.expect_value(t, artifact_record_retention_dependency(artifact, invalid), Error.Invalid_Value)
	invalid = {owner = 99, symbol = helper, reason = .Reference}
	testing.expect_value(t, artifact_record_retention_dependency(artifact, invalid), Error.Invalid_Symbol)
	invalid = {owner = entry, type = Type_ID(99), reason = .Type_Info}
	testing.expect_value(t, artifact_record_retention_dependency(artifact, invalid), Error.Invalid_Type)
	invalid = {owner = entry, symbol = helper, reason = .Invalid}
	testing.expect_value(t, artifact_record_retention_dependency(artifact, invalid), Error.Invalid_Kind)
	invalid = {owner = entry, symbol = helper, reason = .Reference, span = {1, 2, 1}}
	testing.expect_value(t, artifact_record_retention_dependency(artifact, invalid), Error.Invalid_Value)
	bad_root := Retention_Root{symbol = entry, type = integer, reason = .Reflection}
	testing.expect_value(t, artifact_record_retention_root(artifact, bad_root), Error.Invalid_Value)
	_, out_of_range_error := retention_dependency_at(artifact, -1)
	testing.expect_value(t, out_of_range_error, Error.Invalid_Value)
	branch, branch_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, branch_error, Error.None) {return}
	defer destroy_artifact(&branch)
	other := Retention_Root{symbol = helper, reason = .Export, span = {1, 6, 12}}
	testing.expect_value(t, artifact_record_retention_root(branch, other), Error.None)
	if !testing.expect_value(t, publish_artifact(artifact), Error.None) ||
	   !testing.expect_value(t, publish_artifact(branch), Error.None) {return}
	testing.expect_value(t, artifact_record_retention_dependency(artifact, call), Error.Published)
	destroy_artifact(&artifact)
	root_count, root_count_error := retention_root_count(branch)
	dependency_count, dependency_count_error := retention_dependency_count(branch)
	testing.expect_value(t, root_count_error, Error.None)
	testing.expect_value(t, dependency_count_error, Error.None)
	testing.expect_value(t, root_count, 3)
	testing.expect_value(t, dependency_count, 3)
	for expected, i in ([?]Retention_Root{root, reflection, other}) {
		actual, error := retention_root_at(branch, i)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, actual, expected)
	}
	for expected, i in ([?]Retention_Dependency{call, type_info, cycle}) {
		actual, error := retention_dependency_at(branch, i)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, actual, expected)
	}
	published_fork, published_fork_error := fork_artifact(branch, context.allocator)
	if !testing.expect_value(t, published_fork_error, Error.None) {return}
	defer destroy_artifact(&published_fork)
	testing.expect_value(t, artifact_record_retention_dependency(published_fork, {owner = entry, symbol = entry, reason = .Reference}), Error.None)
	branch_count, _ := retention_dependency_count(branch)
	fork_count, _ := retention_dependency_count(published_fork)
	testing.expect_value(t, branch_count, 3)
	testing.expect_value(t, fork_count, 4)
}

@(test)
retention_allocation_failure_keeps_records :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	state := Return_Failure_Allocator{mem.tracking_allocator(&tracker), 1000}
	allocator := mem.Allocator{procedure = return_failure_allocator_proc, data = &state}
	artifact, artifact_error := create_artifact(allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	entry, _ := artifact_symbol(artifact, "entry", scope, .Procedure, 0, false, {1, 0, 5})
	state.remaining = 0
	root := Retention_Root{symbol = entry, reason = .Entry}
	testing.expect_value(t, artifact_record_retention_root(artifact, root), Error.Allocation_Failed)
	count, count_error := retention_root_count(artifact)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 0)
	state.remaining = 1000
	testing.expect_value(t, artifact_record_retention_root(artifact, root), Error.None)
	count, _ = retention_root_count(artifact)
	testing.expect_value(t, count, 1)
}
