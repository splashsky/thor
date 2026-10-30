package driver

import "core:testing"

@(test)
distinct_boolean_logical_typed_scalar_mismatch :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; y: int; _ = x && y }\n", "Mismatched types in binary expression 'x && y' : 'Flag' vs 'int'"},
		{"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; y: f32; _ = y || x }\n", "Mismatched types in binary expression 'y || x' : 'f32' vs 'Flag'"},
		{"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; y: string; _ = x && y }\n", "Mismatched types in binary expression 'x && y' : 'Flag' vs 'string'"},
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
