package semantic

import "core:mem"

@(private="package")
Exact_Work :: struct {
	blocks: [64][]u8,
	count: int,
	allocator: mem.Allocator,
}

@(private="package")
exact_work_destroy :: proc(work: ^Exact_Work) {
	for block in work.blocks[:work.count] {delete(block, work.allocator)}
}

@(private="package", require_results)
exact_work_buffer :: proc(work: ^Exact_Work, a, b: Exact_Scalar) -> ([]u8, Error) {
	if work.count >= len(work.blocks) || len(a.text) > max(int) - len(b.text) - 64 {
		return nil, .Too_Large
	}
	block := make([]u8, max(64, len(a.text) + len(b.text) + 64), work.allocator)
	if block == nil {return nil, .Allocation_Failed}
	work.blocks[work.count] = block
	work.count += 1
	return block, .None
}

@(private="package", require_results)
exact_work_binary :: proc(work: ^Exact_Work, op: Exact_Binary, a, b: Exact_Scalar, options: Exact_Integer_Options) -> (Exact_Scalar, Error) {
	if a.kind == .Invalid || b.kind == .Invalid {return {}, .None}
	buffer, error := exact_work_buffer(work, a, b)
	if error != .None {return {}, error}
	return exact_scalar_binary(op, a, b, options, buffer, work.allocator)
}

@(private="package", require_results)
exact_work_negate :: proc(work: ^Exact_Work, value: Exact_Scalar) -> (Exact_Scalar, Error) {
	if value.kind == .Invalid {return value, .None}
	if value.kind == .Float {return Exact_Scalar{kind = .Float, float = -value.float}, .None}
	if value.kind != .Integer && value.kind != .Rational {return {}, .Invalid_Value}
	buffer, error := exact_work_buffer(work, value, {})
	if error != .None {return {}, error}
	text, neg_error := const_neg(value.text, buffer, work.allocator)
	if neg_error != .None {return {}, neg_error}
	return Exact_Scalar{kind = value.kind, text = text}, .None
}

@(private="package", require_results)
exact_work_ratio :: proc(work: ^Exact_Work, a, b: Exact_Scalar, options: Exact_Integer_Options) -> (Exact_Scalar, Error) {
	if a.kind == .Invalid || b.kind == .Invalid {return {}, .None}
	if a.kind == .Float || b.kind == .Float {
		x, x_error := exact_scalar_float(a, work.allocator)
		if x_error != .None {return {}, x_error}
		y, y_error := exact_scalar_float(b, work.allocator)
		if y_error != .None {return {}, y_error}
		return Exact_Scalar{kind = .Float, float = x / y}, .None
	}
	zero := Exact_Scalar{kind = .Integer, text = "0"}
	is_zero, error := exact_scalar_compare(.Equal, b, zero, work.allocator)
	if error != .None {return {}, error}
	if is_zero {
		numerator_zero, numerator_error := exact_scalar_compare(.Equal, a, zero, work.allocator)
		if numerator_error != .None {return {}, numerator_error}
		if numerator_zero {return Exact_Scalar{kind = .Rational, text = "0"}, .None}
		return {}, .Invalid_Value
	}
	numerator, denominator := a, b
	if numerator.kind == .Integer {numerator.kind = .Rational}
	if denominator.kind == .Integer {denominator.kind = .Rational}
	return exact_work_binary(work, .Div, numerator, denominator, options)
}

@(private="package", require_results)
exact_components :: proc(value: Exact_Value) -> ([4]Exact_Scalar, Error) {
	zero := Exact_Scalar{kind = .Integer, text = "0"}
	#partial switch value.kind {
	case .Integer, .Rational, .Float:
		return {value.components[0], zero, zero, zero}, .None
	case .Complex:
		return {value.components[0], value.components[1], zero, zero}, .None
	case .Quaternion:
		return value.components, .None
	case:
		return {}, .Invalid_Value
	}
}

@(private="package", require_results)
exact_copy_components :: proc(kind: Exact_Kind, parts: [4]Exact_Scalar, out: []u8) -> (Exact_Value, Error) {
	count := 2 if kind == .Complex else 4
	position := 0
	result := parts
	for i in 0..<count {
		if result[i].kind == .Integer || result[i].kind == .Rational {
			if len(result[i].text) > len(out) - position {return {}, .Too_Small}
			end := position + len(result[i].text)
			copy(out[position:end], transmute([]u8)result[i].text)
			result[i].text = string(out[position:end])
			position = end
		}
	}
	return Exact_Value{kind = kind, components = result}, .None
}

