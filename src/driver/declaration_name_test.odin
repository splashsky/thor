package driver

import "core:testing"

@(test)
local_variable_names_are_checked_without_losing_other_bindings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx, *y := 1, missing\n_ = x\n}\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	if !testing.expect_value(t, result.diagnostics, 2) {return}
	testing.expect_value(t, c.messages[0].message, "A variable declaration must be an identifier, got '*y'")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: missing")
}

@(test)
local_variable_name_diagnostic_accepts_long_expression_spelling :: proc(t: ^testing.T) {
	text: [4300]u8
	at := copy(text[:], "package main\nmain :: proc() {\n*")
	for _ in 0..<4200 {
		text[at] = 'x'
		at += 1
	}
	at += copy(text[at:], " := 1\n}\n")
	c: check_case
	result, ok := check_source(t, &c, string(text[:at]))
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	if !testing.expect_value(t, result.diagnostics, 1) {return}
	prefix := "A variable declaration must be an identifier, got '"
	message := c.messages[0].message
	testing.expect_value(t, len(message), len(prefix) + 4202)
	if len(message) >= len(prefix) {testing.expect_value(t, message[:len(prefix)], prefix)}
}
