package driver

import "core:testing"

@(test)
rawptr_zero :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_nil :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr = nil\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_nil_compare :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\n_ = p == nil\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_pointer_to_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: int\np: rawptr = &x\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_raw_to_pointer :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\nq: ^int = p\n_ = q\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'p' of type 'rawptr' to '^int' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(50))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
rawptr_pointer_cast_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: int\np := cast(rawptr)&x\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_raw_cast_pointer :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\nq := cast(^int)p\n_ = q\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_raw_to_uintptr :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\nq := cast(uintptr)p\n_ = q\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_uintptr_to_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np := cast(rawptr)uintptr(1)\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_int_to_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np := cast(rawptr)int(1)\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'int(1)' as 'rawptr' from 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(47))
	testing.expect_value(t, len(c.messages[0].notes), 2)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\t'1' cannot be represented as the type 'rawptr'") }
	if len(c.messages[0].notes) > 1 { testing.expect_value(t, c.messages[0].notes[1], "\tSuggestion: for an integer to be casted to a pointer, it must be converted to 'uintptr' first") }
}

@(test)
rawptr_raw_to_int :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\nq := cast(int)p\n_ = q\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'p' as 'int' from 'rawptr'")
	testing.expect_value(t, c.messages[0].primary.start, u64(54))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: for a pointer to be casted to an integer, it must be converted to 'uintptr' first") }
}

@(test)
rawptr_deref :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\n_ = p^\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot dereference 'p' of type 'rawptr'")
	testing.expect_value(t, c.messages[0].primary.start, u64(44))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
rawptr_index :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\n_ = p[0]\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot index 'p' of type 'rawptr'")
	testing.expect_value(t, c.messages[0].primary.start, u64(44))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
rawptr_slice :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\n_ = p[:]\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot slice 'p' of type 'rawptr'")
	testing.expect_value(t, c.messages[0].primary.start, u64(44))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
rawptr_add :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\n_ = p + 1\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert '1' to 'rawptr' from 'untyped integer', got 1")
	testing.expect_value(t, c.messages[0].primary.start, u64(48))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
rawptr_equal :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np, q: rawptr\n_ = p == q\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_ordered :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np, q: rawptr\n_ = p < q\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_bitwise :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np, q: rawptr\n_ = p & q\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(49))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
rawptr_size :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n#assert(size_of(rawptr) == size_of(uintptr))\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_align :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n#assert(align_of(rawptr) == align_of(uintptr))\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_to_any :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\nx: any = p\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_distinct :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nR :: distinct rawptr\np: R = nil\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_type_alias :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nR :: rawptr\np: R = nil\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_call_arg :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nf :: proc(p: rawptr) { _ = p }\nx: int\nf(&x)\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_return_ptr :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nf :: proc(p: ^int) -> rawptr { return p }\n_ = f\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_transmute :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\nu := transmute(uintptr)p\n_ = u\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_constant :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np :: rawptr(nil)\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "'rawptr(nil)' is not a compile-time known constant")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
rawptr_compare_typed :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: int\np: rawptr\n_ = p == &x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_compare_cstring :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\ns: cstring\n_ = p == s\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Mismatched types 'rawptr' and 'cstring'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(55))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
rawptr_cast_cstring :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np: rawptr\ns := cast(cstring)p\n_ = s\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_distinct_pointer_source :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nP :: distinct ^int\np:P\nr:rawptr=p\n_ = r\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_distinct_raw_goal :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nR :: distinct rawptr\np:rawptr\nr:R=p\n_ = r\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'p' of type 'rawptr' to 'R' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(64))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type R") }
}

@(test)
rawptr_cstring_to_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\ns:cstring\np := cast(rawptr)s\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_raw_to_multiptr :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np:rawptr\nq := cast([^]int)p\n_ = q\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_nil_to_int :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := int(nil)\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'nil' as 'int' from 'untyped nil'")
	testing.expect_value(t, c.messages[0].primary.start, u64(39))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
rawptr_nil_to_union :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nU :: union {int, bool}\nx := U(nil)\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_raw_literal_value :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np := rawptr{1}\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Illegal compound literal, rawptr cannot be used as a compound literal with fields")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
rawptr_raw_to_pointer_order :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np:rawptr\nq:^int\n_ = p >= q\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_pointer_to_raw_order :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np:rawptr\nq:^int\n_ = q < p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_raw_to_uint :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np:rawptr\nu := cast(uint)p\n_ = u\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'p' as 'uint' from 'rawptr'")
	testing.expect_value(t, c.messages[0].primary.start, u64(54))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: for a pointer to be casted to an integer, it must be converted to 'uintptr' first") }
}

@(test)
rawptr_uint_to_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np := cast(rawptr)uint(1)\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'uint(1)' as 'rawptr' from 'uint'")
	testing.expect_value(t, c.messages[0].primary.start, u64(47))
	testing.expect_value(t, len(c.messages[0].notes), 2)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\t'1' cannot be represented as the type 'rawptr'") }
	if len(c.messages[0].notes) > 1 { testing.expect_value(t, c.messages[0].notes[1], "\tSuggestion: for an integer to be casted to a pointer, it must be converted to 'uintptr' first") }
}

