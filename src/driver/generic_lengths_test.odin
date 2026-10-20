package driver

import "core:testing"

// `$N` array-length instantiation through the driver: declaration
// recording, call-time goal materialization, and the reference
// diagnostics. Array fixtures use zero-value declarations because
// composite literals do not evaluate in this toolchain yet.

@(test)
generic_lengths_mismatch_assigns :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v\n}\nmain :: proc() {\nbuf: [3]int\nf(4, buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'buf' of type '[3]int' to '[4]int' in a procedure argument")
}

@(test)
generic_lengths_match_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v\n}\nmain :: proc() {\nbuf: [3]int\nf(3, buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_lengths_reject_value_default :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int = 3, v: [N]int) {\n_ = v\n}\nmain :: proc() {\nbuf: [3]int\nf(3, buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM024")
	testing.expect_value(t, c.messages[0].message, "Constant parameters cannot have a default value")
}

@(test)
generic_lengths_reject_type_default :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($T: typeid = int, v: T) -> T {\nreturn v\n}\nmain :: proc() {\nx := f(3)\n_ = x\n}\n")
	if !ok {
		return
	}
	// The declaration error matches; the call cascades stay out of
	// reach until `typeid` resolves in this toolchain.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM024")
	testing.expect_value(t, c.messages[0].message, "A type parameter may not have a default value")
}

@(test)
generic_lengths_require_constant_argument :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v\n}\nmain :: proc() {\nn := 4\nbuf: [4]int\nf(n, buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Expected a constant value for this polymorphic name parameter, got n")
	testing.expect_value(t, c.messages[1].message, "Cannot assign value 'buf' of type '[4]int' to '[0]int' in a procedure argument")
}

@(test)
generic_lengths_reject_non_integer_argument :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v\n}\nmain :: proc() {\nbuf: [3]int\nf(\"x\", buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 3)
	testing.expect_value(t, c.messages[0].message, "Array count must be a constant integer")
	testing.expect_value(t, c.messages[2].message, "Cannot assign value 'buf' of type '[3]int' to '[0]int' in a procedure argument")
}

@(test)
generic_lengths_reject_negative_count :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v\n}\nmain :: proc() {\nbuf: [3]int\nf(-1, buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Invalid negative array count, -1")
	testing.expect_value(t, c.messages[1].message, "Cannot assign value 'buf' of type '[3]int' to '[0]int' in a procedure argument")
}

@(test)
generic_lengths_reject_huge_count :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v\n}\nmain :: proc() {\nbuf: [3]int\nf(999999999999999999999, buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 3)
	testing.expect_value(t, c.messages[0].message, "Array count too large, 999999999999999999999")
	testing.expect_value(t, c.messages[2].message, "Cannot assign value 'buf' of type '[3]int' to '[0]int' in a procedure argument")
}

@(test)
generic_lengths_report_missing_parameters :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v\n}\nmain :: proc() {\nbuf: [3]int\nf(buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Parameter 'v' of type '[0]int' is missing in procedure call")
	testing.expect_value(t, c.messages[1].message, "Cannot assign value 'buf' of type '[3]int' to 'int' in a procedure argument")
}

@(test)
generic_lengths_report_undeclared_length :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($K: int, v: [M]int) {\n_, _ = K, v\n}\nmain :: proc() {\nbuf: [3]int\nf(3, buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Undeclared name: M")
	testing.expect_value(t, c.messages[1].message, "Cannot assign value 'buf' of type '[3]int' to '[0]int' in a procedure argument")
}

@(test)
generic_lengths_report_forward_length :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(v: [N]int, $N: int) {\n_ = v\n}\nmain :: proc() {\nbuf: [3]int\nf(buf, 3)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Undeclared name: N")
	testing.expect_value(t, c.messages[1].message, "Cannot assign value 'buf' of type '[3]int' to '[0]int' in a procedure argument")
}

@(test)
generic_lengths_report_plain_length :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($K: int, N: int, v: [N]int) {\n_, _, _ = K, N, v\n}\nmain :: proc() {\nbuf: [3]int\nf(1, 3, buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Array count must be a constant integer, got N")
	testing.expect_value(t, c.messages[1].message, "Cannot assign value 'buf' of type '[3]int' to '[0]int' in a procedure argument")
}

@(test)
generic_lengths_report_bound_redeclaration :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [$N]int) -> int {\n_ = v\nreturn N\n}\nmain :: proc() {\nbuf: [3]int\nx := f(3, buf)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Redeclaration of 'N' in this scope")
}

@(test)
generic_lengths_accept_body_value :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) -> int {\nx := N + 1\n_ = v\nreturn x\n}\nmain :: proc() {\nbuf: [3]int\nx := f(3, buf)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_lengths_accept_result_length :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int) -> [N]int {\nv: [N]int\nreturn v\n}\nmain :: proc() {\nx := f(3)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_lengths_accept_named_arguments :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v\n}\nmain :: proc() {\nbuf: [3]int\nf(v=buf, N=3)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_lengths_accept_zero_count :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v\n}\nmain :: proc() {\nbuf: [0]int\nf(0, buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_lengths_accept_multiple_names :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($M: int, $N: int, a: [M]int, b: [N]int) {\n_, _ = a, b\n}\nmain :: proc() {\na: [2]int\nb: [3]int\nf(2, 3, a, b)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_lengths_report_missing_name :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]$T) -> T {\nreturn v[0]\n}\nmain :: proc() {\nx := f()\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Parameter 'N' of type 'int' is missing in procedure call")
}

@(test)
generic_lengths_unbind_duplicate_name :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v\n}\nmain :: proc() {\nbuf: [3]int\nf(N=3, N=4, v=buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Duplicate parameter 'N' in procedure call")
	testing.expect_value(t, c.messages[1].message, "Cannot assign value 'buf' of type '[3]int' to '[0]int' in a procedure argument")
}

@(test)
generic_lengths_unbind_mixed_duplicate :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v\n}\nmain :: proc() {\nbuf: [3]int\nf(3, v=buf, N=4)\n}\n")
	if !ok {
		return
	}
	// Span order, matching the reference exactly.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'buf' of type '[3]int' to '[0]int' in a procedure argument")
	testing.expect_value(t, c.messages[1].message, "Duplicate parameter 'N' in procedure call")
}

@(test)
generic_lengths_keep_variable_element_miss :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]$T) -> T {\nreturn v[0]\n}\nmain :: proc() {\nbuf: [3]int\nx := f(4, buf)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot determine polymorphic type from parameter: '[3]int' to '[4]$T'")
}
