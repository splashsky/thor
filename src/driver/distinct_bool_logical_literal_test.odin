package driver

import "core:testing"

@(test)
distinct_boolean_logical_literal_preserves_type :: proc(t: ^testing.T) {
	cases := [?]string{
		"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; y: Flag = x && true; _ = y }\n",
		"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; y: Flag = false || x; _ = y }\n",
		"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag : true; y: Flag = x && false; _ = y }\n",
	}
	for text in cases {
		c: check_case
		result, ok := check_source(t, &c, text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, 0)
	}
}
