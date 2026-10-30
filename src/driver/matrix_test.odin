package driver

import "core:testing"

// Matrix type formation: dimensions evaluate with diagnostics,
// elements check their domain, and valid shapes resolve. Byte
// offsets below count the shared `package main` + `main` prologue
// (31 bytes) unless noted.

@(test)
matrix_decl_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nM :: matrix[2, 2]f32\nmain :: proc() {\nm: M\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_row_zero_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm: matrix[0, 2]f64\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM035")
	testing.expect_value(t, c.messages[0].message, "Invalid matrix row count, expected 1+ rows, got 0")
	testing.expect_value(t, c.messages[0].primary.start, u64(40))
	testing.expect_value(t, c.messages[0].primary.end, u64(41))
}

@(test)
matrix_column_zero_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm: matrix[2, 0]f64\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM035")
	testing.expect_value(t, c.messages[0].message, "Invalid matrix column count, expected 1+ columns, got 0")
	testing.expect_value(t, c.messages[0].primary.start, u64(43))
	testing.expect_value(t, c.messages[0].primary.end, u64(44))
}

@(test)
matrix_negative_reports_array_shape :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm: matrix[-1, 2]f64\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM035")
	testing.expect_value(t, c.messages[0].message, "Invalid negative array count, -1")
	testing.expect_value(t, c.messages[0].primary.start, u64(40))
	testing.expect_value(t, c.messages[0].primary.end, u64(42))
}

@(test)
matrix_variable_dim_reports_got_tail :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nn := 2\nm: matrix[n, 2]f64\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM035")
	testing.expect_value(t, c.messages[0].message, "Array count must be a constant integer, got n")
	testing.expect_value(t, c.messages[0].primary.start, u64(47))
	testing.expect_value(t, c.messages[0].primary.end, u64(48))
}

@(test)
matrix_float_dim_reports_without_tail :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm: matrix[2.5, 2]f64\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM035")
	testing.expect_value(t, c.messages[0].message, "Array count must be a constant integer")
	testing.expect_value(t, c.messages[0].primary.start, u64(40))
	testing.expect_value(t, c.messages[0].primary.end, u64(43))
}

@(test)
matrix_string_dim_reports_without_tail :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm: matrix[\"a\", 2]f64\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM035")
	testing.expect_value(t, c.messages[0].message, "Array count must be a constant integer")
	testing.expect_value(t, c.messages[0].primary.start, u64(40))
	testing.expect_value(t, c.messages[0].primary.end, u64(43))
}

@(test)
matrix_nil_dim_reports_got_nil :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm: matrix[nil, 2]f64\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM035")
	testing.expect_value(t, c.messages[0].message, "Array count must be a constant integer, got nil")
	testing.expect_value(t, c.messages[0].primary.start, u64(40))
	testing.expect_value(t, c.messages[0].primary.end, u64(43))
}

@(test)
matrix_huge_dim_reports_too_large :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm: matrix[268435456, 2]f64\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM035")
	testing.expect_value(t, c.messages[0].message, "Array count too large, 268435456")
	testing.expect_value(t, c.messages[0].primary.start, u64(40))
	testing.expect_value(t, c.messages[0].primary.end, u64(49))
}

@(test)
matrix_cell_cap_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm: matrix[10, 20]f32\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM035")
	testing.expect_value(t, c.messages[0].message, "Matrix types are limited to a maximum of 64 elements, got 10 by 20 (200 elements)")
	testing.expect_value(t, c.messages[0].primary.start, u64(33))
	testing.expect_value(t, c.messages[0].primary.end, u64(50))
}

@(test)
matrix_bool_element_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm: matrix[2, 2]bool\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM035")
	testing.expect_value(t, c.messages[0].message, "Matrix elements types are limited to integers, floats, and complex, got bool")
	testing.expect_value(t, c.messages[0].primary.start, u64(43))
	testing.expect_value(t, c.messages[0].primary.end, u64(44))
}

@(test)
matrix_pointer_element_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm: matrix[2, 2]^int\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM035")
	testing.expect_value(t, c.messages[0].message, "Matrix elements types are limited to integers, floats, and complex, got ^int")
	testing.expect_value(t, c.messages[0].primary.start, u64(43))
	testing.expect_value(t, c.messages[0].primary.end, u64(44))
}

@(test)
matrix_undeclared_dimension_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm: matrix[nosuch, 2]f64\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: nosuch")
	testing.expect_value(t, c.messages[0].primary.start, u64(40))
	testing.expect_value(t, c.messages[0].primary.end, u64(46))
}

@(test)
matrix_forward_dimension_defers :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nM :: matrix[N, 2]f32\nN :: 2\nmain :: proc() {\nm: M\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_named_constant_dimension_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nN :: 2\nM :: matrix[N, 3]f32\nmain :: proc() {\nm: M\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
matrix_folded_dimension_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nM :: matrix[1 + 2, 20]f32\nmain :: proc() {\nm: M\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
