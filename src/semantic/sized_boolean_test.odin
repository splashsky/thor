package semantic

import "core:testing"

@(test)
sized_boolean_identity_and_layout :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	plain, _ := artifact_type(artifact, .Boolean)
	widths := [?]u16{8, 16, 32, 64}
	sizes := [?]u64{1, 2, 4, 8}
	for bits, i in widths {
		id, err := artifact_boolean(artifact, bits)
		testing.expect_value(t, err, Error.None)
		same, _ := artifact_boolean(artifact, bits)
		equal, _ := types_equal(artifact, id, same)
		testing.expect(t, equal, "matching widths have matching identity")
		equal_plain, _ := types_equal(artifact, id, plain)
		testing.expect(t, !equal_plain, "plain and sized booleans differ")
		size, align, layout_err := type_extent(artifact, id, host64_extents(), test_description())
		testing.expect_value(t, layout_err, Error.None)
		testing.expect_value(t, size, sizes[i])
		testing.expect_value(t, align, sizes[i])
		if i > 0 {
			previous, _ := artifact_boolean(artifact, widths[i-1])
			equal_previous, _ := types_equal(artifact, id, previous)
			testing.expect(t, !equal_previous, "different widths have different identities")
		}
	}
	custom := host64_extents()
	custom.int_64 = {8, 4}
	wide, _ := artifact_boolean(artifact, 64)
	_, custom_align, custom_error := type_extent(artifact, wide, custom, test_description())
	testing.expect_value(t, custom_error, Error.None)
	testing.expect_value(t, custom_align, u64(4))
	_, err := artifact_boolean(artifact, 24)
	testing.expect_value(t, err, Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
