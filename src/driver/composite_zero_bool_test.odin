package driver

import "core:testing"

@(test)
composite_zero_bool_suggests_false :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { x := [1]bool{0}; _ = x }\n", "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
		{"package main\nmain :: proc() { x := [1]b32{0.0}; _ = x }\n", "Cannot convert '0.0' to 'b32' from 'untyped float', got 0 - Did you want 'false'?"},
		{"package main\nR :: struct { b: bool }\nmain :: proc() { x := R{b = 0}; _ = x }\n", "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
		{"package main\nmain :: proc() { x := [1]bool{1}; _ = x }\n", "Cannot convert '1' to 'bool' from 'untyped integer', got 1"},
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

@(test)
composite_zero_bool_multiple_entries :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() { x := [2]bool{0, 0}; _ = x }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	if result.diagnostics == 2 {
		message := "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"
		testing.expect_value(t, c.messages[0].message, message)
		testing.expect_value(t, c.messages[1].message, message)
	}
}
