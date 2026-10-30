package driver

import "core:testing"

// Matrix indexing, slicing, and operators: bounds locate at the
// bound expression, shape and domain findings at the operator or
// whole binary per the reference. Offsets below count the shared
// `package main` + `main` prologue unless noted.

@(test)
matrix_double_index_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := matrix[2, 2]f32{1, 2, 3, 4}\nx := m[0, 1]\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_double_index_row_oob_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := matrix[2, 2]f32{1, 2, 3, 4}\nx := m[9, 0]\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '9' is out of bounds range 0..<2, got 9")
	testing.expect_value(t, c.messages[0].primary.start, u64(70))
	testing.expect_value(t, c.messages[0].primary.end, u64(71))
}

@(test)
matrix_double_index_negative_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := matrix[2, 2]f32{1, 2, 3, 4}\nx := m[-1, 0]\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '-1' cannot be a negative value, got -1")
	testing.expect_value(t, c.messages[0].primary.start, u64(70))
	testing.expect_value(t, c.messages[0].primary.end, u64(72))
}

@(test)
matrix_double_index_col_oob_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := matrix[2, 2]f32{1, 2, 3, 4}\nx := m[0, 9]\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '9' is out of bounds range 0..<2, got 9")
	testing.expect_value(t, c.messages[0].primary.start, u64(73))
	testing.expect_value(t, c.messages[0].primary.end, u64(74))
}

@(test)
matrix_single_index_answers_row :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := matrix[2, 2]f32{1, 2, 3, 4}\nr: [2]f32 = m[1]\n_ = r\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_single_index_oob_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := matrix[2, 2]f32{1, 2, 3, 4}\nr := m[9]\n_ = r\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '9' is out of bounds range 0..<2, got 9")
	testing.expect_value(t, c.messages[0].primary.start, u64(70))
	testing.expect_value(t, c.messages[0].primary.end, u64(71))
}

@(test)
matrix_index_assigns_and_addresses :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := matrix[2, 2]f32{1, 2, 3, 4}\nm[0, 0] = 9\np := &m[0, 1]\n_, _ = m, p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_slice_reports_domain :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := matrix[2, 2]f32{1, 2, 3, 4}\ns := m[0:1]\n_ = s\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Cannot slice 'm' of type 'matrix[2, 2]f32'")
	testing.expect_value(t, c.messages[0].primary.start, u64(68))
	testing.expect_value(t, c.messages[0].primary.end, u64(69))
}

@(test)
matrix_add_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]f32{1, 2, 3, 4}\nb := matrix[2, 2]f32{5, 6, 7, 8}\nc := a + b\n_ = c\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_add_mismatch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]f32{1, 2, 3, 4}\nb := matrix[2, 3]f32{1, 2, 3, 4, 5, 6}\nc := a + b\n_ = c\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary matrix expression 'a' for operator '+' : 'matrix[2, 2]f32' vs 'matrix[2, 3]f32'")
	testing.expect_value(t, c.messages[0].primary.start, u64(109))
	testing.expect_value(t, c.messages[0].primary.end, u64(109))
}

@(test)
matrix_scalar_broadcast_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]f32{1, 2, 3, 4}\nc := a + 1\nd := 2 * a\n_, _ = c, d\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_div_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]f32{1, 2, 3, 4}\nb := matrix[2, 2]f32{5, 6, 7, 8}\nc := a / b\n_ = c\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Operator '/' is not allowed with matrix types")
	testing.expect_value(t, c.messages[0].primary.start, u64(103))
	testing.expect_value(t, c.messages[0].primary.end, u64(103))
}

@(test)
matrix_mod_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]i32{1, 2, 3, 4}\nb := matrix[2, 2]i32{5, 6, 7, 8}\nc := a % b\n_ = c\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Operator '%' is not allowed with matrix types")
	testing.expect_value(t, c.messages[0].primary.start, u64(103))
	testing.expect_value(t, c.messages[0].primary.end, u64(103))
}

