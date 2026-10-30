package driver

import "core:testing"

@(test)
distinct_boolean_numeric_operand_conversion :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; _ = x == 0 }\n", "Cannot convert '0' to 'Flag' from 'untyped integer', got 0 - Did you want 'false'?"},
		{"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; _ = 1 + x }\n", "Cannot convert '1' to 'Flag' from 'untyped integer', got 1"},
		{"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; _ = x == 0.5 }\n", "Cannot convert '0.5' to 'Flag' from 'untyped float', got 1.0/2"},
		{"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; _ = 0.0 < x }\n", "Cannot convert '0.0' to 'Flag' from 'untyped float', got 0 - Did you want 'false'?"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect(t, result.diagnostics == 1, item.text)
		if result.diagnostics == 1 {testing.expect_value(t, c.messages[0].message, item.message)}
	}
}
