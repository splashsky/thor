package driver

import "core:testing"

@(test)
declare_zero_bool_suggests_false :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { x: bool = 0; _ = x }\n", "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
		{"package main\nmain :: proc() { x: bool = N; N :: 0; _ = x }\n", "Cannot convert 'N' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
		{"package main\nmain :: proc() { x: b32 = 0.0; _ = x }\n", "Cannot convert '0.0' to 'b32' from 'untyped float', got 0 - Did you want 'false'?"},
		{"package main\nS :: distinct bool\nmain :: proc() { x: S = 0; _ = x }\n", "Cannot convert '0' to 'S' from 'untyped integer', got 0 - Did you want 'false'?"},
		{"package main\nmain :: proc() { x: bool = 1; _ = x }\n", "Cannot convert '1' to 'bool' from 'untyped integer', got 1"},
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
