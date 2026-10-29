package driver

import "core:testing"

@(test)
compile_assert_literal_messages_report_written_spelling :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { #assert(false, \"broken\") }\n", "Compile time assertion: false (\"broken\")"},
		{"package main\nmain :: proc() { #assert(false, \"\") }\n", "Compile time assertion: false (\"\")"},
		{"package main\nmain :: proc() { #assert(false, `broken`) }\n", "Compile time assertion: false (`broken`)"},
		{"package main\nmain :: proc() { #assert(false, \"x\\n\") }\n", "Compile time assertion: false (\"x\\n\")"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, 1)
		if result.diagnostics == 1 {
			testing.expect_value(t, c.messages[0].message, item.message)
			testing.expect_value(t, len(c.messages[0].notes), 1)
			if len(c.messages[0].notes) == 1 {
				testing.expect_value(t, c.messages[0].notes[0], "\tCalled within 'main' :: proc()")
			}
		}
	}
}

@(test)
compile_assert_literal_message_result_is_boolean :: proc(t: ^testing.T) {
	c: check_case
	text := "package main\nmain :: proc() { x: int = #assert(true, \"ok\"); _ = x }\n"
	result, ok := check_source(t, &c, text)
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	if result.diagnostics == 1 {
		testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '#assert(true, \"ok\")' to 'int' from 'untyped bool'")
	}
}

@(test)
compile_assert_literal_message_after_return :: proc(t: ^testing.T) {
	c: check_case
	text := "package main\nmain :: proc() { return; #assert(false, \"stop\") }\n"
	result, ok := check_source(t, &c, text)
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	if result.diagnostics == 2 {
		testing.expect_value(t, c.messages[0].message, "Statements after this 'return' are never executed")
		testing.expect_value(t, c.messages[1].message, "Compile time assertion: false (\"stop\")")
	}
}
