package semantic

import "core:testing"

// Reference: m3_typeid_optional_proc.
@(test)
retained_typeid_optional_procedure_values :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	allocator_error, _ := artifact_distinct(artifact, integer)
	testing.expect_value(t, retained_typeid_bind_name(artifact, allocator_error, "runtime::Allocator_Error"), Error.None)
	for example in ([?]struct {second: Type_ID, policy: Retained_Proc_Optional, value: u64}{
		{boolean, .Boolean, 4751894865279053643},
		{allocator_error, .Allocator_Error, 8011173698886564944},
	}) {
		params, _ := artifact_scope(artifact, 0, .Block)
		results, _ := artifact_scope(artifact, 0, .Block)
		_ = retained_proc_add(artifact, params, results, true, "", integer, {})
		_ = retained_proc_add(artifact, params, results, true, "", example.second, {})
		expected_error := allocator_error if example.policy == .Allocator_Error else Type_ID(0)
		type, type_error := retained_proc_type(artifact, params, results, "", optional = example.policy, allocator_error_type = expected_error)
		testing.expect_value(t, type_error, Error.None)
		value, error := retained_typeid_value(artifact, type, .Canonical_SipHash24, false, context.allocator)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value, example.value)
	}
}
