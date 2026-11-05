package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3fmt_field_align_layout and its wrapped form.
@(test)
retained_field_alignment_controls_nested_layout :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	byte, _ := retained_typed_basic(artifact, .U8)
	word, _ := retained_typed_basic(artifact, .U64)
	members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "a", members, .Variable, byte, false, {})
	b, _ := artifact_symbol(artifact, "b", members, .Variable, word, false, {})
	c, _ := artifact_symbol(artifact, "c", members, .Variable, byte, false, {})
	record, error := retained_struct_type(artifact, members, description = description, maximum = 4)
	if !testing.expect_value(t, error, Error.None) {return}
	size, alignment, extent_error := retained_type_extent(artifact, record, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(16))
	testing.expect_value(t, alignment, u64(4))
	offset, offset_error := retained_field_offset(artifact, record, b, description)
	testing.expect_value(t, offset_error, Error.None)
	testing.expect_value(t, offset, u64(4))
	offset, offset_error = retained_field_offset(artifact, record, c, description)
	testing.expect_value(t, offset_error, Error.None)
	testing.expect_value(t, offset, u64(12))
	array, _ := artifact_array(artifact, record, 2)
	size, alignment, extent_error = retained_type_extent(artifact, array, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(32))
	testing.expect_value(t, alignment, u64(4))
	outer_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "a", outer_scope, .Variable, byte, false, {})
	nested, _ := artifact_symbol(artifact, "b", outer_scope, .Variable, record, false, {})
	_, _ = artifact_symbol(artifact, "c", outer_scope, .Variable, byte, false, {})
	outer, _ := retained_struct_type(artifact, outer_scope)
	size, alignment, extent_error = retained_type_extent(artifact, outer, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(24))
	testing.expect_value(t, alignment, u64(4))
	offset, offset_error = retained_field_offset(artifact, outer, nested, description)
	testing.expect_value(t, offset_error, Error.None)
	testing.expect_value(t, offset, u64(4))
	raw_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "a", raw_scope, .Variable, byte, false, {})
	raw_field, _ := artifact_symbol(artifact, "b", raw_scope, .Variable, byte, false, {})
	raw, raw_error := retained_struct_type(artifact, raw_scope, raw_union = true, description = description, minimum = 8, maximum = 8)
	if !testing.expect_value(t, raw_error, Error.None) {return}
	size, alignment, extent_error = retained_type_extent(artifact, raw, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, alignment, u64(8))
	offset, offset_error = retained_field_offset(artifact, raw, raw_field, description)
	testing.expect_value(t, offset_error, Error.None)
	testing.expect_value(t, offset, u64(0))
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	size, alignment, extent_error = retained_type_extent(fork, outer, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(24))
	testing.expect_value(t, alignment, u64(4))
	other := description
	other.layout.pointer_size += 1
	_, _, extent_error = retained_type_extent(fork, record, other)
	testing.expect_value(t, extent_error, Error.Invalid_Kind)
	_, offset_error = retained_field_offset(fork, record, b, other)
	testing.expect_value(t, offset_error, Error.Invalid_Kind)
}

// Reference: m3fmt_field_align_inverted and its wrapped form.
@(test)
retained_field_alignment_conflict_without_source :: proc(t: ^testing.T) {
	messages: [1]diagnostic.Message
	text: [192]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	report: Uncovered_Report
	input := Retained_Check_Input{diagnostics = &sink}
	error := retained_field_alignment_conflict(input, 0, "min_field_align", 8, "greater", "max_field_align", 2, &report)
	testing.expect_value(t, error, Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{})
		testing.expect_value(t, messages[0].message, "#min_field_align(8) is defined to be greater than #max_field_align(2)")
		_, position_error := retained_program_position(messages[0], nil)
		testing.expect_value(t, position_error, Error.None)
	}

	@(test)
	retained_alignment_identity_uses_effective_aggregate_alignment :: proc(t: ^testing.T) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		description := target.windows_amd64()
		byte, _ := retained_typed_basic(artifact, .U8)
		word, _ := retained_typed_basic(artifact, .U64)
		members, _ := artifact_scope(artifact, 0, .Block)
		_, _ = artifact_symbol(artifact, "a", members, .Variable, byte, false, {})
		_, _ = artifact_symbol(artifact, "b", members, .Variable, word, false, {})
		clamped, clamped_error := retained_struct_type(artifact, members, description = description, maximum = 4)
		if !testing.expect_value(t, clamped_error, Error.None) {return}
		plain, _ := retained_struct_type(artifact, members)
		aligned, aligned_error := retained_struct_type(artifact, members, alignment = 4, description = description)
		if !testing.expect_value(t, aligned_error, Error.None) {return}
		wide, wide_error := retained_struct_type(artifact, members, alignment = 8, description = description)
		if !testing.expect_value(t, wide_error, Error.None) {return}
		equal, error := types_equal(artifact, clamped, plain)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, equal)
		equal, error = types_equal(artifact, clamped, aligned)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, equal)
		equal, error = types_equal(artifact, clamped, wide)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, !equal)
	}

	@(test)
	retained_layout_preserves_unclamped_type_extents :: proc(t: ^testing.T) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		byte, _ := retained_typed_basic(artifact, .U8)
		word, _ := retained_typed_basic(artifact, .U64)
		pointer, _ := artifact_pointer(artifact, word)
		alias, _ := artifact_alias(artifact, word)
		named, _ := artifact_distinct(artifact, word)
		array, _ := artifact_array(artifact, word, 3)
		slice, _ := artifact_slice(artifact, byte)
		dynamic_array, _ := retained_dynamic_array(artifact, byte)
		mapping, _ := artifact_map(artifact, byte, word)
		fixed, _ := retained_fixed_dynamic_array(artifact, byte, 3)
		vector, _ := retained_simd_type(artifact, byte, 4)
		floating, _ := retained_typed_basic(artifact, .F32)
		matrix_type, _ := retained_matrix_type(artifact, floating, 2, 3, false)
		tuple, _ := artifact_tuple(artifact, []Tuple_Element{{byte, ""}, {word, ""}})
		members, _ := artifact_scope(artifact, 0, .Block)
		_, _ = artifact_symbol(artifact, "a", members, .Variable, byte, false, {})
		_, _ = artifact_symbol(artifact, "b", members, .Variable, word, false, {})
		record, _ := retained_struct_type(artifact, members)
		union_type, _ := retained_test_union(artifact, []Type_ID{byte, word})
		description := target.windows_amd64()
		for id in ([?]Type_ID{byte, word, pointer, alias, named, array, slice, dynamic_array, mapping, fixed, vector, matrix_type, tuple, record, union_type}) {
			old_size, old_alignment, old_error := type_extent(artifact, id, description)
			size, alignment, error := retained_type_extent(artifact, id, description)
			testing.expect_value(t, error, old_error)
			testing.expect_value(t, size, old_size)
			testing.expect_value(t, alignment, old_alignment)
		}
	}
}
