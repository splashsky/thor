package semantic

import "../diagnostic"
import "../source"
import "core:testing"

@(test)
missing_composite_type_reports_literal_span :: proc(t: ^testing.T) {
	messages: [1]diagnostic.Message
	labels: [1]diagnostic.Label
	text: [128]u8
	span := source.Span{start = 4, end = 7}
	count, err := check_missing_composite_type(span, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, messages[0].message, "Missing type in compound literal")
	testing.expect_value(t, messages[0].primary, span)
	_, err = check_missing_composite_type(span, messages[:0], labels[:], text[:])
	testing.expect_value(t, err, Error.Exhausted)
}
