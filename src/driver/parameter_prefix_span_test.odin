package driver

import "core:testing"

@(test)
parameter_prefix_diagnostics_cover_named_parameter :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string, start, end: u64}{
		{"package main\nf :: proc(#no_alias arg: int) {}\nmain :: proc() {}\n", "'#no_alias' can only be applied to pointer-like type parameters", 33, 36},
		{"package main\nf :: proc(#by_ptr arg: ^int) {}\nmain :: proc() {}\n", "'#by_ptr' can only be applied to non-pointer-like parameters", 31, 34},
		{"package main\nf :: proc(#no_capture arg: rawptr) {}\nmain :: proc() {}\n", "'#no_capture' is currently reserved for future use", 35, 38},
		{"package main\nf :: proc(#any_int arg: string) {}\nmain :: proc() {}\n", "A parameter with '#any_int' must be an integer, got string", 32, 35},
		{"package main\nf :: proc(#no_alias 中文: int) {}\nmain :: proc() {}\n", "'#no_alias' can only be applied to pointer-like type parameters", 33, 39},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect(t, result.diagnostics == 1, item.text)
		if result.diagnostics == 1 {
			testing.expect_value(t, c.messages[0].message, item.message)
			testing.expect_value(t, c.messages[0].primary.start, item.start)
			testing.expect_value(t, c.messages[0].primary.end, item.end)
		}
	}
}
