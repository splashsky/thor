package driver

import "core:testing"

// Called generic bodies check once per declaration through the
// driver: parameters and type variables come from the record,
// undeclared names report at the instantiation site, and second
// calls never re-report. Uncalled declarations stay silent.

@(test)
generic_bodies_called_report_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) -> T {\nreturn undefined_name\n}\nmain :: proc() {\na := f(3)\nb := f(4.5)\n_, _ = a, b\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined_name")
}

@(test)
generic_bodies_uncalled_stay_silent :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) -> T {\nreturn undefined_name\n}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_clean_accept :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) -> T {\ny := x\nreturn y\n}\nmain :: proc() {\na := f(3)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_type_var_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) -> T {\ny: T = x\nreturn y\n}\nmain :: proc() {\na := f(3)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_length_index_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v[0]\n}\nmain :: proc() {\nbuf: [3]int\nf(3, buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_forward_call_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nf(1)\n}\nf :: proc(x: $T) {\n_ = undefined_name\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined_name")
}

@(test)
generic_bodies_operator_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) -> T {\nreturn x + 1\n}\nmain :: proc() {\na := f(1)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_conversion_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) {\ny: int = x\n_ = y\n}\nmain :: proc() {\nf(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_call_arg_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ng :: proc(a: int) {\n_ = a\n}\nf :: proc(x: $T) {\ng(x)\n}\nmain :: proc() {\nf(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_select_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nP :: struct {\na: int\n}\nf :: proc(s: $T) {\n_ = s.a\n}\nmain :: proc() {\np: P\nf(p)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_poly_local_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) -> T {\ny: T = x\nreturn y + 1\n}\nmain :: proc() {\na := f(1)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_compare_unary_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) {\nif x == 1 {\n_ = 1\n}\n_ = -x\n}\nmain :: proc() {\nf(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_subst_operator_span_filter :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) -> T {\nreturn x + 1\n}\nmain :: proc() {\na := f(\"s\")\nb := f(2.5)\n_, _ = a, b\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '1' to 'string' from 'untyped integer', got 1")
}

@(test)
generic_bodies_subst_same_instantiation_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) -> T {\nreturn x + 1\n}\nmain :: proc() {\na := f(\"s\")\nb := f(\"t\")\n_, _ = a, b\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
}

@(test)
generic_bodies_subst_bound_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v[3]\n}\nmain :: proc() {\nbuf: [3]int\nf(3, buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '3' is out of bounds range 0..<3, got 3")
}

@(test)
generic_bodies_subst_length_clean_first_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v[3]\n}\nmain :: proc() {\nbuf5: [5]int\nbuf3: [3]int\nf(5, buf5)\nf(3, buf3)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
}

@(test)
generic_bodies_subst_two_spans_report :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) {\ny: int = x\nz: string = x\n_, _ = y, z\n}\nmain :: proc() {\nf(1)\nf(\"s\")\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'x' of type 'string' to 'int' in a variable declaration")
	testing.expect_value(t, c.messages[1].code, "SEM016")
	testing.expect_value(t, c.messages[1].message, "Cannot assign value 'x' of type 'int' to 'string' in a variable declaration")
}

@(test)
generic_bodies_subst_conversion_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) {\ny: int = x\n_ = y\n}\nmain :: proc() {\nf(\"s\")\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'x' of type 'string' to 'int' in a variable declaration")
}

@(test)
generic_bodies_subst_invalid_call_skips_body :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) -> T {\nreturn undefined_name\n}\nmain :: proc() {\na := f(1, 2)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Too many arguments for 'f', expected 1 arguments, got 2")
}

@(test)
generic_bodies_subst_two_vars_mismatch :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: $T, b: $E) -> T {\nreturn a + b\n}\nmain :: proc() {\nr := f(1, \"s\")\n_ = r\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a + b' : 'int' vs 'string'")
}

@(test)
generic_bodies_subst_recursion_terminates :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(n: $T) -> T {\nreturn f(n)\n}\nmain :: proc() {\na := f(1)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_subst_forward_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := f(\"s\")\n_ = a\n}\nf :: proc(x: $T) -> T {\nreturn x + 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
}

@(test)
generic_bodies_subst_missing_param_skips_body :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ng :: proc(y: $E) -> E {\nreturn y\n}\nf :: proc(x: $T) {\na := g(x)\n_ = a\n}\nmain :: proc() {\nf()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Parameter 'x' of type '$T' is missing in procedure call")
}

@(test)
generic_bodies_subst_nested_chain_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ng :: proc(y: $E) -> E {\nreturn y + 1\n}\nf :: proc(x: $T) {\na := g(x)\n_ = a\n}\nmain :: proc() {\nf(\"s\")\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
}

@(test)
generic_bodies_subst_length_clean_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) {\n_ = v[2]\n}\nmain :: proc() {\nbuf: [3]int\nf(3, buf)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_subst_two_vars_accept :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: $T, b: $E) -> T {\nreturn a + b\n}\nmain :: proc() {\nr := f(1, 2)\n_ = r\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_bodies_named_result_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T) -> (r: T) {\nr = x\nreturn\n}\nmain :: proc() {\na := f(1)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
