package semantic

import big "core:math/big"
import "core:mem"

import "../literal"

// Exact values are package-private checker values. Numeric text borrows the
// caller's output buffer; operands and output must not alias. Scratch storage
// is released before return. Invalid components in imaginary values are kept
// separately from the outer value. UTF-16 values borrow packed code units.
// Comparison borrows both values for the call.

@(private="package")
Exact_Kind :: enum {
	Invalid,
	Bool,
	String,
	String16,
	Integer,
	Rational,
	Float,
	Complex,
	Quaternion,
	Pointer,
	Typeid,
	Procedure,
	Compound,
}

@(private="package")
Exact_Scalar :: struct {
	kind: Exact_Kind,
	text: string,
	float: f64,
}

@(private="package")
Exact_Value :: struct {
	kind: Exact_Kind,
	boolean: bool,
	string_value: string,
	string16_null: bool,
	components: [4]Exact_Scalar,
	opaque: u64,
}

@(private="package")
Exact_Comparison :: enum {
	Equal,
	Not_Equal,
	Less,
	Less_Equal,
	Greater,
	Greater_Equal,
}

@(private="package")
exact_bool :: proc(value: bool) -> Exact_Value {
	return {kind = .Bool, boolean = value}
}

@(private="package")
exact_string :: proc(decoded: string) -> Exact_Value {
	return {kind = .String, string_value = decoded}
}

@(private="package", require_results)
exact_rune :: proc(decoded: rune, out: []u8) -> (Exact_Value, Error) {
	if decoded < 0 || decoded > 0x10ffff || decoded >= 0xd800 && decoded <= 0xdfff {
		return {}, .Invalid_Value
	}
	text := render_u64(u64(decoded), out)
	if len(text) == 0 {return {}, .Too_Small}
	scalar := Exact_Scalar{kind = .Integer, text = text}
	return Exact_Value{kind = .Integer, components = {scalar, {}, {}, {}}}, .None
}

@(private="package", require_results)
exact_integer_digits :: proc(base: u8, digits: []u8, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	if base != 12 {
		return const_integer_from_parts(base, digits, false, out, scratch)
	}
	if len(digits) == 0 {
		return "", .Invalid_Value
	}
	context.allocator = scratch
	value: big.Int
	defer big.int_destroy(&value)
	for digit in digits {
		if digit >= base {
			return "", .Invalid_Value
		}
		if error := map_big_error(big.int_mul_digit(&value, &value, 12, scratch)); error != .None {
			return "", error
		}
		if error := map_big_error(big.int_add_digit(&value, &value, big.DIGIT(digit), scratch)); error != .None {
			return "", error
		}
	}
	return emit_int(&value, out, scratch)
}

@(private="package", require_results)
exact_decimal_exponent_supported :: proc(number: literal.Number, has_decimal_point: bool) -> (bool, Error) {
	exponent, error := decimal_exponent(number.exponent_negative, number.exponent_digits, number.fraction_digits)
	if error == .Too_Small {return false, .None}
	if error != .None {return false, error}
	integer_form := !has_decimal_point && !number.exponent_negative
	return !(integer_form && exponent > 512 || !integer_form && (exponent > 65536 || exponent < -65536)), .None
}

@(private="package", require_results)
exact_number :: proc(number: literal.Number, has_decimal_point: bool, out: []u8, scratch: mem.Allocator) -> (Exact_Value, Error) {
	scalar: Exact_Scalar
	switch number.kind {
	case .Integer:
		text, error := exact_integer_digits(number.base, number.digits, out, scratch)
		if error != .None {return {}, error}
		scalar = {kind = .Integer, text = text}
	case .Decimal:
		supported, exponent_error := exact_decimal_exponent_supported(number, has_decimal_point)
		integer_form := !has_decimal_point && !number.exponent_negative
		if exponent_error != .None || !supported {
			if number.imaginary != .None {
				return exact_imaginary(number.imaginary, {}), .None
			}
			return {}, .Invalid_Value
		}
		text, error := const_rational_from_parts(number.digits, number.fraction_digits, number.exponent_negative, number.exponent_digits, false, out, scratch)
		if error != .None {return {}, error}
		if integer_form {
			scalar = {kind = .Integer, text = text}
		} else if text == "0" {
			scalar = {kind = .Float, float = 0}
		} else {
			scalar = {kind = .Rational, text = text}
		}
	case .Bit_Pattern:
		width, payload, error := const_bits_from_hex(number.digits)
		if error != .None {return {}, error}
		scalar = {kind = .Float, float = exact_bit_float(width, payload)}
	case .Invalid_Imaginary_Magnitude:
		if (number.imaginary != .I && number.imaginary != .J && number.imaginary != .K) ||
		   number.base != 0 || number.fraction_digits != 0 || number.exponent_negative ||
		   len(number.digits) != 0 || len(number.exponent_digits) != 0 {
			return {}, .Invalid_Value
		}
		return exact_imaginary(number.imaginary, {}), .None
	}
	if number.imaginary != .None {
		return exact_imaginary(number.imaginary, scalar), .None
	}
	return Exact_Value{kind = scalar.kind, components = {scalar, {}, {}, {}}}, .None
}

@(private="package")
exact_bit_float :: proc(width: u16, payload: u64) -> f64 {
	switch width {
	case 64:
		return transmute(f64)payload
	case 32:
		return f64(transmute(f32)u32(payload))
	case 16:
		value := u32(payload)
		sign := (value & 0x8000) << 16
		exponent := (value >> 10) & 31
		fraction := value & 1023
		if exponent == 31 {
			return f64(transmute(f32)(sign | 0x7f800000 | fraction << 13))
		}
		if exponent == 0 {
			if fraction == 0 {
				return f64(transmute(f32)sign)
			}
			e: i32 = -14
			for fraction & 1024 == 0 {
				fraction <<= 1
				e -= 1
			}
			fraction &= 1023
			bits := sign | u32(e + 127) << 23 | fraction << 13
			return f64(transmute(f32)bits)
		}
		bits := sign | (exponent + 112) << 23 | fraction << 13
		return f64(transmute(f32)bits)
	}
	return 0
}

