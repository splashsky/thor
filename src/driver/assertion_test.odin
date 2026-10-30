package driver

import "core:testing"

// Type assertions: `v.(T)` answers the asserted type with a
// boolean second result for multi-value positions, while `v.?`
// answers the single variant directly. Base findings locate at
// the base expression. Offsets below count the shared
// `package main` + `main` prologue unless noted.

@(test)
assert_typed_union_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union{int, string}\nmain :: proc() {\nu: U = 7\nx := u.(int)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
assert_typed_any_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nv: any\nv = 1\nx := v.(f32)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
assert_typed_variant_mismatch :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union{int, string}\nmain :: proc() {\nu: U = 7\nx := u.(f32)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM036")
	testing.expect_value(t, c.messages[0].message, "Cannot type assert 'u' to 'f32' as it is not a variant of that union")
	testing.expect_value(t, c.messages[0].primary.start, u64(68))
	testing.expect_value(t, c.messages[0].primary.end, u64(69))
}

@(test)
assert_nonunion_base_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ni := 5\nx := i.(int)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM036")
	testing.expect_value(t, c.messages[0].message, "Type assertions can only operate on unions and 'any', got int")
	testing.expect_value(t, c.messages[0].primary.start, u64(42))
	testing.expect_value(t, c.messages[0].primary.end, u64(43))
}

@(test)
assert_matrix_base_reports_domain :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := matrix[2, 2]f32{1, 2, 3, 4}\nx := m.(int)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM036")
	testing.expect_value(t, c.messages[0].message, "Type assertions can only operate on unions and 'any', got matrix[2, 2]f32")
	testing.expect_value(t, c.messages[0].primary.start, u64(68))
	testing.expect_value(t, c.messages[0].primary.end, u64(69))
}

@(test)
assert_inferred_single_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union{int}\nmain :: proc() {\nu: U = 1\nx := u.?\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
assert_inferred_multi_reports_count :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union{int, string}\nmain :: proc() {\nu: U = 7\nx := u.?\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM036")
	testing.expect_value(t, c.messages[0].message, "Type assertions with .? can only operate on unions with 1 variant, got 2")
	testing.expect_value(t, c.messages[0].primary.start, u64(68))
	testing.expect_value(t, c.messages[0].primary.end, u64(69))
}

@(test)
assert_inferred_nonunion_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ni := 5\nx := i.?\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM036")
	testing.expect_value(t, c.messages[0].message, "Type assertions with .? can only operate on unions, got int")
	testing.expect_value(t, c.messages[0].primary.start, u64(42))
	testing.expect_value(t, c.messages[0].primary.end, u64(43))
}

@(test)
assert_constant_base_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := (5).(int)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM036")
	testing.expect_value(t, c.messages[0].message, "A type assertion cannot be applied to a constant expression: '(5)'")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(38))
}

@(test)
assert_nil_base_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := nil.(int)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM036")
	testing.expect_value(t, c.messages[0].message, "A type assertion cannot be applied to an untyped expression: 'nil'")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(38))
}

@(test)
assert_type_base_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := int.(int)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM036")
	testing.expect_value(t, c.messages[0].message, "'int' is not an expression but a type")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(38))
}

@(test)
assert_undeclared_type_reports_both :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union{int, string}\nmain :: proc() {\nu: U = 7\nx := u.(nosuch)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM036")
	testing.expect_value(t, c.messages[0].message, "Cannot type assert 'u' to 'invalid type' as it is not a variant of that union")
	testing.expect_value(t, c.messages[0].primary.start, u64(68))
	testing.expect_value(t, c.messages[0].primary.end, u64(69))
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: nosuch")
	testing.expect_value(t, c.messages[1].primary.start, u64(71))
	testing.expect_value(t, c.messages[1].primary.end, u64(77))
}

@(test)
assert_literal_type_reports_both :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union{int, string}\nmain :: proc() {\nu: U = 7\nx := u.(5)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM036")
	testing.expect_value(t, c.messages[0].message, "Cannot type assert 'u' to 'invalid type' as it is not a variant of that union")
	testing.expect_value(t, c.messages[0].primary.start, u64(68))
	testing.expect_value(t, c.messages[0].primary.end, u64(69))
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "'5' is not a type")
	testing.expect_value(t, c.messages[1].primary.start, u64(71))
	testing.expect_value(t, c.messages[1].primary.end, u64(72))
}

@(test)
assert_value_type_reports_used_as_type :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx := 5\nU :: union{int, string}\nmain :: proc() {\nu: U = 7\ny := u.(x)\n_, _ = u, y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM036")
	testing.expect_value(t, c.messages[0].message, "Cannot type assert 'u' to 'invalid type' as it is not a variant of that union")
	testing.expect_value(t, c.messages[0].primary.start, u64(75))
	testing.expect_value(t, c.messages[0].primary.end, u64(76))
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "'x' used as a type when not a type")
	testing.expect_value(t, c.messages[1].primary.start, u64(78))
	testing.expect_value(t, c.messages[1].primary.end, u64(79))
}

@(test)
assert_two_value_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union{int, string}\nmain :: proc() {\nu: U = 7\nx, ok := u.(int)\n_, _ = x, ok\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
assert_two_value_failure_counts_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union{int}\nmain :: proc() {\nu: U = 1\nx, ok := u.(string)\n_, _ = x, ok\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Assignment count mismatch '2' = '1'")
	testing.expect_value(t, c.messages[1].code, "SEM036")
	testing.expect_value(t, c.messages[1].message, "Cannot type assert 'u' to 'string' as it is not a variant of that union")
}

@(test)
assert_pointer_base_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union{int, string}\nmain :: proc() {\nu: U = 7\npu := &u\nx := pu.(int)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
assert_distinct_union_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union{int, string}\nD :: distinct U\nmain :: proc() {\nd: D\nx := d.(int)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
assert_call_argument_converts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union{int, string}\ntake :: proc(x: int) {}\nmain :: proc() {\nu: U = 7\ntake(u.(int))\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
assert_single_target_takes_value :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union{int, string}\nmain :: proc() {\nu: U = 7\nx := 0\nx = u.(int)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
comparison_bare_literal_elaborates :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: [3]int = {1, 2, 3}\nb := x == {1, 2, 3}\n_ = b\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
comparison_untyped_bare_keeps_missing_type :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nb := 1 == {1}\n_ = b\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Missing type in compound literal")
}
