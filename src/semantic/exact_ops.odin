package semantic

import big "core:math/big"
import "core:mem"

@(private="package")
Exact_Unary :: enum {
	Plus,
	Negate,
	Complement,
	Not,
}

@(private="package")
Exact_Binary :: enum {
	Add,
	Sub,
	Mul,
	Div,
	Rem,
	Modulo,
	And,
	Or,
	Xor,
	And_Not,
	Shl,
	Shr,
	Logical_And,
	Logical_Or,
}

@(private="package")
Exact_Zero_Policy :: enum {
	Trap,
	Zero,
	Self,
	All_Bits,
}

@(private="package")
Exact_Integer_Options :: struct {
	size_bytes: u16,
	signed: bool,
	zero_policy: Exact_Zero_Policy,
}

@(private="package", require_results)
exact_unary :: proc(op: Exact_Unary, value: Exact_Value, options: Exact_Integer_Options, out: []u8, scratch: mem.Allocator) -> (Exact_Value, Error) {
	if value.kind == .Invalid {return value, .None}
	if op == .Not {
		if value.kind != .Bool {return {}, .Invalid_Value}
		return Exact_Value{kind = .Bool, boolean = !value.boolean}, .None
	}
	if value.kind == .Complex || value.kind == .Quaternion {
		return exact_complex_unary(op, value, options, out, scratch)
	}
	if value.kind != .Integer && value.kind != .Rational && value.kind != .Float {return {}, .Invalid_Value}
	if op == .Plus {return value, .None}
	scalar := value.components[0]
	if op == .Negate {
		if scalar.kind == .Float {
			scalar.float = -scalar.float
		} else {
			text, error := const_neg(scalar.text, out, scratch)
			if error != .None {return {}, error}
			scalar.text = text
		}
	} else if op == .Complement && scalar.kind == .Integer && options.size_bytes > 0 && options.size_bytes <= 16 {
		text, error := const_complement(scalar.text, options.signed, options.size_bytes * 8, out, scratch)
		if error != .None {return {}, error}
		scalar.text = text
	} else {
		return {}, .Invalid_Value
	}
	return Exact_Value{kind = scalar.kind, components = {scalar, {}, {}, {}}}, .None
}

@(private="package", require_results)
exact_binary :: proc(op: Exact_Binary, left, right: Exact_Value, options: Exact_Integer_Options, out: []u8, scratch: mem.Allocator) -> (Exact_Value, Error) {
	if left.kind == .Invalid || right.kind == .Invalid {return {}, .None}
	if left.kind == .Bool && right.kind == .Bool {
		result: bool
		#partial switch op {
		case .Logical_And, .And: result = left.boolean && right.boolean
		case .Logical_Or, .Or: result = left.boolean || right.boolean
		case .Xor: result = left.boolean != right.boolean
		case .And_Not: result = left.boolean && !right.boolean
		case: return {}, .Invalid_Value
		}
		return Exact_Value{kind = .Bool, boolean = result}, .None
	}
	if left.kind == .String && right.kind == .String && op == .Add {
		if len(left.string_value) > len(out) || len(right.string_value) > len(out) - len(left.string_value) {
			return {}, .Too_Small
		}
		copy(out, transmute([]u8)left.string_value)
		copy(out[len(left.string_value):], transmute([]u8)right.string_value)
		return Exact_Value{kind = .String, string_value = string(out[:len(left.string_value) + len(right.string_value)])}, .None
	}
	if left.kind == .String16 && right.kind == .String16 && op == .Add {
		return exact_string16_concat(left, right, out)
	}
	if left.kind == .Complex || left.kind == .Quaternion || right.kind == .Complex || right.kind == .Quaternion {
		return exact_complex_binary(op, left, right, options, out, scratch)
	}
	if (left.kind != .Integer && left.kind != .Rational && left.kind != .Float) ||
	   (right.kind != .Integer && right.kind != .Rational && right.kind != .Float) {
		return {}, .Invalid_Value
	}
	scalar, error := exact_scalar_binary(op, left.components[0], right.components[0], options, out, scratch)
	if error != .None {return {}, error}
	return Exact_Value{kind = scalar.kind, components = {scalar, {}, {}, {}}}, .None
}

