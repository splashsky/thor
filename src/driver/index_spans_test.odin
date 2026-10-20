package driver

import "core:testing"

// Index and slice findings locate at the offending part: bounds at
// the bound expression, base-target failures at the base, and slice
// order at the closing bracket.

@(test)
index_spans_point_at_parts :: proc(t: ^testing.T) {
	c: check_case
	src := "package main\nmain :: proc() {\na: [3]int;\n_ = a[5];\n}\n"
	result, ok := check_source(t, &c, src)
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '5' is out of bounds range 0..<3, got 5")
	testing.expect_value(t, c.messages[0].primary.start, u64(47))
	testing.expect_value(t, c.messages[0].primary.end, u64(48))
}

@(test)
index_spans_negative_at_bound :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na: [3]int;\n_ = a[-1];\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Index '-1' cannot be a negative value, got -1")
	testing.expect_value(t, c.messages[0].primary.start, u64(47))
	testing.expect_value(t, c.messages[0].primary.end, u64(49))
}

@(test)
index_spans_cannot_at_base :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nn := 5;\n_ = n[0];\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot index 'n' of type 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(42))
	testing.expect_value(t, c.messages[0].primary.end, u64(43))
}
