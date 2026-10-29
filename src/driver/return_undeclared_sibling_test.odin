package driver

import "core:testing"

@(test)
return_undeclared_preserves_independent_diagnostics :: proc(t: ^testing.T) {
	cases := [?]struct {text, first, second: string}{
		{"package main\nf :: proc() -> (bool, int) { return 1, missing }\nmain :: proc() {}\n", "Cannot convert '1' to 'bool' from 'untyped integer', got 1", "Undeclared name: missing"},
		{"package main\nf :: proc() -> (bool, int) { return missing, true }\nmain :: proc() {}\n", "Undeclared name: missing", "Cannot convert untyped value 'true' to 'int' from 'untyped bool'"},
		{"package main\nf :: proc() -> (bool, int) { return 0, (missing) }\nmain :: proc() {}\n", "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?", "Undeclared name: missing"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, 2)
		if result.diagnostics == 2 {
			testing.expect_value(t, c.messages[0].message, item.first)
			testing.expect_value(t, c.messages[1].message, item.second)
		}
	}
}

@(test)
return_undeclared_wrong_arity_stays_silent :: proc(t: ^testing.T) {
	cases := [?]string{
		"package main\nf :: proc() -> (bool, int) { return missing }\nmain :: proc() {}\n",
		"package main\nf :: proc() -> bool { return missing, 1 }\nmain :: proc() {}\n",
	}
	for text in cases {
		c: check_case
		result, ok := check_source(t, &c, text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, 1)
		if result.diagnostics == 1 {testing.expect_value(t, c.messages[0].message, "Undeclared name: missing")}
	}
}
