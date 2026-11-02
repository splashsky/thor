package driver

import "core:testing"

@(test)
unresolved_semantics_never_authorize_complete_checking :: proc(t: ^testing.T) {
	cases := [?]struct {name, text: string}{
		{"assert arity", "package main\nmain :: proc() { #assert(true, \"x\", 7) }\n"},
		{"simd slice", "package main\nT :: #simd []f32\nmain :: proc() {}\n"},
		{"invalid alignment", "package main\nS :: struct #align(3) {x: u8}\nmain :: proc() {}\n"},
		{"branch location", "package main\nmain :: proc() { _ = #branch_location }\n"},
		{"local initializer", "package main\nmain :: proc() { x := #branch_location; _ = x }\n"},
		{"nested procedure", "package main\nmain :: proc() { f :: proc() { _ = #branch_location }; f() }\n"},
		{"xor assignment", "package main\nmain :: proc() { x := 1; x ~= missing }\n"},
		{"and-not assignment", "package main\nmain :: proc() { x := 1; x &~= missing }\n"},
		{"modulo assignment", "package main\nmain :: proc() { x := 1; x %%= missing }\n"},
		{"blank local", "package main\nmain :: proc() { _ := missing }\n"},
		{"unchecked returned procedure", "package main\nmain :: proc() { return proc() {} }\n"},
		{"unchecked returned type", "package main\nmain :: proc() { return struct {x: int} }\n"},
		{"conditional body", "package main\nmain :: proc() { if true { _ := missing } }\n"},
		{"selected body", "package main\nmain :: proc() { when true { _ := missing } }\n"},
		{"loop body", "package main\nmain :: proc() { for { _ := missing; break } }\n"},
		{"switch body", "package main\nmain :: proc() { switch 1 { case 1: _ := missing } }\n"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expectf(t, result.error != .None || result.skipped > 0 || result.diagnostics > 0, "%s was accepted without a completed check", item.name)
	}
}

@(test)
checked_nested_procedures_remain_complete :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() { f :: proc() {}; f() }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
assignment_completion_distinguishes_checked_and_unhandled :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, skipped, diagnostics: int}{
		{"package main\nmain :: proc() { x := 1; x += 2; _ = x }\n", 0, 0},
		{"package main\nmain :: proc() { x := 1; x += missing }\n", 0, 1},
		{"package main\nmain :: proc() { x := 1; x ~= 2; _ = x }\n", 1, 0},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.skipped, item.skipped)
		testing.expect_value(t, result.diagnostics, item.diagnostics)
	}
}

@(test)
assertion_after_return_checks_message :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() { return; #assert(false, \"x\" + \"y\") }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 2)
	if result.diagnostics == 2 {
		testing.expect_value(t, c.messages[1].message, "'\"x\" + \"y\"' is not a constant string")
	}
}

@(test)
assertion_arity_does_not_hide_unchecked_first_operand :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() { #assert(struct {x: int}, 1, 2) }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect(t, result.skipped > 0)
	testing.expect_value(t, result.diagnostics, 1)
}

@(test)
diagnosed_annotation_does_not_hide_unchecked_initializer :: proc(t: ^testing.T) {
	c: check_case
	text := "package main\nmain :: proc() { x: Missing = proc() { _ = also_missing }; _ = x }\n"
	result, ok := check_source(t, &c, text)
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect(t, result.diagnostics > 0)
	testing.expect(t, result.skipped > 0)
}

@(test)
handled_enum_values_remain_complete :: proc(t: ^testing.T) {
	cases := [?]struct {name, text: string}{
		{"enum min", "package main\nE :: enum {A, B}\nmain :: proc() { a := min(E.A, E.B); _ = a }\n"},
		{"implicit enum", "package main\nE :: enum {A, B}\nmain :: proc() { x: E = .B; _ = x }\n"},
		{"enum return", "package main\nE :: enum {A, B}\nf :: proc() -> (E, bool) { return .A, true }\nmain :: proc() { _ = f() or_else .A }\n"},
		{"enum assignment", "package main\nE :: enum {A, B}\nmain :: proc() { x: E; x = .B; _ = x }\n"},
		{"enum argument", "package main\nE :: enum {A, B}\nf :: proc(x: E) {}\nmain :: proc() { f(.B) }\n"},
		{"distinct enum", "package main\nE :: enum {A, B}\nD :: distinct E\nmain :: proc() { x: D = .B; _ = x }\n"},
		{"enum union", "package main\nE :: enum {A, B}\nU :: union {E, int}\nmain :: proc() { x: U = .B; _ = x }\n"},
		{"grouped enum", "package main\nE :: enum {A, B}\nmain :: proc() { x: E = (.B); _ = x }\n"},
		{"grouped enum return", "package main\nE :: enum {A, B}\nf :: proc() -> E { return (.A) }\nmain :: proc() { _ = f() }\n"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expectf(t, result.error == .None && result.skipped == 0 && result.diagnostics == 0, "%s was not fully checked", item.name)
	}
}

@(test)
contextual_enum_selector_reports_unknown_member :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum {A, B}\nmain :: proc() { x: E = .C; _ = x }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	if result.diagnostics == 1 {testing.expect_value(t, c.messages[0].message, "Undeclared name 'C' for type 'E'")}
}
