package driver

import "core:testing"

@(test)
compile_assert_forward_local_boolean_constants :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { #assert(B); B :: false }\n", "Compile time assertion: B"},
		{"package main\nmain :: proc() { B :: false; #assert(B) }\n", "Compile time assertion: B"},
		{"package main\nmain :: proc() { #assert(assert); assert :: false }\n", "Compile time assertion: assert"},
		{"package main\nmain :: proc() { #assert(B, \"why\"); B :: false }\n", "Compile time assertion: B (\"why\")"},
		{"package main\nmain :: proc() { x: int = #assert(B); B :: true; _ = x }\n", "Cannot convert untyped value '#assert(B)' to 'int' from 'untyped bool'"},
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
compile_assert_forward_local_boolean_after_return :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() { return; #assert(B); B :: false }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	if result.diagnostics == 2 {
		testing.expect_value(t, c.messages[0].message, "Statements after this 'return' are never executed")
		testing.expect_value(t, c.messages[1].message, "Compile time assertion: B")
	}
}

@(test)
compile_assert_forward_local_boolean_true_is_clean :: proc(t: ^testing.T) {
	texts := [?]string{
		"package main\nmain :: proc() { #assert(B); B :: true }\n",
		"package main\nmain :: proc() { #assert(B, \"why\"); B :: true }\n",
		"package main\nmain :: proc() { when false { #assert(B) }; B :: false }\n",
		"package main\nmain :: proc() { false :: true; B :: false; #assert(B) }\n",
		"package main\nfalse :: true\nmain :: proc() { B :: false; #assert(B) }\n",
		"package main\nmain :: proc() { #assert(B); false :: true; B :: false }\n",
	}
	for text in texts {
		c: check_case
		result, ok := check_source(t, &c, text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, 0)
	}
}
