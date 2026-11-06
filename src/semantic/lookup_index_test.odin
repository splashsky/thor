package semantic

import "core:mem"
import "core:testing"

@(private="package")
scope_name_linear_test :: proc(data: ^Artifact_Data, scope: Scope_ID, name: string, external: bool) -> Symbol_ID {
	for symbol, index in data.symbols {
		if symbol.scope == scope && name != "" && member_name(data, symbol) == name &&
		   (!external || !symbol.private) {return Symbol_ID(index + 1)}
	}
	return 0
}

@(test)
scope_name_index_preserves_visibility_fork_and_rollback :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Package)
	other, _ := artifact_scope(artifact, 0, .Package)
	private, _ := artifact_symbol(artifact, "name", scope, .Constant, 0, true, {})
	other_name, _ := artifact_symbol(artifact, "name", other, .Constant, 0, false, {})
	_, _ = artifact_symbol(artifact, "", scope, .Constant, 0, false, {})
	data := (^Artifact_Data)(artifact)
	testing.expect(t, len(data.scope_names) > 0)
	testing.expect_value(t, scope_member(data, scope, "name", false), private)
	testing.expect_value(t, scope_member(data, scope, "name", true), Symbol_ID(0))
	testing.expect_value(t, scope_member(data, other, "name", true), other_name)
	testing.expect_value(t, scope_member(data, scope, "", false), Symbol_ID(0))
	saved := retained_generic_checkpoint(checker)
	public, _ := artifact_symbol(artifact, "name", scope, .Constant, 0, false, {})
	_, _ = artifact_symbol(artifact, "name", scope, .Constant, 0, false, {})
	for i in 0..<80 {
		name := [3]u8{'x', u8(i / 10) + '0', u8(i % 10) + '0'}
		_, error := artifact_symbol(artifact, string(name[:]), scope, .Constant, 0, false, {})
		if !testing.expect_value(t, error, Error.None) {return}
	}
	testing.expect_value(t, scope_member(data, scope, "name", false), private)
	testing.expect_value(t, scope_member(data, scope, "name", true), public)
	for i in 0..<80 {
		name := [3]u8{'x', u8(i / 10) + '0', u8(i % 10) + '0'}
		testing.expect_value(t, scope_member(data, scope, string(name[:]), false),
		                     scope_name_linear_test(data, scope, string(name[:]), false))
		testing.expect_value(t, scope_member(data, other, string(name[:]), true),
		                     scope_name_linear_test(data, other, string(name[:]), true))
	}
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	retained_generic_rollback(checker, saved)
	testing.expect_value(t, scope_member(data, scope, "name", false), private)
	testing.expect_value(t, scope_member(data, scope, "name", true), Symbol_ID(0))
	testing.expect_value(t, scope_member(data, scope, "x00", false), Symbol_ID(0))
	reused, _ := artifact_symbol(artifact, "replacement", scope, .Constant, 0, false, {})
	testing.expect_value(t, reused, public)
	testing.expect_value(t, scope_member(data, scope, "replacement", true), reused)
	fork_data := (^Artifact_Data)(fork)
	testing.expect_value(t, scope_member(fork_data, scope, "name", true), public)
	testing.expect(t, scope_member(fork_data, scope, "x00", false) != 0)
	testing.expect_value(t, scope_member(fork_data, scope, "replacement", false), Symbol_ID(0))
}

@(test)
scope_name_index_allocation_failure_keeps_prefix :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	state := Return_Failure_Allocator{mem.tracking_allocator(&tracker), 1000}
	artifact, error := create_artifact(mem.Allocator{return_failure_allocator_proc, &state})
	if !testing.expect_value(t, error, Error.None) {return}
	scope, _ := artifact_scope(artifact, 0, .Package)
	state.remaining = 0
	_, blank_error := artifact_symbol(artifact, "_", scope, .Constant, 0, false, {})
	testing.expect_value(t, blank_error, Error.None)
	_, failed := artifact_symbol(artifact, "first", scope, .Constant, 0, false, {})
	testing.expect_value(t, failed, Error.Allocation_Failed)
	testing.expect_value(t, len((^Artifact_Data)(artifact).symbols), 1)
	state.remaining = 100
	first, first_error := artifact_symbol(artifact, "first", scope, .Constant, 0, false, {})
	testing.expect_value(t, first_error, Error.None)
	data := (^Artifact_Data)(artifact)
	testing.expect_value(t, scope_member(data, scope, "first", false), first)
	for i in 0..<15 {
		name := [3]u8{'x', u8(i / 10) + '0', u8(i % 10) + '0'}
		_, add_error := artifact_symbol(artifact, string(name[:]), scope, .Constant, 0, false, {})
		if !testing.expect_value(t, add_error, Error.None) {return}
	}
	symbols_before := len(data.symbols)
	state.remaining = 0
	_, growth_error := artifact_symbol(artifact, "growth", scope, .Constant, 0, false, {})
	testing.expect_value(t, growth_error, Error.Allocation_Failed)
	testing.expect_value(t, len(data.symbols), symbols_before)
	testing.expect_value(t, scope_member(data, scope, "first", false), first)
	state.remaining = 100
	growth, retry_error := artifact_symbol(artifact, "growth", scope, .Constant, 0, false, {})
	testing.expect_value(t, retry_error, Error.None)
	testing.expect_value(t, scope_member(data, scope, "growth", false), growth)
	destroy_artifact(&artifact)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}
