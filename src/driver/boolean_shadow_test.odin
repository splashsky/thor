package driver

import "core:testing"

@(test)
boolean_names_can_be_shadowed_in_body :: proc(t: ^testing.T) {
	texts := [?]string{
		"package main\nmain :: proc() { true :: 1; x: int = true; _ = x }\n",
		"package main\nmain :: proc() { false :: 1; x: int = false; _ = x }\n",
		"package main\nmain :: proc() { true := 1; x: int = true; _ = x }\n",
		"package main\nmain :: proc() { false := 1; x: int = false; _ = x }\n",
		"package main\ntrue :: 1\nmain :: proc() { x: int = true; _ = x }\n",
		"package main\nf :: proc(true: int) { x: int = true; _ = x }\nmain :: proc() { f(1) }\n",
		"package main\nmain :: proc() { true := 1; B :: true; x: bool = B; _ = x; _ = true }\n",
		"package main\nmain :: proc() { x: bool = true; true := 1; _ = x; _ = true }\n",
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
boolean_name_shadow_conversions_report :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { true :: 1; x: bool = true; _ = x }\n", "Cannot convert 'true' to 'bool' from 'untyped integer', got 1"},
		{"package main\nmain :: proc() { false :: 1; x: bool = false; _ = x }\n", "Cannot convert 'false' to 'bool' from 'untyped integer', got 1"},
		{"package main\nmain :: proc() { true := 1; x: bool = true; _ = x }\n", "Cannot assign value 'true' of type 'int' to 'bool' in a variable declaration"},
		{"package main\nmain :: proc() { false := 1; x: bool = false; _ = x }\n", "Cannot assign value 'false' of type 'int' to 'bool' in a variable declaration"},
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
boolean_name_shadow_assertions_follow_bindings :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { false :: true; #assert(false) }\n", ""},
		{"package main\nmain :: proc() { #assert(false); false :: true }\n", ""},
		{"package main\nmain :: proc() { true :: false; #assert(true) }\n", "Compile time assertion: true"},
		{"package main\nmain :: proc() { #assert(true); true :: false }\n", "Compile time assertion: true"},
		{"package main\nmain :: proc() { true :: false; #assert(true, \"x\") }\n", "Compile time assertion: true (\"x\")"},
		{"package main\nmain :: proc() { false :: 1; #assert(false) }\n", "'false' is not a constant boolean"},
		{"package main\nmain :: proc() { true :: 1; #assert(true) }\n", "'true' is not a constant boolean"},
		{"package main\nmain :: proc() { false := true; #assert(false) }\n", "'false' is not a constant boolean"},
		{"package main\nmain :: proc() { false :: 1; #assert(false, missing) }\n", "'false' is not a constant boolean"},
		{"package main\nmain :: proc() { false :: true; x: int = #assert(false); _ = x }\n", "Cannot convert untyped value '#assert(false)' to 'int' from 'untyped bool'"},
		{"package main\nmain :: proc() { #assert(false); false := true; _ = false }\n", "Compile time assertion: false"},
		{"package main\nfalse: b32 : true\nmain :: proc() { #assert(false) }\n", ""},
		{"package main\ntrue: b32 : false\nmain :: proc() { #assert(true) }\n", "Compile time assertion: true"},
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

@(test)
boolean_name_shadow_assertions_keep_type_and_reachability_findings :: proc(t: ^testing.T) {
	cases := [?]struct {text, first, second: string}{
		{"package main\nmain :: proc() { false :: bool; #assert(false) }\n", "'false' is not a constant boolean", "'false' is not an expression but a type"},
		{"package main\nmain :: proc() { true :: false; return; #assert(true) }\n", "Statements after this 'return' are never executed", "Compile time assertion: true"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect(t, result.diagnostics == 2, item.text)
		if result.diagnostics == 2 {
			testing.expect_value(t, c.messages[0].message, item.first)
			testing.expect_value(t, c.messages[1].message, item.second)
		}
	}
}