@(private="package", require_results)
exact_scalar_binary :: proc(op: Exact_Binary, left, right: Exact_Scalar, options: Exact_Integer_Options, out: []u8, scratch: mem.Allocator) -> (Exact_Scalar, Error) {
	if left.kind == .Invalid || right.kind == .Invalid {return {}, .None}
	if op == .Div || op == .Rem || op == .Modulo {
		zero, error := exact_scalar_compare(.Equal, right, Exact_Scalar{kind = .Integer, text = "0"}, scratch)
		if error != .None {return {}, error}
		if zero {
			if left.kind == .Integer && right.kind == .Integer && options.zero_policy != .Trap {
				switch options.zero_policy {
				case .Zero:
					if op == .Div {return Exact_Scalar{kind = .Integer, text = "0"}, .None}
					return left, .None
				case .Self:
					if op == .Div {return left, .None}
					return Exact_Scalar{kind = .Integer, text = "0"}, .None
				case .All_Bits:
					if op != .Div {return left, .None}
					if options.size_bytes == 0 {return Exact_Scalar{kind = .Integer, text = "-1"}, .None}
					if options.size_bytes > 16 {return {}, .Invalid_Value}
					text, complement_error := const_complement("0", options.signed, options.size_bytes * 8, out, scratch)
					if complement_error != .None {return {}, complement_error}
					return Exact_Scalar{kind = .Integer, text = text}, .None
				case .Trap:
				}
			}
			return {}, .Division_By_Zero
		}
	}
	if left.kind == .Float || right.kind == .Float {
		a, a_error := exact_scalar_float(left, scratch)
		if a_error != .None {return {}, a_error}
		b, b_error := exact_scalar_float(right, scratch)
		if b_error != .None {return {}, b_error}
		result: f64
		#partial switch op {
		case .Add: result = a + b
		case .Sub: result = a - b
		case .Mul: result = a * b
		case .Div: result = a / b
		case: return {}, .Invalid_Value
		}
		return Exact_Scalar{kind = .Float, float = result}, .None
	}
	if (left.kind != .Integer && left.kind != .Rational) || (right.kind != .Integer && right.kind != .Rational) {
		return {}, .Invalid_Value
	}
	if op != .Add && op != .Sub && op != .Mul && op != .Div &&
	   (left.kind != .Integer || right.kind != .Integer) {
		return {}, .Invalid_Value
	}
	if op == .Shl || op == .Shr {
		if left.kind != .Integer || right.kind != .Integer {return {}, .Invalid_Value}
		order, error := const_cmp(right.text, "0", scratch)
		if error != .None {return {}, error}
		if order < 0 {return {}, .Negative_Shift}
		order, error = const_cmp(right.text, "1024", scratch)
		if error != .None {return {}, error}
		if order > 0 {return {}, .Overflow}
	}
	text: string
	error: Error
	#partial switch op {
	case .Add: text, error = const_add(left.text, right.text, out, scratch)
	case .Sub: text, error = const_sub(left.text, right.text, out, scratch)
	case .Mul: text, error = const_mul(left.text, right.text, out, scratch)
	case .Div:
		if left.kind == .Integer && right.kind == .Integer {
			text, error = const_quo(left.text, right.text, out, scratch)
		} else {
			text, error = const_div(left.text, right.text, out, scratch)
		}
	case .Rem: text, error = const_rem(left.text, right.text, out, scratch)
	case .Modulo: text, error = const_mod(left.text, right.text, out, scratch)
	case .And: text, error = const_bit_and(left.text, right.text, out, scratch)
	case .Or: text, error = const_bit_or(left.text, right.text, out, scratch)
	case .Xor: text, error = const_bit_xor(left.text, right.text, out, scratch)
	case .And_Not: text, error = const_bit_and_not(left.text, right.text, out, scratch)
	case .Shl: text, error = const_shl(left.text, right.text, out, scratch)
	case .Shr: text, error = const_shr(left.text, right.text, out, scratch)
	case: return {}, .Invalid_Value
	}
	if error != .None {return {}, error}
	kind := Exact_Kind.Integer
	if left.kind == .Rational || right.kind == .Rational {kind = .Rational}
	result := Exact_Scalar{kind = kind, text = text}
	if kind == .Rational && len(text) >= 19728 {
		large, large_error := exact_rational_too_large(text, scratch)
		if large_error != .None {return {}, large_error}
		if large {
			rounded, round_error := exact_scalar_float(result, scratch)
			if round_error != .None {return {}, round_error}
			return Exact_Scalar{kind = .Float, float = rounded}, .None
		}
	}
	return result, .None
}

@(private="package", require_results)
exact_rational_too_large :: proc(text: string, scratch: mem.Allocator) -> (bool, Error) {
	context.allocator = scratch
	numerator, denominator, parse_error := parse_rational(text, scratch)
	if parse_error != .None {return false, parse_error}
	defer big.int_destroy(&numerator)
	defer big.int_destroy(&denominator)
	absolute: big.Int
	defer big.int_destroy(&absolute)
	if abs_error := map_big_error(big.int_abs(&absolute, &numerator, scratch)); abs_error != .None {return false, abs_error}
	zero, zero_error := big.int_is_zero(&absolute, scratch)
	if error := map_big_error(zero_error); error != .None {return false, error}
	if !zero {
		bits, bits_error := big.int_log(&absolute, 2, scratch)
		if error := map_big_error(bits_error); error != .None {return false, error}
		if bits >= 65536 {return true, .None}
	}
	bits, bits_error := big.int_log(&denominator, 2, scratch)
	if error := map_big_error(bits_error); error != .None {return false, error}
	return bits >= 65536, .None
}
