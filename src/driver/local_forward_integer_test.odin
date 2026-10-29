package driver

import "core:testing"

@(test)
body_forward_decimal_constants_check_uses :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { x: bool = N; N :: 1; _ = x }\n", "Cannot convert 'N' to 'bool' from 'untyped integer', got 1"},
		{"package main\nmain :: proc() { x: string = N; N :: 1; _ = x }\n", "Cannot convert 'N' to 'string' from 'untyped integer', got 1"},
		{"package main\nmain :: proc() { C :: N; N :: 1; x: bool = C; _ = x }\n", "Cannot convert 'C' to 'bool' from 'untyped integer', got 1"},
		{"package main\nmain :: proc() { x: bool = nil; nil :: 1; _ = x }\n", "Cannot convert 'nil' to 'bool' from 'untyped integer', got 1"},
		{"package main\nmain :: proc() { x: bool = true; true :: 1; _ = x }\n", "Cannot convert 'true' to 'bool' from 'untyped integer', got 1"},
		{"package main\nmain :: proc() { x: bool = false; false :: 1; _ = x }\n", "Cannot convert 'false' to 'bool' from 'untyped integer', got 1"},
		{"package main\nmain :: proc() { f :: proc() { x: bool = N; _ = x }; N :: 1; f() }\n", "Cannot convert 'N' to 'bool' from 'untyped integer', got 1"},
		{"package main\nmain :: proc() { when N == 1 { x: bool = 1; _ = x }; N :: 1 }\n", "Cannot convert '1' to 'bool' from 'untyped integer', got 1"},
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
body_forward_decimal_redeclaration_reports_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() { x: bool = N; N :: 1; N :: 2; _ = x }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	if result.diagnostics == 2 {
		testing.expect_value(t, c.messages[0].message, "Cannot convert 'N' to 'bool' from 'untyped integer', got 1")
		testing.expect_value(t, c.messages[1].message, "Redeclaration of 'N' in this scope")
	}
}

@(test)
body_forward_decimal_constants_keep_clean_uses :: proc(t: ^testing.T) {
	texts := [?]string{
		"package main\nmain :: proc() { x: int = N; N :: 1; _ = x }\n",
		"package main\nmain :: proc() { x: int = N; N :: 999999999999999999; _ = x }\n",
	}
	for text in texts {
		c: check_case
		result, ok := check_source(t, &c, text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect(t, result.diagnostics == 0, text)
	}
}
