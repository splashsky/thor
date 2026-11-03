package semantic

import "../target"
import "core:testing"

@(test)
retained_tuple_order_identity_extent_and_fork :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	alias, _ := artifact_alias(artifact, u8_type)
	elements := [?]Type_ID{u8_type, u32_type}
	tuple, error := retained_tuple_type(artifact, elements[:])
	if !testing.expect_value(t, error, Error.None) {return}
	elements[0] = u32_type
	count, count_error := retained_tuple_count(artifact, tuple)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 2)
	first, first_error := retained_tuple_element(artifact, tuple, 0)
	second, second_error := retained_tuple_element(artifact, tuple, 1)
	testing.expect_value(t, first_error, Error.None)
	testing.expect_value(t, second_error, Error.None)
	testing.expect_value(t, first, u8_type)
	testing.expect_value(t, second, u32_type)
	_, error = retained_tuple_element(artifact, tuple, -1)
	testing.expect_value(t, error, Error.Invalid_Value)
	_, error = retained_tuple_element(artifact, tuple, 2)
	testing.expect_value(t, error, Error.Invalid_Value)
	_, error = retained_tuple_count(artifact, u8_type)
	testing.expect_value(t, error, Error.Invalid_Kind)
	_, error = retained_tuple_type(artifact, []Type_ID{0})
	testing.expect_value(t, error, Error.Invalid_Type)
	same, _ := retained_tuple_type(artifact, []Type_ID{alias, u32_type})
	reordered, _ := retained_tuple_type(artifact, []Type_ID{u32_type, u8_type})
	shorter, _ := retained_tuple_type(artifact, []Type_ID{u8_type})
	empty, _ := retained_tuple_type(artifact, nil)
	for example in ([?]struct {other: Type_ID, equal: bool}{
		{same, true}, {reordered, false}, {shorter, false}, {empty, false},
	}) {
		equal, equal_error := types_equal(artifact, tuple, example.other)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, example.equal)
	}
	size, alignment, extent_error := type_extent(artifact, tuple, target.windows_amd64())
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, alignment, u64(4))
	size, alignment, extent_error = type_extent(artifact, empty, target.windows_amd64())
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(0))
	testing.expect_value(t, alignment, u64(1))
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	destroy_artifact(&artifact)
	first, first_error = retained_tuple_element(fork, tuple, 0)
	testing.expect_value(t, first_error, Error.None)
	testing.expect_value(t, first, u8_type)
}
