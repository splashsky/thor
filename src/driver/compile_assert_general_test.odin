package driver

import "core:testing"

@(test)
compile_assert_uses_general_constant_evaluation :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string, count: int}{
		{"package main\nmain :: proc() { #assert(missing) }\n", "'missing' is not a constant boolean", 2},
		{"package main\nmain :: proc() { #assert(1/0) }\n", "'1 / 0' is not a constant boolean", 2},
		{"package main\nmain :: proc() { #assert(false, 7) }\n", "'7' is not a constant string", 1},
		{"package main\nmain :: proc() { #assert(false, \"x\"+\"y\") }\n", "'\"x\" + \"y\"' is not a constant string", 1},
		{"package main\nmain :: proc() { #assert(!(true)) }\n", "Compile time assertion: !(true)", 1},
		{"package main\nmain :: proc() { #assert((false)) }\n", "Compile time assertion: (false)", 1},
		{"package main\nP :: proc() {}\nmain :: proc() { #assert(P()) }\n", "'P()' is not a constant boolean", 2},
		{"package main\nD :: distinct bool\nC: D : false\nmain :: proc() { #assert(C) }\n", "Compile time assertion: C", 1},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.skipped, 0)
		testing.expect_value(t, result.diagnostics, item.count)
		if result.diagnostics > 0 {testing.expect_value(t, c.messages[0].message, item.message)}
	}
}

@(test)
compile_assert_accepts_distinct_boolean_and_multiline_message :: proc(t: ^testing.T) {
	c: check_case
	text := "package main\nD :: distinct bool\nC: D : true\nmain :: proc() { #assert(C, \"\"\"\ntext\n\"\"\") }\n"
	result, ok := check_source(t, &c, text)
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
compile_assert_grouped_message_uses_inner_kind_and_reference_spelling :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string, count: int}{
		{"package main\nmain :: proc() { #assert(true, (\"ok\")) }\n", "", 0},
		{"package main\nmain :: proc() { #assert(false, ((\"ok\"))) }\n", "Compile time assertion: false (((\"ok\")))", 1},
		{"package main\nmain :: proc() { #assert(false, ( /* comment */ `raw` )) }\n", "Compile time assertion: false ((`raw`))", 1},
		{"package main\nmain :: proc() { #assert(false, ((\"x\" + \"y\"))) }\n", "'\"x\" + \"y\"' is not a constant string", 1},
		{"package main\nmain :: proc() { #assert(false, (missing)) }\n", "'missing' is not a constant string", 1},
		{"package main\nmain :: proc() { #assert(1, (\"ok\")) }\n", "'1' is not a constant boolean", 1},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.skipped, 0)
		testing.expect_value(t, result.diagnostics, item.count)
		if result.diagnostics > 0 {testing.expect_value(t, c.messages[0].message, item.message)}
	}
}
