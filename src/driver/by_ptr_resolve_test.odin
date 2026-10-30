package driver

import "../semantic"
import "core:testing"

@(test)
resolved_proc_retains_by_ptr_parameter_policy :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "proc(#by_ptr p: int) -> (r: int)", &fixture) { return }
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) { return }
	resolved, err := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	if !testing.expect_value(t, err, Resolve_Error.None) { return }
	info, info_err := semantic.type_info(artifact, resolved.pattern)
	if !testing.expect_value(t, info_err, semantic.Error.None) { return }
	parameter, lookup_err := semantic.lookup_name(artifact, info.params, "p")
	if !testing.expect_value(t, lookup_err, semantic.Error.None) { return }
	param_info, param_error := semantic.symbol_info(artifact, parameter)
	testing.expect_value(t, param_error, semantic.Error.None)
	testing.expect(t, param_info.by_ptr, "by-pointer policy is recorded on the parameter")
	result, result_error := semantic.lookup_name(artifact, info.results, "r")
	if !testing.expect_value(t, result_error, semantic.Error.None) { return }
	result_info, result_info_error := semantic.symbol_info(artifact, result)
	testing.expect_value(t, result_info_error, semantic.Error.None)
	testing.expect(t, !result_info.by_ptr, "result symbols do not acquire parameter policy")
}
