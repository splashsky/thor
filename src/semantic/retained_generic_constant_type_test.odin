package semantic

import "../target"
import "core:testing"

// Reference: m3fmt_generic_constant_types and m3fmt_generic_constant_invalid.
@(test)
retained_generic_constant_types_follow_elements :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	members, _ := artifact_scope(artifact, 0, .Block)
	integer, _ := retained_typed_basic(artifact, .I32)
	enum_type, enum_error := retained_enum_type(artifact, members, integer, target.windows_amd64())
	if !testing.expect_value(t, enum_error, Error.None) {return}
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	array, _ := artifact_array(artifact, enum_type, 2)
	nested, _ := artifact_array(artifact, array, 2)
	slice, _ := artifact_slice(artifact, integer)
	array_of_slice, _ := artifact_array(artifact, slice, 2)
	for example in ([?]struct {type: Type_ID, valid: bool}{
		{integer, true}, {enum_type, true}, {array, true}, {nested, true},
		{slice, false}, {array_of_slice, false},
	}) {
		valid, error := retained_generic_constant_type(artifact, example.type)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, valid, example.valid)
	}
}
