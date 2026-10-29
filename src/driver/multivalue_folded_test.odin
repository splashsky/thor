package driver

import "core:testing"

@(test)
return_values_preserve_folded_spelling :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nf :: proc() -> (bool, int) { return 1, 0 }\nmain :: proc() {}\n", "Cannot convert '1' to 'bool' from 'untyped integer', got 1"},
		{"package main\nf :: proc() -> (bool, int) { return 0, 1 }\nmain :: proc() {}\n", "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
		{"package main\nf :: proc() -> (bool, int) { return \"s\", 0 }\nmain :: proc() {}\n", "Cannot convert '\"s\"' to 'bool' from 'untyped string', got \"s\""},
		{"package main\nf :: proc() -> (bool, int) { return 1 + 1, 7 }\nmain :: proc() {}\n", "Cannot convert '1 + 1' to 'bool' from 'untyped integer', got 2"},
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
assignment_values_preserve_folded_spelling :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { x: bool; y: int; x, y = 1, 0; _ = x; _ = y }\n", "Cannot convert '1' to 'bool' from 'untyped integer', got 1"},
		{"package main\nmain :: proc() { x: bool; y: int; x, y = 0, 1; _ = x; _ = y }\n", "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
		{"package main\nmain :: proc() { x: bool; y: int; x, y = \"s\", 0; _ = x; _ = y }\n", "Cannot convert '\"s\"' to 'bool' from 'untyped string', got \"s\""},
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
declaration_values_preserve_folded_spelling :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() { x, y: bool = 1, 0; _ = x; _ = y }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	if result.diagnostics == 2 {
		testing.expect_value(t, c.messages[0].message, "Cannot convert '1' to 'bool' from 'untyped integer', got 1")
		testing.expect_value(t, c.messages[1].message, "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?")
	}
}
