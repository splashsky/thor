package driver

import "core:testing"

// Address-of, dereference, and prefix-`^` diagnostics against the
// reference shapes: `&` takes addresses of addressable values and
// reports taken/undetermined shapes otherwise, suffix `^`
// dereferences pointers and reports operand types otherwise, and
// prefix `^` in value position is a type used as a value with
// position-specific shapes.

@(test)
address_variable_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nv := 7\np := &v\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
address_literal_reports_constant :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\np := &42\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Cannot take the pointer address of '42' which is a constant")
}

@(test)
address_type_name_reports_taken :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\np := &int\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Cannot take the pointer address of 'int'")
}

@(test)
address_failed_call_reports_undetermined :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\np := &foo().x\n_ = p\n}\n")
	if !ok {
		return
	}
	// The address shape reports first; the call-resolution slice
	// reports the undeclared callee at its own span, matching the
	// reference order.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Cannot address value 'foo().x' as it has not got a determined type yet")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: foo")
}

@(test)
caret_type_decl_reports_true_spelling :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ni := ^int\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign a type '^int' to variable 'i'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tThe type of the variable 'i' cannot be inferred as a type and does not have a default type")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(39))
}

@(test)
caret_misuse_decl_reports_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nv := 1\ni := ^v\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "^ is used for pointer types, did you mean '&v'?")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tThe type of the variable 'i' cannot be inferred as a type and does not have a default type")
}

@(test)
caret_undeclared_reports_invalid :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ni := ^nosuch\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign a type '^invalid type' to variable 'i'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: nosuch")
}

@(test)
caret_nested_keeps_true_spelling :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ni := ^^int\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign a type '^^int' to variable 'i'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
}

@(test)
deref_typename_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := int^\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Cannot dereference 'int' because it is a type")
}

@(test)
deref_union_keeps_name :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union { int, string }\nmain :: proc() {\nu : U = 7\nx := u^\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Cannot dereference 'u' of type 'U'")
}

@(test)
deref_multiptr_suggests_index :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nmp : [^]int\nx := mp^\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Cannot dereference 'mp' of type '[^]int'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tDid you mean 'mp[0]'?")
}

@(test)
binary_type_operand_ambiguous :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := ^int + 1\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "'^int' is not an expression but a type, in this context it is ambiguous")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(39))
}

@(test)
binary_type_equality_short :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := (^int == 1)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "'^int' is not an expression but a type")
}

@(test)
file_type_value_ambiguous :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv := ^int\nmain :: proc() {\n_ = v\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "'^int' is not an expression but a type, in this context it is ambiguous")
	testing.expect_value(t, c.messages[0].primary.start, u64(18))
	testing.expect_value(t, c.messages[0].primary.end, u64(22))
}

@(test)
const_nil_misuse_stays_single :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nC :: ^nil\n_ = C\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
}

@(test)
return_type_reports_statement :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> int {\nreturn ^int\n}\nmain :: proc() {\n_ = f()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM018")
	testing.expect_value(t, c.messages[0].message, "Cannot assign '^int', a type, to return statement")
}

@(test)
argument_type_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: int) {\n}\nmain :: proc() {\nf(^int)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot assign '^int', a type, to a procedure argument")
}

@(test)
strip_address_argument_suggests :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntake :: proc(x: int) {}\nmain :: proc() {\nv := 7\ntake(&v)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value '&v' of type '^int' to 'int' in a procedure argument")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `v`")
}

@(test)
loop_string_rune_notes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfor c in \"hi\" {\np := &c\n_ = p\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, len(c.messages[0].notes), 2)
}

@(test)
count_mismatch_points_at_name :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc() -> (int, int) {\nreturn 1, 2\n}\nmain :: proc() {\np := foo()\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Assignment count mismatch '1' = '2'")
	testing.expect_value(t, c.messages[0].primary.start, c.messages[0].primary.end)
}
