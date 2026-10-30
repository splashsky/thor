package driver

import "core:testing"

// Selector and cast diagnostic rendering: nominal and structural
// type spellings, base-expression spans for missing fields, and
// close-field suggestions. Offsets below count the shared
// `package main` + `main` prologue unless noted.

@(test)
select_named_struct_reports_base_span_and_suggests :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns: S\ny := s.y\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'s' of type 'S' has no field 'y'")
	testing.expect_value(t, c.messages[0].primary.start, u64(60))
	testing.expect_value(t, c.messages[0].primary.end, u64(61))
	testing.expect_value(t, len(c.messages[0].notes), 2)
	testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean?")
	testing.expect_value(t, c.messages[0].notes[1], "\t\tx")
}

@(test)
select_anonymous_struct_renders_structurally :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ns: struct{x: int}\ny := s.y\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'s' of type 'struct {x: int}' has no field 'y'")
	testing.expect_value(t, c.messages[0].primary.start, u64(53))
	testing.expect_value(t, c.messages[0].primary.end, u64(54))
	testing.expect_value(t, len(c.messages[0].notes), 2)
}

@(test)
select_double_pointer_names_without_suggesting :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns: S\np := &s\npp := &p\ny := pp.x\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'pp' of type '^^S' has no field 'x'")
	testing.expect_value(t, c.messages[0].primary.start, u64(77))
	testing.expect_value(t, c.messages[0].primary.end, u64(79))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
select_swizzle_reports_base_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nv: [4]f32 = {1, 2, 3, 4}\nx := v.q\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'v' of type '[4]f32' has no field 'q'")
	testing.expect_value(t, c.messages[0].primary.start, u64(60))
	testing.expect_value(t, c.messages[0].primary.end, u64(61))
}

@(test)
select_proc_base_keeps_whole_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc() {}\nmain :: proc() {\n_ = p.S;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'S' is not declared by 'p'")
	testing.expect_value(t, c.messages[0].primary.start, u64(49))
	testing.expect_value(t, c.messages[0].primary.end, u64(52))
}

@(test)
index_struct_names_type :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns: S\ny := s[0]\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Cannot index 's' of type 'S'")
	testing.expect_value(t, c.messages[0].primary.start, u64(60))
	testing.expect_value(t, c.messages[0].primary.end, u64(61))
}

@(test)
slice_struct_names_type :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns: S\ny := s[0:1]\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Cannot slice 's' of type 'S'")
}

@(test)
cast_pointer_to_int_names_both_sides :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\np: ^int\nx := cast(int)p\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'p' as 'int' from '^int'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: for a pointer to be casted to an integer, it must be converted to 'uintptr' first")
}

@(test)
cast_int_to_pointer_names_goal :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := 1\np := cast(^int)x\n_, _ = p, x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'x' as '^int' from 'int'")
}

@(test)
cast_string_names_int_source :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := 65\ns := cast(string)x\n_ = s\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'x' as 'string' from 'int'")
}

@(test)
assign_proc_value_names_signature :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(x: ^int) -> int {\nreturn 1\n}\nmain :: proc() {\ny: int = p\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'p' of type 'proc(^int) -> int' to 'int' in a variable declaration")
}

@(test)
assign_anonymous_structs_match_structurally :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntake :: proc(s: struct{x: int}) -> struct{x: int} {\nreturn s\n}\nmain :: proc() {\na: struct{x: int} = {x = 1}\nb := take(a)\n_ = b\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
assign_anonymous_struct_mismatch_normalizes_goal :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na: struct{x: int} = {x = 1}\nb: struct{y: int} = a\n_, _ = a, b\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'a' of type 'struct {x: int}' to 'struct {y: int}' in a variable declaration")
}

@(test)
assign_same_shape_structs_suggest_cast :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\na: struct{x: int} = {x = 1}\ns: S = a\n_, _ = a, s\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'a' of type 'struct {x: int}' to 'S' in a variable declaration")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type S")
}

@(test)
call_nil_argument_converts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(x: ^int) -> int {\nreturn 1\n}\nmain :: proc() {\ny := p(nil)\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
call_nil_argument_mismatch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(x: string) -> int {\nreturn 1\n}\nmain :: proc() {\nz := p(nil)\n_ = z\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
}
