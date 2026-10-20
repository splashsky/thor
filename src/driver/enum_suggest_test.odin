package driver

import "core:testing"

// Enum `Did you mean?` suggestions on untyped-string conversions:
// declaration, call, and the silent integer source. Assignment and
// case positions render the same notes; their goal spellings stay
// open in adjacent boxes, so only declaration and call pin heads.

@(test)
enum_suggest_decl_lists_members :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B, C, D }\nmain :: proc() {\ne: E = \"z\";\n_ = e;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '\"z\"' to 'E' from 'untyped string'")
	testing.expect_value(t, len(c.messages[0].notes), 5)
	if len(c.messages[0].notes) == 5 {
		testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean?")
		testing.expect_value(t, c.messages[0].notes[1], "\t\t.A")
		testing.expect_value(t, c.messages[0].notes[2], "\t\t.B")
		testing.expect_value(t, c.messages[0].notes[3], "\t\t.C")
		testing.expect_value(t, c.messages[0].notes[4], "\t\t.D")
	}
}

@(test)
enum_suggest_call_lists_members :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B, C, D }\nf :: proc(v: E) {\n_ = v;\n}\nmain :: proc() {\nf(\"z\");\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '\"z\"' to 'E' from 'untyped string'")
	testing.expect_value(t, len(c.messages[0].notes), 5)
	if len(c.messages[0].notes) == 5 {
		testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean?")
		testing.expect_value(t, c.messages[0].notes[4], "\t\t.D")
	}
}

@(test)
enum_suggest_integer_source_stays_quiet :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B, C, D }\nmain :: proc() {\ne: E = 5;\n_ = e;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '5' to 'E' from 'untyped integer'")
	testing.expect_value(t, len(c.messages[0].notes), 0)
}
