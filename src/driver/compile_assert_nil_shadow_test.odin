package driver

import "core:testing"

@(test)
compile_assert_local_nil_boolean :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { nil :: false; #assert(nil) }\n", "Compile time assertion: nil"},
		{"package main\nmain :: proc() { #assert(nil); nil :: false }\n", "Compile time assertion: nil"},
		{"package main\nmain :: proc() { nil :: false; #assert(nil, \"why\") }\n", "Compile time assertion: nil (\"why\")"},
		{"package main\nmain :: proc() { nil :: true; x: int = #assert(nil); _ = x }\n", "Cannot convert untyped value '#assert(nil)' to 'int' from 'untyped bool'"},
		{"package main\nmain :: proc() { nil :: 1; #assert(nil, missing) }\n", "'nil' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(nil, missing); nil :: 1 }\n", "'nil' is not a constant boolean"},
		{"package main\nmain :: proc() { nil := true; #assert(nil) }\n", "'nil' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(nil) }\n", "'nil' is not a constant boolean"},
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
compile_assert_local_nil_true_is_clean :: proc(t: ^testing.T) {
	texts := [?]string{
		"package main\nmain :: proc() { nil :: true; #assert(nil) }\n",
		"package main\nmain :: proc() { #assert(nil); nil :: true }\n",
		"package main\nmain :: proc() { nil :: false; when false { #assert(nil) } }\n",
	}
	for text in texts {
		c: check_case
		result, ok := check_source(t, &c, text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect(t, result.diagnostics == 0, text)
	}
}

@(test)
compile_assert_local_nil_after_return :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() { nil :: false; return; #assert(nil) }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	if result.diagnostics == 2 {
		testing.expect_value(t, c.messages[0].message, "Statements after this 'return' are never executed")
		testing.expect_value(t, c.messages[1].message, "Compile time assertion: nil")
	}
}
