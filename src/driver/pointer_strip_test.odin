package driver

import "core:testing"

@(test)
pointer_strip_decl :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n x: int\n y: int = &x\n _ = y\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value '&x' of type '^int' to 'int' in a variable declaration")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `x`") }
}

@(test)
pointer_strip_assign :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n x: int\n y: int\n y = &x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value '&x' of type '^int' to 'int' in assignment")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `x`") }
}

@(test)
pointer_strip_other :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n x: int\n y: bool = &x\n _ = y\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value '&x' of type '^int' to 'bool' in a variable declaration")
	testing.expect_value(t, len(c.messages[0].notes), 0)
}
