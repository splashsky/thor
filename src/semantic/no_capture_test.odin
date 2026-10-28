package semantic

import "../diagnostic"
import "../source"
import "core:testing"

@(test)
no_capture_checks_concrete_types_and_defers_polymorphic_types :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Block)
	integer, _ := artifact_integer(artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	poly, _ := artifact_poly(artifact, "T")
	poly_pointer, _ := artifact_pointer(artifact, poly)
	parameter, _ := artifact_symbol(artifact, "p", scope, .Variable, poly_pointer, false, {})
	messages: [2]diagnostic.Message
	labels: [2]diagnostic.Label
	text: [256]u8
	span := source.Span{1, 4, 5}
	for typ in ([?]Type_ID{poly, poly_pointer}) {
		count, err := check_no_capture_parameter(artifact, typ, span, context.allocator, messages[:], labels[:], text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 0)
	}
	count, err := check_no_capture_parameter(artifact, integer, span, context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, messages[0].message, "'#no_capture' can only be applied to pointer-like types")
	testing.expect_value(t, len(messages[0].notes), 1)
	if messages[0].notes != nil { delete(messages[0].notes, context.allocator) }
	count, err = check_no_capture_parameter(artifact, pointer, span, context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, messages[0].message, "'#no_capture' is currently reserved for future use")
	_, invalid := check_no_capture_parameter(artifact, 0, span, context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, invalid, Error.Invalid_Type)
	_, exhausted := check_no_capture_parameter(artifact, integer, span, context.allocator, messages[:0], labels[:], text[:])
	testing.expect_value(t, exhausted, Error.Exhausted)
	testing.expect_value(t, artifact_mark_parameter_no_capture(artifact, parameter), Error.None)
	info, info_error := symbol_info(artifact, parameter)
	testing.expect_value(t, info_error, Error.None)
	testing.expect(t, info.no_capture, "deferred policy is retained")
	testing.expect_value(t, artifact_assign_symbol_type(artifact, parameter, integer), Error.Invalid_Type)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, parameter, .Constant), Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	testing.expect_value(t, artifact_mark_parameter_no_capture(artifact, parameter), Error.Published)
}
