package driver

import "core:testing"

@(test)
body_forward_boolean_constants_check_uses :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { x: int = B; B :: true; _ = x }\n", "Cannot convert untyped value 'B' to 'int' from 'untyped bool'"},
		{"package main\nmain :: proc() { x: string = B; B :: false; _ = x }\n", "Cannot convert 'B' to 'string' from 'untyped bool', got false"},
		{"package main\nB :: 1\nmain :: proc() { x: int = B; B :: true; _ = x }\n", "Cannot convert untyped value 'B' to 'int' from 'untyped bool'"},
		{"package main\nmain :: proc() { C :: B; B :: true; x: int = C; _ = x }\n", "Cannot convert untyped value 'C' to 'int' from 'untyped bool'"},
		{"package main\nmain :: proc() { f :: proc() { x: int = B; _ = x }; B :: true; f() }\n", "Cannot convert untyped value 'B' to 'int' from 'untyped bool'"},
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
body_forward_boolean_constant_redeclaration_reports_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() { x: int = B; B :: true; B :: false; _ = x }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	if result.diagnostics == 2 {
		testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 'B' to 'int' from 'untyped bool'")
		testing.expect_value(t, c.messages[1].message, "Redeclaration of 'B' in this scope")
	}
}

@(test)
body_forward_boolean_constants_keep_valid_uses :: proc(t: ^testing.T) {
	cases := [?]string{
		"package main\nmain :: proc() { x: bool = B; B :: true; _ = x }\n",
		"package main\nmain :: proc() { when B { x: int = true; _ = x }; B :: false }\n",
		"package main\nmain :: proc() { true :: 1; x: int = B; B :: true; _ = x }\n",
		"package main\nmain :: proc() { false :: 1; x: int = B; B :: false; _ = x }\n",
		"package main\ntrue :: 1\nmain :: proc() { x: int = B; B :: true; _ = x }\n",
		"package main\nmain :: proc() { x: int = B; B :: true; true :: 1; _ = x }\n",
	}
	for text in cases {
		c: check_case
		result, ok := check_source(t, &c, text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect(t, result.diagnostics == 0, text)
	}
}
