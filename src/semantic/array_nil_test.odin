package semantic

import "../source"
import "core:testing"

@(test)
array_nil_elements_validate_and_survive_publication :: proc(t: ^testing.T) {
	artifact, err := create_artifact(context.allocator)
	testing.expect_value(t, err, Error.None)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	array, _ := artifact_array(artifact, pointer, 1)
	diagnostics: declare_case
	nil_value, found, nil_error := check_composite_nil(artifact, pointer, source.Span{1, 3, 6}, "nil", "", declare_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, nil_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect(t, nil_value.constant != 0 && nil_value.known_nil, "typed nil is retained")
	constant, array_error := artifact_constant_array(artifact, array, []Array_Constant_Element{{0, nil_value.constant}})
	testing.expect_value(t, array_error, Error.None)
	element, present, get_error := array_constant_element(artifact, constant, 0)
	testing.expect_value(t, get_error, Error.None)
	testing.expect(t, present, "nil element is present")
	testing.expect_value(t, element, nil_value.constant)
	_, found, nil_error = check_composite_nil(artifact, integer, source.Span{1, 3, 6}, "nil", "", declare_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, nil_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
union_nil_elements_obey_attached_policy :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	fields := aggregate_member_scope(t, artifact)
	allowed, _ := artifact_union(artifact, fields)
	forbidden, _ := artifact_union(artifact, fields)
	diagnostics: declare_case
	found, err := attach_aggregate_policy(artifact, allowed, {}, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 0)
	found, err = attach_aggregate_policy(artifact, forbidden, {no_nil = true}, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 0)
	value: Operand
	value, found, err = check_composite_nil(artifact, allowed, {}, "nil", "", declare_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect(t, value.constant != 0, "nilable union element is constant")
	_, found, err = check_composite_nil(artifact, forbidden, {}, "nil", "U", declare_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'U' from 'untyped nil'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
