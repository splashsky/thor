package semantic

import "core:testing"
import "../target"

@(test)
raw_pointer_has_owned_identity_and_target_extent :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) { return }
	defer destroy_artifact(&artifact)
	raw, raw_error := artifact_type(artifact, .Raw_Pointer)
	second, second_error := artifact_type(artifact, .Raw_Pointer)
	integer, _ := artifact_integer(artifact, true, 32)
	pointer, pointer_error := artifact_pointer(artifact, integer)
	testing.expect_value(t, raw_error, Error.None)
	testing.expect_value(t, second_error, Error.None)
	testing.expect_value(t, pointer_error, Error.None)
	equal, equal_error := types_equal(artifact, raw, second)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	pointer_equal, pointer_equal_error := types_equal(artifact, raw, pointer)
	testing.expect_value(t, pointer_equal_error, Error.None)
	testing.expect(t, !pointer_equal)
	prims := host64_extents()
	prims.pointer_sized = {4, 4}
	size, align, extent_error := type_extent(artifact, raw, prims, target.Description{pointer_bits = 32, byte_order = .Little})
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(4))
	testing.expect_value(t, align, u64(4))
	prims.pointer_sized = {8, 8}
	size64, align64, extent64_error := type_extent(artifact, raw, prims, test_description())
	testing.expect_value(t, extent64_error, Error.None)
	testing.expect_value(t, size64, u64(8))
	testing.expect_value(t, align64, u64(8))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