@(test)
rawptr_distinct_source_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nR :: distinct rawptr\na:R\nb:rawptr\nb=a\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_distinct_compare_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nR :: distinct rawptr\na:R\nb:rawptr\n_ = a == b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_distinct_ptr_cast_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nP :: distinct ^int\na:P\nb:=cast(rawptr)a\n_ = b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_procedure_cast_to_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np:proc()\nr:=cast(rawptr)p\n_ = r\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_procedure_cast_from_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nr:rawptr\np:=cast(proc())r\n_ = p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_procedure_assignment_reject :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np:proc()\nr:rawptr\np = r\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'r' of type 'rawptr' to 'proc()' in assignment")
}

@(test)
rawptr_untyped_integer_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := cast(rawptr)42\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast '42' as 'rawptr' from 'untyped integer'")
	testing.expect_value(t, len(c.messages[0].notes), 2)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\t'42' cannot be represented as the type 'rawptr'") }
	if len(c.messages[0].notes) > 1 { testing.expect_value(t, c.messages[0].notes[1], "\tSuggestion: for an integer to be casted to a pointer, it must be converted to 'uintptr' first") }
}

@(test)
rawptr_untyped_integer_pointer :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := cast(^int)42\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast '42' as '^int' from 'untyped integer'")
	testing.expect_value(t, len(c.messages[0].notes), 2)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\t'42' cannot be represented as the type '^int'") }
	if len(c.messages[0].notes) > 1 { testing.expect_value(t, c.messages[0].notes[1], "\tSuggestion: for an integer to be casted to a pointer, it must be converted to 'uintptr' first") }
}

@(test)
rawptr_untyped_integer_multipointer :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := cast([^]int)42\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast '42' as '[^]int' from 'untyped integer'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\t'42' cannot be represented as the type '[^]int'") }
}

@(test)
rawptr_typed_integer_multipointer :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := cast([^]int)int(1)\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'int(1)' as '[^]int' from 'int'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\t'1' cannot be represented as the type '[^]int'") }
}

@(test)
rawptr_bool_to_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := cast(rawptr)true\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'true' as 'rawptr' from 'untyped bool'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\t'true' cannot be represented as the type 'rawptr'") }
}

@(test)
rawptr_float_to_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := cast(rawptr)1.5\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast '1.5' as 'rawptr' from 'untyped float'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\t'3.0/2' cannot be represented as the type 'rawptr'") }
}

@(test)
rawptr_multi_to_pointer :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np:[^]int\nx := cast(^int)p\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_distinct_raw_vs_pointer :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nR :: distinct rawptr\na:R\nb:^int\n_ = a == b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Mismatched types 'R' and '^int'.")
}

@(test)
rawptr_distinct_raw_vs_multi :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nR :: distinct rawptr\na:R\nb:[^]int\n_ = a == b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Mismatched types 'R' and '[^]int'.")
}

@(test)
rawptr_distinct_raw_pointer_cast :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nR :: distinct rawptr\na:R\nb:=cast(^int)a\n_ = b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_distinct_raw_cstring_cast :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nR :: distinct rawptr\na:R\nb:=cast(cstring)a\n_ = b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_raw_procedure_compare :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\np:rawptr\nq:proc()\n_ = p == q\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Mismatched types 'rawptr' and 'proc()'.")
}

@(test)
rawptr_map_key :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nm: map[rawptr]int\np:rawptr\n_ = m[p]\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_array :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na:[2]rawptr\n_ = a[0]\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_struct :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nS :: struct {p:rawptr}\ns:S\n_ = s.p\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_slice_container :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\na:[]rawptr\n_ = a\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_procedure_argument :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nf :: proc(p:rawptr) -> rawptr { return p }\n_ = f(nil)\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_union :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nU :: union {rawptr, int}\nx:U=nil\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_array_layout :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n#assert(size_of([3]rawptr) == 3 * size_of(uintptr))\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_field_offset :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nS :: struct{a:u8, p:rawptr}\nx := offset_of(S,p)\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_polymorphic :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nf :: proc(x:$T) -> T { return x }\np:rawptr\n_ = f(p)\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_distinct_raw_integer :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nR :: distinct rawptr\nx := cast(R)int(1)\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'int(1)' as 'R' from 'int'")
	testing.expect_value(t, len(c.messages[0].notes), 2)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\t'1' cannot be represented as the type 'R'") }
	if len(c.messages[0].notes) > 1 { testing.expect_value(t, c.messages[0].notes[1], "\tSuggestion: for an integer to be casted to a pointer, it must be converted to 'uintptr' first") }
}

@(test)
rawptr_distinct_raw_bool :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nR :: distinct rawptr\nx := cast(R)true\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'true' as 'R' from 'untyped bool'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	if len(c.messages[0].notes) > 0 { testing.expect_value(t, c.messages[0].notes[0], "\t'true' cannot be represented as the type 'R'") }
}

@(test)
rawptr_distinct_multi_raw :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nM :: distinct [^]int\nr:rawptr\nx := cast(M)r\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_distinct_multi_pointer :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nM :: distinct [^]int\na:^int\nx := cast(M)a\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
rawptr_distinct_raw_cstring :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nR :: distinct rawptr\ns:cstring\nx := cast(R)s\n_ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.error, Check_Error.None)
	testing.expect_value(t, r.diagnostics, 0)
}