@(private="package")
exact_imaginary :: proc(axis: literal.Imaginary_Axis, magnitude: Exact_Scalar) -> Exact_Value {
	zero := Exact_Scalar{kind = .Integer, text = "0"}
	result := Exact_Value{kind = .Quaternion, components = {zero, zero, zero, zero}}
	switch axis {
	case .I:
		result.kind = .Complex
		result.components[1] = magnitude
	case .J:
		result.components[2] = magnitude
	case .K:
		result.components[3] = magnitude
	case .None:
		return {}
	}
	return result
}

@(private="package", require_results)
exact_scalar_float :: proc(value: Exact_Scalar, scratch: mem.Allocator) -> (f64, Error) {
	if value.kind == .Float {return value.float, .None}
	if value.kind != .Integer && value.kind != .Rational {return 0, .Invalid_Value}
	bits, error := const_to_float(value.text, 64, scratch)
	if error == .Overflow {
		bits = 0x7ff0000000000000
		if len(value.text) > 0 && value.text[0] == '-' {bits |= 0x8000000000000000}
		return transmute(f64)bits, .None
	}
	if error != .None {return 0, error}
	if bits == 0 && len(value.text) > 0 && value.text[0] == '-' {bits = 0x8000000000000000}
	return transmute(f64)bits, .None
}

@(private="package", require_results)
exact_scalar_compare :: proc(op: Exact_Comparison, left, right: Exact_Scalar, scratch: mem.Allocator) -> (bool, Error) {
	if left.kind == .Invalid || right.kind == .Invalid {return false, .None}
	if left.kind == .Float || right.kind == .Float {
		a, a_error := exact_scalar_float(left, scratch)
		if a_error != .None {return false, a_error}
		b, b_error := exact_scalar_float(right, scratch)
		if b_error != .None {return false, b_error}
		switch op {
		case .Equal: return a == b, .None
		case .Not_Equal: return a != b, .None
		case .Less: return a < b, .None
		case .Less_Equal: return a <= b, .None
		case .Greater: return a > b, .None
		case .Greater_Equal: return a >= b, .None
		}
	}
	if left.kind != .Integer && left.kind != .Rational || right.kind != .Integer && right.kind != .Rational {
		return false, .Invalid_Value
	}
	order, error := const_cmp(left.text, right.text, scratch)
	if error != .None {return false, error}
	return exact_order_compare(op, order), .None
}

@(private="package")
exact_order_compare :: proc(op: Exact_Comparison, order: int) -> bool {
	switch op {
	case .Equal: return order == 0
	case .Not_Equal: return order != 0
	case .Less: return order < 0
	case .Less_Equal: return order <= 0
	case .Greater: return order > 0
	case .Greater_Equal: return order >= 0
	}
	return false
}

@(private="package", require_results)
exact_compare :: proc(op: Exact_Comparison, left, right: Exact_Value, scratch: mem.Allocator) -> (bool, Error) {
	if left.kind == .Invalid || right.kind == .Invalid {return false, .None}
	if left.kind == .Complex || left.kind == .Quaternion || right.kind == .Complex || right.kind == .Quaternion {
		if op != .Equal && op != .Not_Equal {return false, .Invalid_Value}
		zero := Exact_Scalar{kind = .Integer, text = "0"}
		a, b := left.components, right.components
		if left.kind != .Complex && left.kind != .Quaternion {a[1], a[2], a[3] = zero, zero, zero}
		if right.kind != .Complex && right.kind != .Quaternion {b[1], b[2], b[3] = zero, zero, zero}
		if left.kind == .Complex {a[2], a[3] = zero, zero}
		if right.kind == .Complex {b[2], b[3] = zero, zero}
		equal := true
		for i in 0..<4 {
			component_equal, error := exact_scalar_compare(.Equal, a[i], b[i], scratch)
			if error != .None {return false, error}
			equal = equal && component_equal
		}
		return equal if op == .Equal else !equal, .None
	}
	if left.kind == .Integer || left.kind == .Rational || left.kind == .Float {
		return exact_scalar_compare(op, left.components[0], right.components[0], scratch)
	}
	if left.kind == .Bool && right.kind == .Bool {
		if op == .Equal {return left.boolean == right.boolean, .None}
		if op == .Not_Equal {return left.boolean != right.boolean, .None}
		return false, .Invalid_Value
	}
	if left.kind == .String && right.kind == .String {
		order := 0
		for i in 0..<min(len(left.string_value), len(right.string_value)) {
			if left.string_value[i] < right.string_value[i] {order = -1; break}
			if left.string_value[i] > right.string_value[i] {order = 1; break}
		}
		if order == 0 {
			if len(left.string_value) < len(right.string_value) {order = -1}
			if len(left.string_value) > len(right.string_value) {order = 1}
		}
		return exact_order_compare(op, order), .None
	}
	if left.kind == .String16 && right.kind == .String16 {
		return exact_string16_compare(op, left, right)
	}
	if left.kind == right.kind && (left.kind == .Pointer || left.kind == .Typeid || left.kind == .Procedure) {
		if op == .Equal {return left.opaque == right.opaque, .None}
		if op == .Not_Equal {return left.opaque != right.opaque, .None}
	}
	return false, .Invalid_Value
}
