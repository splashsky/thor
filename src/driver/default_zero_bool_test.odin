package driver

import "core:testing"

@(test)
signature_default_zero_bool_suggests_false :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nf :: proc(x: bool = 0) {}\nmain :: proc() {}\n", "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
		{"package main\nf :: proc(x: b32 = 0.0) {}\nmain :: proc() {}\n", "Cannot convert '0.0' to 'b32' from 'untyped float', got 0 - Did you want 'false'?"},
		{"package main\nN :: 0\nFlag :: distinct bool\nf :: proc(x: Flag = N) {}\nmain :: proc() {}\n", "Cannot convert 'N' to 'Flag' from 'untyped integer', got 0 - Did you want 'false'?"},
		{"package main\nf :: proc(x: bool = 1) {}\nmain :: proc() {}\n", "Cannot convert '1' to 'bool' from 'untyped integer', got 1"},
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
