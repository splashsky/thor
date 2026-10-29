package driver

import "core:testing"

@(test)
nil_name_can_be_shadowed_in_body :: proc(t: ^testing.T) {
	texts := [?]string{
		"package main\nmain :: proc() { nil :: 1; x: int = nil; _ = x }\n",
		"package main\nmain :: proc() { nil := 1; x: int = nil; _ = x }\n",
		"package main\nnil :: 1\nmain :: proc() { x: int = nil; _ = x }\n",
		"package main\nf :: proc(nil: int) { x: int = nil; _ = x }\nmain :: proc() { f(1) }\n",
		"package main\nmain :: proc() { x: ^int = nil; nil := 1; _ = nil; _ = x }\n",
		"package main\nmain :: proc() { x: ^int = nil; _ = x }\n",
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
nil_name_shadow_conversions_report :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { nil :: 1; x: bool = nil; _ = x }\n", "Cannot convert 'nil' to 'bool' from 'untyped integer', got 1"},
		{"package main\nmain :: proc() { nil := 1; x: bool = nil; _ = x }\n", "Cannot assign value 'nil' of type 'int' to 'bool' in a variable declaration"},
		{"package main\nmain :: proc() { x: int = nil; _ = x }\n", "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'"},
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
nil_assert_nonboolean_condition_priority :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { nil :: 1; #assert(nil) }\n", "'nil' is not a constant boolean"},
		{"package main\nmain :: proc() { nil := true; #assert(nil) }\n", "'nil' is not a constant boolean"},
		{"package main\nmain :: proc() { nil :: 1; #assert(nil, missing) }\n", "'nil' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(nil) }\n", "'nil' is not a constant boolean"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		count := 0 if item.message == "" else 1
		testing.expect(t, result.diagnostics == count, item.text)
		if count == 1 && result.diagnostics == 1 {testing.expect_value(t, c.messages[0].message, item.message)}
	}
}
