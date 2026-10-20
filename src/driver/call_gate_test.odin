package driver

import "core:testing"

// Multi-value call gates in single-value positions: conditions,
// operators, selectors, indices, cases, tags, and composites.

@(test)
body_gate_cond_multi_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nmain :: proc() {\nif two(1) {\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "2-valued expression found where single value expected")
}

@(test)
body_gate_cond_void_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nnores :: proc(x: int) {\n}\nmain :: proc() {\nif nores(1) {\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "'nores(1)' call does not return a value and cannot be used as a value")
}

@(test)
body_gate_binary_arithmetic_void_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nnores :: proc(x: int) {\n}\nmain :: proc() {\n_ = 1 + nores(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "'nores(1)' used as a value")
}

@(test)
body_gate_binary_comparison_void_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nnores :: proc(x: int) {\n}\nmain :: proc() {\n_ = 1 == nores(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "'nores(1)' call does not return a value and cannot be used as a value")
}

@(test)
body_gate_binary_right_multi_counts_single :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nmain :: proc() {\n_ = 1 + two(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "2-valued expression found where single value expected")
}

@(test)
body_gate_binary_left_multi_counts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nmain :: proc() {\n_ = two(1) + 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Assignment count mismatch '1' = '2'")
	testing.expect_value(t, c.messages[1].code, "SEM015")
	testing.expect_value(t, c.messages[1].message, "2-valued expression found where single value expected")
}

@(test)
body_gate_unary_multi_counts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nmain :: proc() {\n_ = -two(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Assignment count mismatch '1' = '2'")
	testing.expect_value(t, c.messages[1].code, "SEM010")
	testing.expect_value(t, c.messages[1].message, "Operator '-' is not allowed with 'two(1)'")
}

@(test)
body_gate_index_unary_reports_operator_only :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nf :: proc(s: string) {\n_ = s[-two(1)]\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Operator '-' is not allowed with 'two(1)'")
}

@(test)
body_gate_case_compound_shapes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nnores :: proc(x: int) {\n}\nmain :: proc() {\nswitch 1 {\ncase two(1):\n_ = 1\ncase nores(1):\n_ = 2\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "2-valued expression found where single value expected")
	testing.expect_value(t, c.messages[1].code, "SEM015")
	testing.expect_value(t, c.messages[1].message, "'nores(1)' used as a value")
}

@(test)
body_gate_composite_keyed_multi_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nS :: struct {\nx: int,\n}\nmain :: proc() {\ns := S{x = two(1)}\n_ = s\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "2-valued expression found where single value expected")
}

@(test)
body_gate_composite_keyed_void_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nnores :: proc(x: int) {\n}\nS :: struct {\nx: int,\n}\nmain :: proc() {\ns := S{x = nores(1)}\n_ = s\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "'nores(1)' call does not return a value and cannot be used as a value")
}

@(test)
body_gate_composite_positional_splice_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nS :: struct {\nx: int,\ny: bool,\n}\nmain :: proc() {\ns := S{two(1)}\n_ = s\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_gate_tag_shapes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nnores :: proc(x: int) {\n}\nmain :: proc() {\nswitch two(1) {\ncase 1:\n_ = 1\n}\nswitch nores(1) {\ncase 1:\n_ = 2\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "2-valued expression found where single value expected")
	testing.expect_value(t, c.messages[1].code, "SEM015")
	testing.expect_value(t, c.messages[1].message, "'nores(1)' call does not return a value and cannot be used as a value")
}

@(test)
body_gate_select_call_shapes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nnores :: proc(x: int) {\n}\nmain :: proc() {\n_ = nores(1).x\n_ = two(1).x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 3)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "Cannot use a selector expression on 0-value expression")
	testing.expect_value(t, c.messages[1].code, "SEM016")
	testing.expect_value(t, c.messages[1].message, "Assignment count mismatch '1' = '2'")
	testing.expect_value(t, c.messages[2].code, "SEM011")
	testing.expect_value(t, c.messages[2].message, "'two(1)' of type 'int, bool' has no field 'x'")
}

