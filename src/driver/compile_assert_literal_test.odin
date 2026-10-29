package driver

import "core:testing"

@(test)
compile_assert_literal_reports_false :: proc(t: ^testing.T) {
	cases := [?]struct {text, name: string}{
		{"package main\nmain :: proc() { #assert(false) }\n", "main"},
		{"package main\nf :: proc() { #assert(false) }\nmain :: proc() {}\n", "f"},
		{"package main\nmain :: proc() { if false { #assert(false) } }\n", "main"},
		{"package main\nmain :: proc() { f :: proc() { #assert(false) }; f() }\n", "f"},
		{"package main\nmain :: proc() { f :: proc(x: bool = #assert(false)) {}; f() }\n", "main"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, 1)
		if result.diagnostics == 1 {
			testing.expect_value(t, c.messages[0].message, "Compile time assertion: false")
			testing.expect_value(t, len(c.messages[0].notes), 1)
			if len(c.messages[0].notes) == 1 {
				expected := "\tCalled within 'main' :: proc()" if item.name == "main" else "\tCalled within 'f' :: proc()"
				testing.expect_value(t, c.messages[0].notes[0], expected)
			}
		}
	}
}

@(test)
compile_assert_literal_true_converts_as_boolean :: proc(t: ^testing.T) {
	c: check_case
	text := "package main\nmain :: proc() { x: int = #assert(true); _ = x }\n"
	result, ok := check_source(t, &c, text)
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	if result.diagnostics == 1 {
		testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '#assert(true)' to 'int' from 'untyped bool'")
	}
}

@(test)
compile_assert_literal_true_is_untyped_boolean :: proc(t: ^testing.T) {
	c: check_case
	text := "package main\nmain :: proc() { x: b32 = #assert(true); _ = x }\n"
	result, ok := check_source(t, &c, text)
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
compile_assert_literal_skips_inactive_when :: proc(t: ^testing.T) {
	c: check_case
	text := "package main\nmain :: proc() { when false { #assert(false) } }\n"
	result, ok := check_source(t, &c, text)
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
compile_assert_literal_after_return_is_checked :: proc(t: ^testing.T) {
	c: check_case
	text := "package main\nmain :: proc() { return; #assert(false) }\n"
	result, ok := check_source(t, &c, text)
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	if result.diagnostics == 2 {
		testing.expect_value(t, c.messages[0].message, "Statements after this 'return' are never executed")
		testing.expect_value(t, c.messages[1].message, "Compile time assertion: false")
	}
}
