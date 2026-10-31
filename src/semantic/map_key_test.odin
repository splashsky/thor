package semantic

import "../diagnostic"
import "../source"
import "core:testing"

@(test)
map_keys_check_recursive_value_components :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Block)
	integer, _ := artifact_integer(artifact, true, 0)
	any_type, _ := artifact_type(artifact, .Any)
	slice, _ := artifact_slice(artifact, integer)
	pointer, _ := artifact_pointer(artifact, slice)
	array, _ := artifact_array(artifact, any_type, 2)
	distinct_slice, _ := artifact_distinct(artifact, slice)
	alias, _ := artifact_alias(artifact, pointer)
	good_scope, _ := artifact_scope(artifact, scope, .Block)
	bad_scope, _ := artifact_scope(artifact, scope, .Block)
	_, _ = artifact_symbol(artifact, "a", good_scope, .Variable, pointer, false, {})
	_, _ = artifact_symbol(artifact, "b", bad_scope, .Variable, array, false, {})
	good, _ := artifact_struct(artifact, good_scope)
	bad, _ := artifact_struct(artifact, bad_scope)
	for id in ([?]Type_ID{integer, pointer, alias, good}) {
		valid, err := is_map_key_type(artifact, id)
		testing.expect_value(t, err, Error.None)
		testing.expect(t, valid, "key is comparable")
	}
	for id in ([?]Type_ID{any_type, slice, array, distinct_slice, bad}) {
		valid, err := is_map_key_type(artifact, id)
		testing.expect_value(t, err, Error.None)
		testing.expect(t, !valid, "key has an incomparable value")
	}
	_, invalid := is_map_key_type(artifact, 0)
	testing.expect_value(t, invalid, Error.Invalid_Type)
	messages: [1]diagnostic.Message
	labels: [1]diagnostic.Label
	text: [128]u8
	span := source.Span{1, 2, 5}
	found, err := check_invalid_map_key("[]int", span, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, messages[0].message, "Invalid type of a key for a map, got '[]int'")
	testing.expect_value(t, messages[0].primary, span)
	_, exhausted := check_invalid_map_key("any", span, messages[:0], labels[:], text[:])
	testing.expect_value(t, exhausted, Error.Exhausted)
}

@(test)
failed_type_name_reports_span_and_buffer_exhaustion :: proc(t: ^testing.T) {
	messages: [1]diagnostic.Message
	labels: [1]diagnostic.Label
	text: [128]u8
	span := source.Span{1, 4, 7}
	found, err := check_failed_type_name("Key", span, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, messages[0].message, "'Key' is not a type")
	testing.expect_value(t, messages[0].primary, span)
	_, exhausted := check_failed_type_name("Key", span, messages[:0], labels[:], text[:])
	testing.expect_value(t, exhausted, Error.Exhausted)
}

@(test)
literal_not_type_reports_span_and_buffer_exhaustion :: proc(t: ^testing.T) {
	messages: [1]diagnostic.Message
	labels: [1]diagnostic.Label
	text: [128]u8
	span := source.Span{1, 4, 5}
	found, err := check_literal_not_type("1", span, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, messages[0].message, "'1' is not a type")
	testing.expect_value(t, messages[0].primary, span)
	_, exhausted := check_literal_not_type("1", span, messages[:0], labels[:], text[:])
	testing.expect_value(t, exhausted, Error.Exhausted)
}

@(test)
map_keys_reject_structural_zero_size :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Block)
	integer, _ := artifact_integer(artifact, true, 0)
	zero_array, _ := artifact_array(artifact, integer, 0)
	nested_array, _ := artifact_array(artifact, zero_array, 3)
	empty_scope, _ := artifact_scope(artifact, scope, .Block)
	empty_struct, _ := artifact_struct(artifact, empty_scope)
	empty_union_scope, _ := artifact_scope(artifact, scope, .Block)
	empty_union, _ := artifact_union(artifact, empty_union_scope)
	zero_scope, _ := artifact_scope(artifact, scope, .Block)
	_, _ = artifact_symbol(artifact, "a", zero_scope, .Variable, zero_array, false, {})
	zero_struct, _ := artifact_struct(artifact, zero_scope)
	mixed_scope, _ := artifact_scope(artifact, scope, .Block)
	_, _ = artifact_symbol(artifact, "a", mixed_scope, .Variable, zero_array, false, {})
	_, _ = artifact_symbol(artifact, "b", mixed_scope, .Variable, integer, false, {})
	mixed_struct, _ := artifact_struct(artifact, mixed_scope)
	for id in ([?]Type_ID{zero_array, nested_array, empty_struct, empty_union, zero_struct}) {
		valid, err := is_map_key_type(artifact, id)
		testing.expect_value(t, err, Error.None)
		testing.expect(t, !valid, "zero-sized key is invalid")
	}
	valid, err := is_map_key_type(artifact, mixed_struct)
	testing.expect_value(t, err, Error.None)
	testing.expect(t, valid, "a nonzero field makes the aggregate nonzero")
	text, ok := render_deref_type(artifact, empty_union, test_description(), context.allocator)
	testing.expect(t, ok, "empty union renders")
	if ok { testing.expect_value(t, text, "union {}") }
}
