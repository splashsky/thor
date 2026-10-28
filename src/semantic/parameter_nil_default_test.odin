package semantic

import "core:testing"

@(test)
parameter_nil_defaults_are_distinct_from_tombstones :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Block)
	integer, _ := artifact_integer(artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	nil_param, _ := artifact_symbol(artifact, "p", scope, .Variable, pointer, false, {})
	bad_param, _ := artifact_symbol(artifact, "x", scope, .Variable, integer, false, {})
	tombstone, _ := artifact_symbol(artifact, "y", scope, .Variable, integer, false, {})
	testing.expect_value(t, artifact_param_default_nil(artifact, bad_param, "nil"), Error.Invalid_Type)
	testing.expect_value(t, artifact_param_default_nil(artifact, nil_param, "cast(^int)nil"), Error.None)
	testing.expect_value(t, artifact_assign_symbol_type(artifact, nil_param, integer), Error.Invalid_Type)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, nil_param, .Constant), Error.Invalid_Kind)
	testing.expect_value(t, artifact_param_default(artifact, tombstone, 0, ""), Error.None)
	value, is_nil, found, error := parameter_default_value(artifact, nil_param)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value, Constant_ID(0))
	testing.expect(t, is_nil && found, "nil default is recorded")
	_, is_nil, found, error = parameter_default_value(artifact, tombstone)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, found && !is_nil, "failed default is not nil")
	_, _, found, error = parameter_default_value(artifact, bad_param)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !found, "invalid nil default appends nothing")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
