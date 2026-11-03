package semantic

import "../target"
import "core:testing"

@(private="package", require_results)
retained_test_proc :: proc(artifact: Artifact, parameter, result: Type_ID, convention: string, count: int) -> (Type_ID, Error) {
	params, params_error := artifact_scope(artifact, 0, .Block)
	if params_error != .None {return 0, params_error}
	results, results_error := artifact_scope(artifact, 0, .Block)
	if results_error != .None {return 0, results_error}
	for _ in 0..<count {
		if error := retained_proc_add(artifact, params, results, false, "", parameter, {}); error != .None {
			return 0, error
		}
	}
	if result != 0 {
		if error := retained_proc_add(artifact, params, results, true, "", result, {}); error != .None {
			return 0, error
		}
	}
	return retained_proc_type(artifact, params, results, convention)
}

@(test)
retained_proc_identity_conventions_and_large_signatures :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	result_type, _ := retained_typed_basic(artifact, .U8)
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "x", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "x", result_type, {}), Error.Invalid_Value)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "value", result_type, {}), Error.None)
	named, named_error := retained_proc_type(artifact, params, results, "")
	if !testing.expect_value(t, named_error, Error.None) {return}
	plain, _ := retained_test_proc(artifact, integer, result_type, "odin", 1)
	equal, equal_error := types_equal(artifact, named, plain)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	c, _ := retained_test_proc(artifact, integer, result_type, "c", 1)
	cdecl, _ := retained_test_proc(artifact, integer, result_type, "cdecl", 1)
	equal, _ = types_equal(artifact, c, cdecl)
	testing.expect(t, equal)
	equal, _ = types_equal(artifact, c, plain)
	testing.expect(t, !equal)
	contextless, _ := retained_test_proc(artifact, integer, result_type, "contextless", 1)
	equal, _ = types_equal(artifact, contextless, plain)
	testing.expect(t, !equal)
	long_a, _ := retained_test_proc(artifact, integer, result_type, "", 40)
	long_b, _ := retained_test_proc(artifact, integer, result_type, "", 40)
	equal, _ = types_equal(artifact, long_a, long_b)
	testing.expect(t, equal)
	params_match, results_match, shape_error := proc_shape_match(artifact, long_a, long_b)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect(t, params_match && results_match)
	size, alignment, extent_error := type_extent(artifact, named, target.windows_amd64())
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, alignment, u64(8))
}

@(test)
retained_proc_shape_keeps_nested_calling_conventions :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	odin, _ := retained_test_proc(artifact, integer, 0, "odin", 1)
	c, _ := retained_test_proc(artifact, integer, 0, "c", 1)
	cdecl, _ := retained_test_proc(artifact, integer, 0, "cdecl", 1)
	outer_odin, _ := retained_test_proc(artifact, odin, odin, "", 1)
	outer_c, _ := retained_test_proc(artifact, c, c, "", 1)
	outer_cdecl, _ := retained_test_proc(artifact, cdecl, cdecl, "c", 1)
	params, results, match_error := proc_shape_match(artifact, outer_odin, outer_c)
	testing.expect_value(t, match_error, Error.None)
	testing.expect(t, !params && !results)
	params, results, match_error = proc_shape_match(artifact, outer_c, outer_cdecl)
	testing.expect_value(t, match_error, Error.None)
	testing.expect(t, params && results)
}