@(test)
body_expand_multi_declare_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nmain :: proc() {\na, b := two(1)\n_, _ = a, b\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_gate_for_void_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nnores :: proc(x: int) {\n}\nmain :: proc() {\nfor v in nores(1) {\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "'nores(1)' call does not return a value and cannot be used as a value")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: v")
}

@(test)
body_gate_for_multi_splat_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nmain :: proc() {\nfor v in two(1) {\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_gate_for_splat_final_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\npair :: proc(x: int) -> (int, int) {\nreturn x, x\n}\nmain :: proc() {\nfor v in pair(1) {\n_ = v + 1\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "The final type of 2-valued expression must be a boolean, got int")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: v")
}

@(test)
body_gate_for_splat_pair_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nkv :: proc(x: int) -> (int, string, bool) {\nreturn x, \"s\", true\n}\nmain :: proc() {\nfor k, e in kv(1) {\n_, _ = k, e\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_gate_for_splat_arity_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nmain :: proc() {\nfor k, e in two(1) {\n_, _ = k, e\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Expected a maximum of 1 identifiers, got 2")
	testing.expect_value(t, c.messages[1].code, "SEM020")
	testing.expect_value(t, c.messages[1].message, "Expected a 3-valued expression on the rhs, got (int, bool)")
}

@(test)
body_gate_for_gated_binds_operand :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nmain :: proc() {\nfor v in -two(1) {\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Operator '-' is not allowed with 'two(1)'")
}

@(test)
body_gate_range_multi_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nmain :: proc() {\nfor i in 0..<two(1) {\n_ = i\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "2-valued expression found where single value expected")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: i")
}

@(test)
body_gate_range_void_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nnores :: proc(x: int) {\n}\nmain :: proc() {\nfor i in 0..<nores(1) {\n_ = i\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "'nores(1)' used as a value")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: i")
}

@(test)
body_gate_range_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfor i in 0..<3 {\n_ = i\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_gate_range_badvar_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfor i in 0..<badvar {\n_ = i\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: badvar")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: i")
}

@(test)
body_gate_range_arity_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfor a, b, c in 0..<3 {\n_, _, _ = a, b, c\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Expected a maximum of 2 identifiers, got 3")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: c")
}

@(test)
body_gate_slice_both_bounds_report :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nf :: proc(s: string) {\n_ = s[two(1):two(2)]\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "2-valued expression found where single value expected")
	testing.expect_value(t, c.messages[1].code, "SEM015")
	testing.expect_value(t, c.messages[1].message, "2-valued expression found where single value expected")
}

@(test)
body_gate_slice_zero_continues_order :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nf :: proc(s: string) {\n_ = s[2:two(1)]\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	// Order matches `odin check -file -json-errors` on this source:
	// the call-arity finding at `two(1)` comes first and the order
	// finding points at the closing bracket.
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "2-valued expression found where single value expected")
	testing.expect_value(t, c.messages[0].primary.start, u64(98))
	testing.expect_value(t, c.messages[0].primary.end, u64(104))
	testing.expect_value(t, c.messages[1].code, "SEM012")
	testing.expect_value(t, c.messages[1].message, "Invalid slice indices: [2 > 0]")
	testing.expect_value(t, c.messages[1].primary.start, u64(104))
	testing.expect_value(t, c.messages[1].primary.end, u64(104))
}

@(test)
body_gate_slice_poisoned_abandons :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nf :: proc(s: string) {\n_ = s[two(1):badvar]\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "2-valued expression found where single value expected")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: badvar")
}

@(test)
body_gate_index_base_stops :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nnores :: proc(x: int) {\n}\nmain :: proc() {\n_ = nores(1)[two(2)]\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "'nores(1)' call does not return a value and cannot be used as a value")
}

@(test)
body_gate_range_poisoned_stops :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nmain :: proc() {\nfor i in badvar..<two(1) {\n_ = i\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: badvar")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: i")
}

@(test)
body_expand_void_reports_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nnores :: proc(x: int) {\n}\nmain :: proc() {\n_ = nores(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "'nores(1)' call does not return a value and cannot be used as a value")
}
