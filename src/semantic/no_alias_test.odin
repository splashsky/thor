package semantic

import "../diagnostic"
import "../source"
import "core:testing"

@(test)
no_alias_checks_pointer_like_parameter_types :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	multi, _ := artifact_multi_pointer(artifact, integer)
	raw, _ := artifact_type(artifact, .Raw_Pointer)
	cstring, _ := artifact_type(artifact, .CString)
	distinct_pointer, _ := artifact_distinct(artifact, pointer)
	alias_pointer, _ := artifact_alias(artifact, distinct_pointer)
	slice, _ := artifact_slice(artifact, integer)
	distinct_int, _ := artifact_distinct(artifact, integer)
	poly, _ := artifact_poly(artifact, "T")
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	procedure, _ := artifact_proc(artifact, params, results, "")
	messages: [2]diagnostic.Message
	labels: [2]diagnostic.Label
	text: [256]u8
	span := source.Span{1, 3, 4}
	for id in ([?]Type_ID{pointer, multi, raw, cstring, distinct_pointer, alias_pointer, procedure}) {
		count, err := check_no_alias_parameter(artifact, id, span, messages[:], labels[:], text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 0)
	}
	for id in ([?]Type_ID{integer, slice, distinct_int, poly}) {
		count, err := check_no_alias_parameter(artifact, id, span, messages[:], labels[:], text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, messages[0].message, "'#no_alias' can only be applied to pointer-like type parameters")
		testing.expect_value(t, messages[0].primary, span)
	}
	_, invalid := check_no_alias_parameter(artifact, 0, span, messages[:], labels[:], text[:])
	testing.expect_value(t, invalid, Error.Invalid_Type)
	_, exhausted := check_no_alias_parameter(artifact, integer, span, messages[:0], labels[:], text[:])
	testing.expect_value(t, exhausted, Error.Exhausted)
}
