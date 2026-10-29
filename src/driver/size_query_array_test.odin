package driver

import "core:testing"

@(test)
type_queries_resolve_direct_array_types :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { x: bool = size_of([3]int); _ = x }\n", "Cannot convert 'size_of([3]int)' to 'bool' from 'untyped integer', got 24"},
		{"package main\nmain :: proc() { x: bool = align_of([3]rawptr); _ = x }\n", "Cannot convert 'align_of([3]rawptr)' to 'bool' from 'untyped integer', got 8"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, 1)
		if result.diagnostics == 1 {testing.expect_value(t, c.messages[0].message, item.message)}
	}
}
