package driver

import "core:testing"

@(test)
compile_assert_simple_nonboolean_conditions :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { #assert(1) }\n", "'1' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(0x10) }\n", "'0x10' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(1.0) }\n", "'1.0' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert('a') }\n", "''a'' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(\"hello\") }\n", "'\"hello\"' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(nil) }\n", "'nil' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(1, \"why\") }\n", "'1' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(1, 42) }\n", "'1' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(1, missing) }\n", "'1' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(1, #assert(false)) }\n", "'1' is not a constant boolean"},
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

@(test)
compile_assert_nonboolean_after_return_is_checked :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() { return; #assert(1) }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	if result.diagnostics == 2 {
		testing.expect_value(t, c.messages[0].message, "Statements after this 'return' are never executed")
		testing.expect_value(t, c.messages[1].message, "'1' is not a constant boolean")
	}
}

@(test)
compile_assert_binary_conditions :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string, count: int}{
		{"package main\nmain :: proc() { x := 1; #assert(x == 1) }\n", "'x == 1' is not a constant boolean", 1},
		{"package main\nmain :: proc() { x := 1; #assert(x + 1, missing) }\n", "'x + 1' is not a constant boolean", 1},
		{"package main\nmain :: proc() { #assert(1 == 1) }\n", "", 0},
		{"package main\nmain :: proc() { #assert(1 == 2) }\n", "Compile time assertion: 1 == 2", 1},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, item.count)
		if item.count == 1 && result.diagnostics == 1 {testing.expect_value(t, c.messages[0].message, item.message)}
	}
}
