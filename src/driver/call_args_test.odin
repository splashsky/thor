package driver

import "core:testing"

// Call argument ordering and indirect-callee failure propagation:
// a positional argument after a named one reports once at the
// offending argument, and a failed selector callee reports once
// without retry duplication.

@(test)
call_positional_after_named_reports_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: int, y: int) -> int {\n_, _ = x, y\nreturn x\n}\nmain :: proc() {\nw := f(x = 1, 2)\n_ = w\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Non-named parameter is not allowed to follow named parameter i.e. 'field = value' in a procedure call")
	testing.expect_value(t, c.messages[0].primary.start, u64(102))
	testing.expect_value(t, c.messages[0].primary.end, u64(103))
}

@(test)
call_positional_after_named_spans_expression :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: int) -> int {\nreturn x\n}\nmain :: proc() {\nw := f(x = 1, 2 + 3)\n_ = w\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].primary.start, u64(82))
	testing.expect_value(t, c.messages[0].primary.end, u64(87))
}

@(test)
call_failed_selector_callee_reports_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns: S = {x = 1}\nz := s.f()\n_ = z\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'s' of type 'S' has no field 'f'")
}

@(test)
call_failed_selector_callee_chained_reports_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nf :: proc(s: S) -> S {\nreturn s\n}\nmain :: proc() {\ns: S = {x = 1}\nz := s.f().f()\n_ = z\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'s' of type 'S' has no field 'f'")
}

// Failed-call value shapes: overflows collapse to an undetermined
// single value (outer unary reports on top), while missing and
// conversion failures keep the declared result type so outer
// positions check against it.

@(test)
call_overflow_unary_reports_undetermined :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc() -> (int, bool) {\nreturn 1, true\n}\nmain :: proc() {\nx := -two(1)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Cannot address value 'two(1)' as it has not got a determined type yet")
	testing.expect_value(t, c.messages[1].code, "SEM015")
}

@(test)
call_missing_unary_stays_silent :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntake :: proc(x, y: int) -> int {\n_, _ = x, y\nreturn x\n}\nmain :: proc() {\ny := -take(1)\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Parameter 'y' of type 'int' is missing in procedure call")
}

@(test)
call_missing_address_keeps_taken :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntake :: proc(x, y: int) -> int {\n_, _ = x, y\nreturn x\n}\nmain :: proc() {\ny := &take(1)\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Cannot take the pointer address of 'take(1)'")
	testing.expect_value(t, c.messages[1].code, "SEM015")
}

@(test)
call_missing_select_stays_silent :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{v: int}\nmk :: proc(x: int) -> S {\n_ = x\nreturn {1}\n}\nmain :: proc() {\ny := mk().zzz\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
}

@(test)
call_conversion_select_checks_field :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{v: int}\nmk :: proc(x: string) -> S {\n_ = x\nreturn {1}\n}\nmain :: proc() {\ny := mk(1).zzz\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'mk(1)' of type 'S' has no field 'zzz'")
	testing.expect_value(t, c.messages[1].code, "SEM015")
}

@(test)
call_void_missing_unary_stays_silent :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv :: proc(x: int) {\n_ = x\n}\nmain :: proc() {\ny := -v()\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
}

@(test)
call_void_conversion_unary_keeps_void_use :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv :: proc(x: string) {\n_ = x\n}\nmain :: proc() {\ny := -v(1)\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Expression has no value 'v(1)'")
	testing.expect_value(t, c.messages[1].code, "SEM015")
}
