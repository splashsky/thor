package driver

import "core:testing"

// Wide shapes past the old small caps: nine names where eight used
// to crash or skip, and member lists past the old resolve and arena
// cliffs. Each case pins the checked outcome, so a return to silent
// acceptance or a crash fails the suite instead of the corpus.

@(test)
wide_params_bad_call_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a, b, c, d, e, g, h, i, j: int) {\n_ = a;\n}\nmain :: proc() {\nf(1, 2, 3, 4, 5, 6, 7, 8, \"z\");\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"z\"' to 'int' from 'untyped string', got \"z\"")
}

@(test)
wide_params_duplicate_reports_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a, b, c, d, e, g, h, i, a: int) {\n_ = a;\n}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM001")
	testing.expect_value(t, c.messages[0].message, "Redeclaration of 'a' in this scope")
}

@(test)
wide_locals_check_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na, b, c, d, e, g, h, i, j := 1, 2, 3, 4, 5, 6, 7, 8, 9;\n_ = a;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
wide_enum_beyond_old_caps_checks :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { M0, M1, M2, M3, M4, M5, M6, M7, M8, M9, M10, M11, M12, M13, M14, M15, M16, M17, M18, M19, M20, M21, M22, M23, M24, M25, M26, M27, M28, M29, M30, M31, M32, M33, M34, M35, M36, M37, M38, M39, M40, M41, M42, M43, M44, M45, M46, M47, M48, M49, M50, M51, M52, M53, M54, M55, M56, M57, M58, M59, M60, M61, M62, M63, M64 }\nmain :: proc() {\ne := E.NOPE;\n_ = e;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "Type 'E' has no field 'NOPE'")
}

@(test)
wide_struct_beyond_old_cap_checks :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct { f0, f1, f2, f3, f4, f5, f6, f7, f8: int }\nmain :: proc() {\ns: S;\ns.NOPE = 1;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'s' of type 'the operand type' has no field 'NOPE'")
}
