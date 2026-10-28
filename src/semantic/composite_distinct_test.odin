package semantic

import "core:testing"

@(test)
composite_fields_follow_distinct_and_alias_chains :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	base := composite_struct_fixture(t, artifact)
	if base == 0 { return }
	current := base
	for _ in 0..<70 {
		wrapped, distinct_error := artifact_distinct(artifact, current)
		testing.expect_value(t, distinct_error, Error.None)
		current, distinct_error = artifact_alias(artifact, wrapped)
		testing.expect_value(t, distinct_error, Error.None)
	}
	fields: [1]Composite_Field
	count, is_struct, err := composite_fields(artifact, current, fields[:])
	testing.expect_value(t, err, Error.None)
	testing.expect(t, is_struct, "distinct struct retains its fields")
	testing.expect_value(t, count, 2)
	testing.expect_value(t, fields[0].name, "x")
	integer, _ := artifact_integer(artifact, true, 0)
	distinct_integer, _ := artifact_distinct(artifact, integer)
	_, is_struct, err = composite_fields(artifact, distinct_integer, fields[:])
	testing.expect_value(t, err, Error.None)
	testing.expect(t, !is_struct, "distinct non-struct remains non-struct")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