@(private="package", require_results)
exact_complex_unary :: proc(op: Exact_Unary, value: Exact_Value, options: Exact_Integer_Options, out: []u8, scratch: mem.Allocator) -> (Exact_Value, Error) {
	if op == .Plus {return value, .None}
	if op != .Negate {return {}, .Invalid_Value}
	work := Exact_Work{allocator = scratch}
	defer exact_work_destroy(&work)
	parts := value.components
	count := 2 if value.kind == .Complex else 4
	for i in 0..<count {
		negated, error := exact_work_negate(&work, parts[i])
		if error != .None {return {}, error}
		parts[i] = negated
	}
	return exact_copy_components(value.kind, parts, out)
}

@(private="package", require_results)
exact_complex_binary :: proc(op: Exact_Binary, left, right: Exact_Value, options: Exact_Integer_Options, out: []u8, scratch: mem.Allocator) -> (Exact_Value, Error) {
	if op != .Add && op != .Sub && op != .Mul && op != .Div {return {}, .Invalid_Value}
	a, a_error := exact_components(left)
	if a_error != .None {return {}, a_error}
	b, b_error := exact_components(right)
	if b_error != .None {return {}, b_error}
	kind := Exact_Kind.Complex
	count := 2
	if left.kind == .Quaternion || right.kind == .Quaternion {kind, count = .Quaternion, 4}
	work := Exact_Work{allocator = scratch}
	defer exact_work_destroy(&work)
	parts: [4]Exact_Scalar
	if op == .Add || op == .Sub {
		for i in 0..<count {
			value, error := exact_work_binary(&work, op, a[i], b[i], options)
			if error != .None {return {}, error}
			parts[i] = value
		}
		return exact_copy_components(kind, parts, out)
	}
	denominator: Exact_Scalar
	if op == .Div {
		for i in 0..<count {
			square, error := exact_work_binary(&work, .Mul, b[i], b[i], options)
			if error != .None {return {}, error}
			if i == 0 {
				denominator = square
			} else {
				sum, sum_error := exact_work_binary(&work, .Add, denominator, square, options)
				if sum_error != .None {return {}, sum_error}
				denominator = sum
			}
		}
		if kind == .Quaternion {
			for i in 1..<4 {
				negated, error := exact_work_negate(&work, b[i])
				if error != .None {return {}, error}
				b[i] = negated
			}
		}
	}
	if kind == .Complex {
		a0b0, error := exact_work_binary(&work, .Mul, a[0], b[0], options)
		if error != .None {return {}, error}
		a1b1, error_1 := exact_work_binary(&work, .Mul, a[1], b[1], options)
		if error_1 != .None {return {}, error_1}
		real_op := Exact_Binary.Sub if op == .Mul else Exact_Binary.Add
		parts[0], error = exact_work_binary(&work, real_op, a0b0, a1b1, options)
		if error != .None {return {}, error}
		a1b0, error_2 := exact_work_binary(&work, .Mul, a[1], b[0], options)
		if error_2 != .None {return {}, error_2}
		a0b1, error_3 := exact_work_binary(&work, .Mul, a[0], b[1], options)
		if error_3 != .None {return {}, error_3}
		imag_op := Exact_Binary.Add if op == .Mul else Exact_Binary.Sub
		parts[1], error = exact_work_binary(&work, imag_op, a1b0, a0b1, options)
		if error != .None {return {}, error}
	} else {
		right_indices := [4][4]u8{{0, 1, 2, 3}, {1, 0, 3, 2}, {2, 3, 0, 1}, {3, 2, 1, 0}}
		subtract := [4][4]bool{{false, true, true, true}, {false, false, false, true}, {false, true, false, false}, {false, false, true, false}}
		for i in 0..<4 {
			for j in 0..<4 {
				term, error := exact_work_binary(&work, .Mul, a[j], b[right_indices[i][j]], options)
				if error != .None {return {}, error}
				if j == 0 {
					parts[i] = term
				} else {
					operation := Exact_Binary.Sub if subtract[i][j] else Exact_Binary.Add
					sum, sum_error := exact_work_binary(&work, operation, parts[i], term, options)
					if sum_error != .None {return {}, sum_error}
					parts[i] = sum
				}
			}
		}
	}
	if op == .Div {
		for i in 0..<count {
			quotient, error := exact_work_ratio(&work, parts[i], denominator, options)
			if error != .None {return {}, error}
			parts[i] = quotient
		}
	}
	return exact_copy_components(kind, parts, out)
}