@(test)
matrix_mul_inner_dims_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 3]f32{1, 2, 3, 4, 5, 6}\nb := matrix[3, 2]f32{1, 2, 3, 4, 5, 6}\nc := a * b\n_ = c\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_bitwise_int_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]i32{1, 2, 3, 4}\nb := matrix[2, 2]i32{5, 6, 7, 8}\nc := a & b\nd := a & 1\n_, _ = c, d\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_bitwise_float_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]f32{1, 2, 3, 4}\nb := matrix[2, 2]f32{5, 6, 7, 8}\nc := a & b\n_ = c\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(103))
	testing.expect_value(t, c.messages[0].primary.end, u64(103))
}

@(test)
matrix_compare_mismatch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]f32{1, 2, 3, 4}\nb := matrix[2, 3]f32{1, 2, 3, 4, 5, 6}\nok := a == b\n_ = ok\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Mismatched types 'matrix[2, 2]f32' and 'matrix[2, 3]f32'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(108))
	testing.expect_value(t, c.messages[0].primary.end, u64(114))
}

@(test)
matrix_ordered_compare_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]f32{1, 2, 3, 4}\nb := matrix[2, 2]f32{1, 2, 3, 4}\nok := a < b\n_ = ok\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types 'matrix[2, 2]f32' and 'matrix[2, 2]f32'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(102))
	testing.expect_value(t, c.messages[0].primary.end, u64(107))
}

@(test)
matrix_unary_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]f32{1, 2, 3, 4}\nb := -a\nc := +a\n_, _ = b, c\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_complement_int_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]i32{1, 2, 3, 4}\nb := ~a\n_ = b\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_for_iteration_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := matrix[2, 2]f32{1, 2, 3, 4}\nfor v in m {\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Cannot iterate over 'm' of type 'matrix[2, 2]f32'")
	testing.expect_value(t, c.messages[0].primary.start, u64(72))
	testing.expect_value(t, c.messages[0].primary.end, u64(73))
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: v")
	testing.expect_value(t, c.messages[1].primary.start, u64(80))
	testing.expect_value(t, c.messages[1].primary.end, u64(81))
}

@(test)
matrix_len_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := matrix[2, 2]f32{1, 2, 3, 4}\nn := len(m)\n_ = n\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
}

@(test)
matrix_compound_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]f32{1, 2, 3, 4}\nb := matrix[2, 2]f32{5, 6, 7, 8}\na += b\na -= b\na *= b\na += 1\ni := matrix[2, 2]i32{1, 2, 3, 4}\nj := matrix[2, 2]i32{5, 6, 7, 8}\ni &= j\n_, _ = a, i\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_compound_mismatch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]f32{1, 2, 3, 4}\nb := matrix[2, 3]f32{1, 2, 3, 4, 5, 6}\na += b\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary matrix expression 'a' for operator '+=' : 'matrix[2, 2]f32' vs 'matrix[2, 3]f32'")
	testing.expect_value(t, c.messages[0].primary.start, u64(104))
	testing.expect_value(t, c.messages[0].primary.end, u64(104))
}

@(test)
matrix_compound_div_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]f32{1, 2, 3, 4}\nb := matrix[2, 2]f32{5, 6, 7, 8}\na /= b\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Operator '/=' is not allowed with matrix types")
}

@(test)
matrix_compound_bitwise_float_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := matrix[2, 2]f32{1, 2, 3, 4}\nb := matrix[2, 2]f32{5, 6, 7, 8}\na &= b\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Operator '&=' is only allowed with integers, booleans, or bit sets")
}

@(test)
matrix_distinct_shapes_check_structurally :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nM :: distinct matrix[2, 2]f32\nN :: distinct matrix[2, 3]f32\nmain :: proc() {\na, b: M\nc: N\nx := a + c\ny := a[0, 1]\n_, _ = x, y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary matrix expression 'a' for operator '+' : 'M' vs 'N'")
}
