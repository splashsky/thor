package semantic

import "../diagnostic"
import "../source"
import "core:testing"

@(test)
by_ptr_checks_and_retains_parameter_policy :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Block)
	integer, _ := artifact_integer(artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	poly, _ := artifact_poly(artifact, "T")
	parameter, _ := artifact_symbol(artifact, "p", scope, .Variable, integer, false, {})
	messages: [2]diagnostic.Message
	labels: [2]diagnostic.Label
	text: [256]u8
	span := source.Span{1, 4, 5}
	for typ in ([?]Type_ID{integer, poly}) {
		count, err := check_by_ptr_parameter(artifact, typ, span, messages[:], labels[:], text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 0)
	}
	count, err := check_by_ptr_parameter(artifact, pointer, span, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, messages[0].message, "'#by_ptr' can only be applied to non-pointer-like parameters")
	testing.expect_value(t, messages[0].primary, span)
	testing.expect_value(t, artifact_mark_parameter_by_ptr(artifact, parameter), Error.None)
	info, info_error := symbol_info(artifact, parameter)
	testing.expect_value(t, info_error, Error.None)
	testing.expect(t, info.by_ptr, "passing policy is retained")
	testing.expect_value(t, artifact_assign_symbol_type(artifact, parameter, pointer), Error.Invalid_Type)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, parameter, .Constant), Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	testing.expect_value(t, artifact_mark_parameter_by_ptr(artifact, parameter), Error.Published)
}
