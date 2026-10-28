package driver

import "core:testing"

@(test)
declare_address_array :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\na: [2]S\np: ^S = a[0]\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'a[0]' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(66))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 {
		testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `&a[0]`")
	}
}

@(test)
declare_address_assign :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns: S\np: ^S\np = s\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 's' of type 'S' to '^S' in assignment")
	testing.expect_value(t, c.messages[0].primary.start, u64(65))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 {
		testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `&s`")
	}
}

@(test)
declare_address_call :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns :: proc() -> S { return {} }\nx: ^S = s()\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 's()' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(89))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
declare_address_composite :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\np: ^S = S{}\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'S{}' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(58))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
declare_address_const :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns :: 1\np: ^int = s\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 's' to '^int' from 'untyped integer'")
	testing.expect_value(t, c.messages[0].primary.start, u64(67))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
declare_address_field :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns: struct {x: S}\np: ^S = s.x\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 's.x' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(75))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 {
		testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `&s.x`")
	}
}

@(test)
declare_address_global :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\ns: S\np: ^S = s\nmain :: proc() {}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 's' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(46))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 {
		testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `&s`")
	}
}

@(test)
declare_address_local :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns: S\np: ^S = s\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 's' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(63))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 {
		testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `&s`")
	}
}

@(test)
declare_address_mismatch :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns: S\np: ^int = s\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 's' of type 'S' to '^int' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(65))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
declare_address_multi :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns: S\np, q: ^S = s, s\n_ = p; _ = q\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 's' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(66))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 {
		testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `&s`")
	}
	testing.expect_value(t, c.messages[1].message, "Cannot assign value 's' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[1].primary.start, u64(69))
	testing.expect_value(t, len(c.messages[1].notes), 1)
	if len(c.messages[1].notes) > 0 {
		testing.expect_value(t, c.messages[1].notes[0], "\tSuggestion: Did you mean `&s`")
	}
}

@(test)
declare_address_parameter :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\np :: proc(s: S) { x: ^S = s; _ = x }\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 's' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(76))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
declare_address_paren :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\ns: S\np: ^S = (s)\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value '(s)' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(63))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 {
		testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `&(s)`")
	}
}

@(test)
declare_address_slice :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\nmain :: proc() {\na: []S\np: ^S = a[0]\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'a[0]' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(65))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 {
		testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `&a[0]`")
	}
}

@(test)
declare_address_slice_call :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\ns :: proc() -> []S {return nil}\nmain :: proc() {\np: ^S = s()[0]\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 's()[0]' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(90))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 {
		testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `&s()[0]`")
	}
}

@(test)
declare_address_slice_parameter :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int}\np :: proc(a: []S) { x: ^S = a[0]; _ = x }\nmain :: proc() {}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'a[0]' of type 'S' to '^S' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(61))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 {
		testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `&a[0]`")
	}
}

@(test)
declare_address_string_index :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ns: string\np: ^u8 = s[0]\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 's[0]' of type 'u8' to '^u8' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(49))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}
