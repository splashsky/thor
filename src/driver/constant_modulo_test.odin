package driver

import "core:testing"

@(test)
constant_modulo_checks_and_preserves_zero_divisor :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string, diagnostics: int}{
		{"package main\nmain :: proc() { x := -7 %% 3; _ = x }\n", "", 0},
		{"package main\nmain :: proc() { x := (9 %% 4) + 1; _ = x }\n", "", 0},
		{"package main\nmain :: proc() { x := 1 %% 0; _ = x }\n", "Division by zero through '%%' not allowed", 1},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, item.diagnostics)
		if result.diagnostics == 1 {testing.expect_value(t, c.messages[0].message, item.message)}
	}
}

@(test)
runtime_modulo_does_not_authorize_complete_checking :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package main\nf :: proc(x: int) -> int { return x %% 3 }\nmain :: proc() {}\n",
		"package main\nmain :: proc() { x := 1 %% 3.0; _ = x }\n",
	}) {
		c: check_case
		result, ok := check_source(t, &c, text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect(t, result.skipped > 0)
	}
}
