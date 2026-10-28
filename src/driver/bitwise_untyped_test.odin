package driver

import "core:testing"

@(test)
bitwise_untyped_tf_uf :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:f32\n_ = a & 1.0\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(112))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_uf_tf :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:f32\n_ = 1.0 & a\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(114))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_tf_ui :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:f32\n_ = a & 1\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(112))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_ti_uf :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:int\n_ = a & 1.5\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "'1.5' truncated to 'int', got 3.0/2")
	testing.expect_value(t, c.messages[0].primary.start, u64(114))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_uf_ti :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:int\n_ = 1.5 & a\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "'1.5' truncated to 'int', got 3.0/2")
	testing.expect_value(t, c.messages[0].primary.start, u64(110))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_uf_uf :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\n\n_ = 1.5 & 2.5\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(109))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_uf_ui :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\n\n_ = 1.5 & 2\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(109))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_ui_uf :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\n\n_ = 2 & 1.5\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(107))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_set_uf :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na:bit_set[0..=3]\n_ = a & 1.5\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1.5' to 'bit_set[0..=3]' from 'untyped float'")
	testing.expect_value(t, c.messages[0].primary.start, u64(71))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_int_floatwhole :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na:int\n_ = a & 1.0\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_untyped_unt_float_andnot :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\n\n_ = 1.5 &~ 2.5\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&~' is only allowed with integers and bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(55))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_bool_lit :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n\n_ = true &~ false\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&~' is only allowed with integers and bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(40))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_bool_var :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na:bool\n_ = a &~ true\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&~' is only allowed with integers and bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(43))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_int_fraction :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na:i32\n_ = a & 1.5\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "'1.5' truncated to 'i32', got 3.0/2")
	testing.expect_value(t, c.messages[0].primary.start, u64(44))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_float_huge :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na:f32\n_ = a & 1e300\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert numeric value '1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000' from '1e300' to 'f32' from 'untyped integer'")
	testing.expect_value(t, c.messages[0].primary.start, u64(44))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_set_int :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na:bit_set[0..=3]\n_ = a & 1\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'bit_set[0..=3]' from 'untyped integer'")
	testing.expect_value(t, c.messages[0].primary.start, u64(55))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_set_bool :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na:bit_set[0..=3]\n_ = a & true\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 'true' to 'bit_set[0..=3]' from 'untyped bool'")
	testing.expect_value(t, c.messages[0].primary.start, u64(55))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_bool_set :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na:bit_set[0..=3]\n_ = true & a\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 'true' to 'bit_set[0..=3]' from 'untyped bool'")
	testing.expect_value(t, c.messages[0].primary.start, u64(51))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_str_andnot :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na,b:string\n_ = a &~ b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&~' is only allowed with integers and bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(47))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_int_uf_negative :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na:i32\n_ = a & -2.0\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_untyped_typed_const_float :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na:i32: 7\n_ = a & 1.0\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_untyped_typed_const_float_rev :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na:i32: 7\n_ = 1.0 & a\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_untyped_int_overflow :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na:u8\n_ = a & 300.0\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "'300.0' truncated to 'u8', got 300")
	testing.expect_value(t, c.messages[0].primary.start, u64(43))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_bool_float :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na:bool\n_ = a & 1.5\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert '1.5' to 'bool' from 'untyped float', got 3.0/2")
	testing.expect_value(t, c.messages[0].primary.start, u64(61))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_float_bool :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na:bool\n_ = 1.5 & a\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert '1.5' to 'bool' from 'untyped float', got 3.0/2")
	testing.expect_value(t, c.messages[0].primary.start, u64(57))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_string_float :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na:string\n_ = a & 1.5\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert '1.5' to 'string' from 'untyped float', got 3.0/2")
	testing.expect_value(t, c.messages[0].primary.start, u64(63))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_float_string :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na:string\n_ = 1.5 & a\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert '1.5' to 'string' from 'untyped float', got 3.0/2")
	testing.expect_value(t, c.messages[0].primary.start, u64(59))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_enum_string :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na:E\n_ = a & \"x\"\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '\"x\"' to 'E' from 'untyped string'")
	testing.expect_value(t, c.messages[0].primary.start, u64(58))
	testing.expect_value(t, len(c.messages[0].notes), 3)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean?") }
	if len(c.messages[0].notes) > 1 { testing.expect_value(t, c.messages[0].notes[1], "\t\t.A") }
	if len(c.messages[0].notes) > 2 { testing.expect_value(t, c.messages[0].notes[2], "\t\t.B") }
}

@(test)
bitwise_untyped_string_enum :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na:E\n_ = \"x\" & a\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '\"x\"' to 'E' from 'untyped string'")
	testing.expect_value(t, c.messages[0].primary.start, u64(54))
	testing.expect_value(t, len(c.messages[0].notes), 3)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean?") }
	if len(c.messages[0].notes) > 1 { testing.expect_value(t, c.messages[0].notes[1], "\t\t.A") }
	if len(c.messages[0].notes) > 2 { testing.expect_value(t, c.messages[0].notes[2], "\t\t.B") }
}

@(test)
bitwise_untyped_set_string :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na:bit_set[0..=3]\n_ = a & \"x\"\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '\"x\"' to 'bit_set[0..=3]' from 'untyped string'")
	testing.expect_value(t, c.messages[0].primary.start, u64(71))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_string_set :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na:bit_set[0..=3]\n_ = \"x\" & a\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '\"x\"' to 'bit_set[0..=3]' from 'untyped string'")
	testing.expect_value(t, c.messages[0].primary.start, u64(67))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_nil_nil :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\n\n_ = nil & nil\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(55))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_nil_nil_andnot :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\n\n_ = nil &~ nil\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&~' is only allowed with integers and bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(55))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
bitwise_untyped_fold_constant :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na: i32 : 7\nb :: a & 1.0\n#assert(b == 1)\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}
