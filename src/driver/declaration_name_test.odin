package driver

import "core:testing"

@(test)
local_variable_names_are_checked_without_losing_other_bindings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx, *y := 1, missing\n_ = x\n}\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	if !testing.expect_value(t, result.diagnostics, 2) {return}
	testing.expect_value(t, c.messages[0].message, "A variable declaration must be an identifier, got '*y'")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: missing")
}
