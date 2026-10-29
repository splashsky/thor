package driver

import "core:testing"

@(test)
discharged_warnings_do_not_fail_semantic_reparse :: proc(t: ^testing.T) {
	c: check_case
	text := "package main\nS :: struct #align 16 {x: u8}\nmain :: proc() {}\n"
	result, ok := check_source(t, &c, text)
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
