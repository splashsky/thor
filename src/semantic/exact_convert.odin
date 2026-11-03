package semantic

import big "core:math/big"
import "core:mem"

@(private="package")
Exact_Type_Kind :: enum {
	Int,
	Uint,
	Float,
	Complex,
	Quaternion,
	Bool,
	String,
	String16,
	Rune,
}

@(private="package")
Exact_Endian :: enum {
	Little,
	Big,
}

@(private="package")
Exact_Type :: struct {
	kind: Exact_Type_Kind,
	size_bytes: u16,
	signed: bool,
	endian: Exact_Endian,
}

@(private="package", require_results)
exact_convert :: proc(value: Exact_Value, destination: Exact_Type, out: []u8, scratch: mem.Allocator) -> (Exact_Value, Error) {
	if value.kind == .Invalid {return value, .None}
	switch destination.kind {
	case .Bool:
		if value.kind == .Bool {return value, .None}
		return {}, .Invalid_Value
	case .String:
		if value.kind == .String {return value, .None}
		return {}, .Invalid_Value
	case .String16:
		if value.kind == .String16 {return value, .None}
		return exact_string_to_string16(value, out)
	case .Int, .Uint, .Rune:
		if destination.size_bytes != 1 && destination.size_bytes != 2 &&
		   destination.size_bytes != 4 && destination.size_bytes != 8 && destination.size_bytes != 16 {
			return {}, .Invalid_Kind
		}
		if destination.kind == .Rune && (destination.size_bytes != 4 || !destination.signed) ||
		   destination.kind == .Uint && destination.signed ||
		   destination.kind == .Int && !destination.signed {
			return {}, .Invalid_Kind
		}
		return exact_convert_integer(value, destination, out, scratch)
	case .Float:
		if destination.size_bytes != 2 && destination.size_bytes != 4 && destination.size_bytes != 8 {return {}, .Invalid_Kind}
		if value.kind != .Integer && value.kind != .Rational && value.kind != .Float {return {}, .Invalid_Value}
		component, error := exact_round_float(value.components[0], destination.size_bytes, false, scratch)
		if error != .None {return {}, error}
		return Exact_Value{kind = .Float, components = {component, {}, {}, {}}}, .None
	case .Complex, .Quaternion:
		return exact_convert_complex(value, destination, scratch)
	}
	return {}, .Invalid_Kind
}

@(private="package", require_results)
exact_convert_integer :: proc(value: Exact_Value, destination: Exact_Type, out: []u8, scratch: mem.Allocator) -> (Exact_Value, Error) {
	context.allocator = scratch
	text: string
	#partial switch value.kind {
	case .Bool:
		text = "1" if value.boolean else "0"
	case .Integer, .Rational:
		text = value.components[0].text
	case .Float:
		number := value.components[0].float
		if !(number >= -9223372036854775808.0 && number < 9223372036854775808.0) {return {}, .Truncates}
		integer := i64(number)
		if f64(integer) != number {return {}, .Truncates}
		digits: [32]u8
		if integer < 0 {
			digits[0] = '-'
			magnitude := u64(-(integer + 1)) + 1
			rendered := render_u64(magnitude, digits[1:])
			text = string(digits[:1 + len(rendered)])
		} else {
			text = render_u64(u64(integer), digits[:])
		}
		return exact_check_integer_text(text, destination, out, scratch)
	case:
		return {}, .Invalid_Value
	}
	return exact_check_integer_text(text, destination, out, scratch)
}

@(private="package", require_results)
exact_check_integer_text :: proc(text: string, destination: Exact_Type, out: []u8, scratch: mem.Allocator) -> (Exact_Value, Error) {
	context.allocator = scratch
	whole, whole_error := const_whole_value(text, scratch)
	if whole_error != .None {return {}, whole_error}
	defer big.int_destroy(&whole)
	bits := destination.size_bytes * 8
	limit, limit_error := width_limit(destination.signed, bits, scratch)
	if limit_error != .None {return {}, limit_error}
	defer big.int_destroy(&limit)
	fits, fits_error := in_integer_range(&whole, destination.signed, bits, &limit, scratch)
	if fits_error != .None {return {}, fits_error}
	if !fits {return {}, .Overflow}
	result, result_error := emit_int(&whole, out, scratch)
	if result_error != .None {return {}, result_error}
	scalar := Exact_Scalar{kind = .Integer, text = result}
	return Exact_Value{kind = .Integer, components = {scalar, {}, {}, {}}}, .None
}

@(private="package", require_results)
exact_round_float :: proc(value: Exact_Scalar, bytes: u16, component: bool, scratch: mem.Allocator) -> (Exact_Scalar, Error) {
	if value.kind == .Invalid && component {return value, .None}
	if value.kind != .Integer && value.kind != .Rational && value.kind != .Float {return {}, .Invalid_Value}
	if component && value.kind == .Float {return value, .None}
	if value.kind == .Rational || component && value.kind == .Integer {
		bits, error := const_to_float(value.text, bytes * 8, scratch)
		if error != .None {return {}, error}
		if bits == 0 && len(value.text) > 0 && value.text[0] == '-' {bits = u64(1) << uint(bytes * 8 - 1)}
		return Exact_Scalar{kind = .Float, float = exact_bit_float(bytes * 8, bits)}, .None
	}
	number, error := exact_scalar_float(value, scratch)
	if error != .None {return {}, error}
	if bytes == 2 || bytes == 4 {number = f64(f32(number))}
	if value.kind == .Integer {
		bits := transmute(u64)number
		if bits & 0x7ff0000000000000 == 0x7ff0000000000000 {return {}, .Overflow}
		if bytes == 2 && (number >= 65520 || number <= -65520) {return {}, .Overflow}
	}
	return Exact_Scalar{kind = .Float, float = number}, .None
}

@(private="package", require_results)
exact_convert_complex :: proc(value: Exact_Value, destination: Exact_Type, scratch: mem.Allocator) -> (Exact_Value, Error) {
	kind := Exact_Kind.Complex
	count, element_bytes := 2, destination.size_bytes / 2
	if destination.kind == .Quaternion {
		kind, count, element_bytes = .Quaternion, 4, destination.size_bytes / 4
	}
	if destination.size_bytes != u16(count) * element_bytes ||
	   element_bytes != 2 && element_bytes != 4 && element_bytes != 8 {
		return {}, .Invalid_Kind
	}
	if kind == .Complex && value.kind == .Quaternion {return {}, .Invalid_Value}
	parts, error := exact_components(value)
	if error != .None {return {}, error}
	if parts[0].kind == .Invalid || parts[1].kind == .Invalid {return {}, .Invalid_Value}
	for i in 0..<count {
		rounded, round_error := exact_round_float(parts[i], element_bytes, true, scratch)
		if round_error != .None {return {}, round_error}
		parts[i] = rounded
	}
	return Exact_Value{kind = kind, components = parts}, .None
}
