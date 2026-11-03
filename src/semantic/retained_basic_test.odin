package semantic

import "../target"
import "core:testing"

@(test)
retained_basic_identity_and_layout :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	byte, _ := retained_typed_basic(artifact, .Byte)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	rune_type, _ := retained_typed_basic(artifact, .Rune)
	i32_type, _ := retained_typed_basic(artifact, .I32)
	bool_type, _ := retained_typed_basic(artifact, .Bool)
	b8_type, _ := retained_typed_basic(artifact, .B8)
	u16_type, _ := retained_typed_basic(artifact, .U16)
	u16le_type, _ := retained_typed_basic(artifact, .U16le)
	legacy_u8, _ := artifact_integer(artifact, false, 8)
	legacy_i32, _ := artifact_integer(artifact, true, 32)
	untyped_rune, _ := retained_untyped_basic(artifact, .Rune)
	untyped_integer, _ := retained_untyped_basic(artifact, .Integer)
	untyped_bool, _ := retained_untyped_basic(artifact, .Bool)
	untyped_bool_2, _ := retained_untyped_basic(artifact, .Bool)
	for pair in ([?][3]Type_ID{
		{byte, u8_type, 1},
		{byte, legacy_u8, 1},
		{rune_type, i32_type, 0},
		{rune_type, legacy_i32, 0},
		{i32_type, legacy_i32, 1},
		{bool_type, b8_type, 0},
		{u16_type, u16le_type, 0},
		{untyped_rune, untyped_integer, 0},
		{untyped_bool, bool_type, 0},
		{untyped_bool, untyped_bool_2, 1},
	}) {
		equal, equal_error := types_equal(artifact, pair[0], pair[1])
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, pair[2] == 1)
	}
	alias, _ := artifact_alias(artifact, untyped_rune)
	basic, info_error := retained_basic_info(artifact, alias)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Rune)
	named, _ := artifact_distinct(artifact, i32_type)
	_, distinct_error := retained_basic_info(artifact, named)
	testing.expect_value(t, distinct_error, Error.Invalid_Kind)
	pointer_a, _ := artifact_pointer(artifact, byte)
	pointer_b, _ := artifact_pointer(artifact, u8_type)
	pointers_equal, pointers_error := types_equal(artifact, pointer_a, pointer_b)
	testing.expect_value(t, pointers_error, Error.None)
	testing.expect(t, pointers_equal)
	description := target.windows_amd64()
	description.layout.basic.integer_32 = {7, 2}
	size, alignment, extent_error := type_extent(artifact, rune_type, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(7))
	testing.expect_value(t, alignment, u64(2))
	_, _, untyped_error := type_extent(artifact, untyped_rune, description)
	testing.expect_value(t, untyped_error, Error.Invalid_Kind)
	_, invalid_typed := retained_typed_basic(artifact, .Invalid)
	_, invalid_untyped := retained_untyped_basic(artifact, .Invalid)
	testing.expect_value(t, invalid_typed, Error.Invalid_Kind)
	testing.expect_value(t, invalid_untyped, Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
}
