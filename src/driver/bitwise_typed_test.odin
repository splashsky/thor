package driver

import "core:testing"

@(test)
bitwise_typed_st_st :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:S\nb:S\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(114))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_st_st2 :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:S\nb:T\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a & b' : 'S' vs 'T'")
	testing.expect_value(t, c.messages[0].primary.start, u64(114))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_st_int :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:S\nb:int\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a & b' : 'S' vs 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(116))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_int_st :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:int\nb:S\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a & b' : 'int' vs 'S'")
	testing.expect_value(t, c.messages[0].primary.start, u64(116))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_ptr_ptr :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:^int\nb:^int\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(120))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_ptr_int :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:^int\nb:int\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a & b' : '^int' vs 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(119))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_sl_sl :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:[]int\nb:[]int\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(122))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_map_map :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:map[int]int\nb:map[int]int\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(134))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_enum_enum :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:E\nb:E\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_typed_enum_int :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:E\nb:int\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a & b' : 'E' vs 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(116))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_enum_enum2 :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nS :: struct{x:int}\nT :: struct{x:int}\nE :: enum {A,B}\nF :: enum {A,B}\nmain :: proc() {\na:E\nb:F\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a & b' : 'E' vs 'F'")
	testing.expect_value(t, c.messages[0].primary.start, u64(114))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_set_int :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na:bit_set[0..=3]\nb:int\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a & b' : 'bit_set[0..=3]' vs 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(75))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_bb_andnot :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na,b:bool\n_ = a &~ b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&~' is only allowed with integers and bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(61))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_set_set :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na,b:bit_set[0..=3]\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_typed_ptr_ptr_andnot :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na,b:^int\n_ = a &~ b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&~' is only allowed with integers and bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(61))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_typed_string_string :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\na,b:string\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(63))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}
