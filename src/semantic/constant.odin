package semantic

import "../target"
import big "core:math/big"
import "core:mem"

// Exact compile-time constants over canonical text. Integers are arbitrary
// precision; rationals are normalized numerator/denominator pairs. The
// artifact stores canonical text only — `big` values live in explicit
// scratch allocators for one call and never escape — so lifetimes stay
// caller pools plus balanced scratch use. Every call overwrites its output
// buffer, so each buffer holds exactly one live result; callers needing
// several values use several buffers. `big` is a carrier, never policy:
// truncation toward zero, floored modulo, error-on-overflow conversion,
// and round-to-nearest-even floats are all decided here from reference
// probes. Canonical integers are `-?[0-9]+` without leading zeros;
// canonical rationals are `num/den` with a positive denominator, lowest
// terms above one; whole-valued decimal literals additionally record as
// `num/1` so their float domain survives recording. Producers (this file)
// emit canonical text; the artifact checks shape.

// Builds an integer from literal digit values in the given base with an
// outer sign. Digits are numeric values, never ASCII; separators never
// reach this layer. Arbitrary precision: `1 << 200` stays exact and only
// fails later at conversion, exactly as observed.
@(require_results)
const_integer_from_parts :: proc(base: u8, digits: []u8, negative: bool, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	if base != 2 && base != 8 && base != 10 && base != 16 {
		return "", .Invalid_Value
	}
	if len(digits) == 0 {
		return "", .Invalid_Value
	}
	value: big.Int
	defer big.int_destroy(&value)
	for digit in digits {
		if digit >= base {
			return "", .Invalid_Value
		}
		if error := map_big_error(big.int_mul_digit(&value, &value, big.DIGIT(base), scratch)); error != .None {
			return "", error
		}
		if error := map_big_error(big.int_add_digit(&value, &value, big.DIGIT(digit), scratch)); error != .None {
			return "", error
		}
	}
	if negative {
		negated: big.Int
		defer big.int_destroy(&negated)
		if error := map_big_error(big.int_neg(&negated, &value, scratch)); error != .None {
			return "", error
		}
		return emit_int(&negated, out, scratch)
	}
	return emit_int(&value, out, scratch)
}

// Builds the rational `±C * 10^(E - fraction_digits)` from literal digit
// values with an outer sign. Positive exponents stay integers — `1e400`
// is the integer 10^400 — and only a remaining negative power introduces
// a denominator. Normalizes through the greatest common divisor, so
// `0.1 + 0.2` is exactly `3/10` and the reference `#assert` holds.
@(require_results)
const_rational_from_parts :: proc(digits: []u8, fraction_digits: u64, exp_negative: bool, exp_digits: []u8, negative: bool, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	if len(digits) == 0 {
		return "", .Invalid_Value
	}
	for digit in digits {
		if digit > 9 {
			return "", .Invalid_Value
		}
	}
	exponent, exponent_error := decimal_exponent(exp_negative, exp_digits, fraction_digits)
	if exponent_error != .None {
		return "", exponent_error
	}
	if exponent >= 0 {
		power := u64(exponent)
		capacity := u64(len(out))
		if power > capacity || u64(len(digits)) > capacity - power ||
		   capacity - power - u64(len(digits)) < 8 {
			return "", .Too_Small
		}
		first := 0
		for first < len(digits) && digits[first] == 0 {first += 1}
		if first == len(digits) {
			out[0] = '0'
			return string(out[:1]), .None
		}
		sign := 1 if negative else 0
		coefficient := digits[first:]
		src := cast(uintptr)raw_data(coefficient)
		dst := cast(uintptr)&out[sign]
		if dst > src && dst - src < uintptr(len(coefficient)) {
			for i := len(coefficient) - 1; i >= 0; i -= 1 {
				out[sign + i] = '0' + coefficient[i]
			}
		} else {
			for digit, i in coefficient {out[sign + i] = '0' + digit}
		}
		if negative {out[0] = '-'}
		at := sign + len(coefficient)
		for _ in 0..<int(power) {
			out[at] = '0'
			at += 1
		}
		return string(out[:at]), .None
	}
	magnitude := u64(-(exponent + 1)) + 1
	capacity := u64(len(out))
	if magnitude > capacity || u64(len(digits)) > capacity - magnitude ||
	   capacity - magnitude - u64(len(digits)) < 8 {
		return "", .Too_Small
	}
	first := 0
	for first < len(digits) && digits[first] == 0 {first += 1}
	if first == len(digits) {
		out[0] = '0'
		return string(out[:1]), .None
	}
	last := len(digits)
	power := magnitude
	for power > 0 && last > first && digits[last - 1] == 0 {
		last -= 1
		power -= 1
	}
	final_digit := digits[last - 1]
	if power == 0 || final_digit % 2 != 0 && final_digit != 5 {
		sign := 1 if negative else 0
		coefficient := digits[first:last]
		src := cast(uintptr)raw_data(coefficient)
		dst := cast(uintptr)&out[sign]
		if dst > src && dst - src < uintptr(len(coefficient)) {
			for i := len(coefficient) - 1; i >= 0; i -= 1 {
				out[sign + i] = '0' + coefficient[i]
			}
		} else {
			for digit, i in coefficient {out[sign + i] = '0' + digit}
		}
		if negative {out[0] = '-'}
		at := sign + len(coefficient)
		if power != 0 {
			out[at], out[at + 1] = '/', '1'
			at += 2
			for _ in 0..<int(power) {
				out[at] = '0'
				at += 1
			}
		}
		return string(out[:at]), .None
	}
	small: u64
	small_valid := true
	for digit in digits[first:last] {
		if small > (max(u64) - u64(digit)) / 10 {
			small_valid = false
			break
		}
		small = small * 10 + u64(digit)
	}
	if small_valid {
		twos, fives: u64
		for twos < power && small % 2 == 0 {small /= 2; twos += 1}
		for fives < power && small % 5 == 0 {small /= 5; fives += 1}
		zeroes := power - max(twos, fives)
		factor := u8(5)
		difference := max(twos, fives) - min(twos, fives)
		if fives > twos {
			factor = 2
		}
		digits_reversed: [64]u8
		digits_reversed[0] = 1
		count := 1
		for _ in 0..<int(difference) {
			carry: u8
			for i in 0..<count {
				product := digits_reversed[i] * factor + carry
				digits_reversed[i], carry = product % 10, product / 10
			}
			if carry != 0 {
				digits_reversed[count] = carry
				count += 1
			}
		}
		numerator_buffer: [20]u8
		numerator := render_u64(small, numerator_buffer[:])
		at := 0
		if negative {out[at], at = '-', at + 1}
		for digit in numerator {out[at], at = u8(digit), at + 1}
		out[at], at = '/', at + 1
		for i := count - 1; i >= 0; i -= 1 {
			out[at], at = '0' + digits_reversed[i], at + 1
		}
		for _ in 0..<int(zeroes) {
			out[at], at = '0', at + 1
		}
		return string(out[:at]), .None
	}
	coefficient: big.Int
	defer big.int_destroy(&coefficient)
	for digit in digits {
		if error := map_big_error(big.int_mul_digit(&coefficient, &coefficient, 10, scratch)); error != .None {
			return "", error
		}
		if error := map_big_error(big.int_add_digit(&coefficient, &coefficient, big.DIGIT(digit), scratch)); error != .None {
			return "", error
		}
	}
	numerator: big.Int
	defer big.int_destroy(&numerator)
	denominator: big.Int
	defer big.int_destroy(&denominator)
	denominator_power, magnitude_error := decimal_power(exponent, len(digits), len(out), scratch)
	if magnitude_error != .None {
		return "", magnitude_error
	}
	defer big.int_destroy(&denominator_power)
	if error := map_big_error(big.int_copy(&numerator, &coefficient, false, scratch)); error != .None {
		return "", error
	}
	if error := map_big_error(big.int_copy(&denominator, &denominator_power, false, scratch)); error != .None {
		return "", error
	}
	if negative {
		flipped: big.Int
		defer big.int_destroy(&flipped)
		if error := map_big_error(big.int_neg(&flipped, &numerator, scratch)); error != .None {
			return "", error
		}
		return emit_rational(&flipped, &denominator, out, scratch)
	}
	return emit_rational(&numerator, &denominator, out, scratch)
}

@(private="package", require_results)
decimal_exponent :: proc(exp_negative: bool, exp_digits: []u8, fraction_digits: u64) -> (i64, Error) {
	shift: u64 = 0
	for digit in exp_digits {
		if digit > 9 {
			return 0, .Invalid_Value
		}
		if shift > (max(u64) - 9) / 10 {
			return 0, .Too_Small
		}
		shift = shift * 10 + u64(digit)
	}
	if shift > u64(max(i64)) || fraction_digits > u64(max(i64)) {
		return 0, .Too_Small
	}
	total := i64(shift)
	if exp_negative {
		total = -total
	}
	result, overflow := saturating_sub(total, i64(fraction_digits))
	if overflow {
		return 0, .Too_Small
	}
	return result, .None
}

@(private="package", require_results)
saturating_sub :: proc(a, b: i64) -> (i64, bool) {
	result := a - b
	if (b > 0 && result > a) || (b < 0 && result < a) {
		return 0, true
	}
	return result, false
}

// Computes 10^|exponent| with a size guard: the canonical result needs
// about coefficient digits plus |exponent| characters, so anything beyond
// the caller's buffer fails closed before allocating the power.
@(private="package", require_results)
decimal_power :: proc(exponent: i64, coefficient_digits: int, out_capacity: int, scratch: mem.Allocator) -> (big.Int, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	magnitude := u64(exponent) if exponent >= 0 else u64(-exponent)
	if u64(coefficient_digits) + magnitude + 8 > u64(out_capacity) {
		return {}, .Too_Small
	}
	base: big.Int
	defer big.int_destroy(&base)
	if error := map_big_error(big.int_add_digit(&base, &base, 10, scratch)); error != .None {
		return {}, error
	}
	power: big.Int
	if magnitude > u64(max(int)) {
		return {}, .Too_Small
	}
	if error := map_big_error(big.int_pow(&power, &base, int(magnitude), scratch)); error != .None {
		return {}, error
	}
	return power, .None
}

// Negates any constant.
@(require_results)
const_neg :: proc(a: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	num, den, parse_error := parse_rational(a, scratch)
	if parse_error != .None {
		return "", parse_error
	}
	defer big.int_destroy(&num)
	defer big.int_destroy(&den)
	negated: big.Int
	defer big.int_destroy(&negated)
	if error := map_big_error(big.int_neg(&negated, &num, scratch)); error != .None {
		return "", error
	}
	return emit_rational(&negated, &den, out, scratch)
}

// Adds, subtracts, and multiplies with mixed promotion: two integers stay
// integers, anything else normalizes as a rational. Division keeps the
// reference's split: quo truncates integers toward zero (so `7 / 2` is the
// integer 3), rem is the truncated remainder, and mod is the floored
// Euclidean remainder (so `-17 %% 5` is 3). Rational operands are invalid
// for quo, rem, and mod, matching `Invalid declaration value '7.5 % 2'`.
// Shifts are arithmetic and need integer operands with a fitting
// non-negative count.
@(require_results)
const_add :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	return const_rational_op(a, b, .Add, out, scratch)
}

@(require_results)
const_sub :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	return const_rational_op(a, b, .Sub, out, scratch)
}

@(require_results)
const_mul :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	return const_rational_op(a, b, .Mul, out, scratch)
}

@(require_results)
const_quo :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	return const_integer_op(a, b, .Quo, out, scratch)
}

@(require_results)
const_rem :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	return const_integer_op(a, b, .Rem, out, scratch)
}

@(require_results)
const_mod :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	return const_integer_op(a, b, .Mod, out, scratch)
}

@(require_results)
const_shl :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	return const_integer_op(a, b, .Shl, out, scratch)
}

@(require_results)
const_shr :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	return const_integer_op(a, b, .Shr, out, scratch)
}

@(private="package")
Int_Op :: enum {
	Add,
	Sub,
	Mul,
	Quo,
	Rem,
	Mod,
	Shl,
	Shr,
}

@(private="package", require_results)
const_rational_op :: proc(a, b: string, op: Int_Op, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	a_num, a_den, a_error := parse_rational(a, scratch)
	if a_error != .None {
		return "", a_error
	}
	defer big.int_destroy(&a_num)
	defer big.int_destroy(&a_den)
	b_num, b_den, b_error := parse_rational(b, scratch)
	if b_error != .None {
		return "", b_error
	}
	defer big.int_destroy(&b_num)
	defer big.int_destroy(&b_den)
	result_num: big.Int
	defer big.int_destroy(&result_num)
	result_den: big.Int
	defer big.int_destroy(&result_den)
	switch op {
	case .Add:
		if error := rational_add(&result_num, &result_den, &a_num, &a_den, &b_num, &b_den, scratch); error != .None {
			return "", error
		}
	case .Sub:
		if error := rational_sub(&result_num, &result_den, &a_num, &a_den, &b_num, &b_den, scratch); error != .None {
			return "", error
		}
	case .Mul:
		if error := rational_mul(&result_num, &result_den, &a_num, &a_den, &b_num, &b_den, scratch); error != .None {
			return "", error
		}
	case .Quo, .Rem, .Mod, .Shl, .Shr:
		return "", .Invalid_Value
	}
	return emit_rational(&result_num, &result_den, out, scratch)
}

@(private="package", require_results)
const_integer_op :: proc(a, b: string, op: Int_Op, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	a_value, a_error := parse_int(a, scratch)
	if a_error != .None {
		return "", a_error
	}
	defer big.int_destroy(&a_value)
	b_value, b_error := parse_int(b, scratch)
	if b_error != .None {
		return "", b_error
	}
	defer big.int_destroy(&b_value)
	result: big.Int
	defer big.int_destroy(&result)
	switch op {
	case .Add:
		if error := map_big_error(big.int_add(&result, &a_value, &b_value, scratch)); error != .None {
			return "", error
		}
	case .Sub:
		if error := map_big_error(big.int_sub(&result, &a_value, &b_value, scratch)); error != .None {
			return "", error
		}
	case .Mul:
		if error := map_big_error(big.int_mul(&result, &a_value, &b_value, scratch)); error != .None {
			return "", error
		}
	case .Quo:
		if error := trunc_divmod(&result, nil, &a_value, &b_value, scratch); error != .None {
			return "", error
		}
	case .Rem:
		if error := trunc_divmod(nil, &result, &a_value, &b_value, scratch); error != .None {
			return "", error
		}
	case .Mod:
		if error := floored_mod(&result, &a_value, &b_value, scratch); error != .None {
			return "", error
		}
	case .Shl, .Shr:
		if error := shifted(&result, &a_value, b, op == .Shl, len(out), scratch); error != .None {
			return "", error
		}
	}
	return emit_int(&result, out, scratch)
}

// Truncated division and remainder from any correctly rounded divmod:
// when the remainder is nonzero and disagrees in sign with the dividend,
// the quotient stepped one past truncation, so step back. Division by
// zero fails before any big call. Either slot may be nil when only one
// side is wanted.
@(private="package", require_results)
trunc_divmod :: proc(quotient, remainder, a, b: ^big.Int, scratch: mem.Allocator) -> Error {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	if zero, _ := big.int_is_zero(b, scratch); zero {
		return .Division_By_Zero
	}
	raw_quotient: big.Int
	defer big.int_destroy(&raw_quotient)
	raw_remainder: big.Int
	defer big.int_destroy(&raw_remainder)
	if error := map_big_error(big.int_divmod(&raw_quotient, &raw_remainder, a, b, scratch)); error != .None {
		return error
	}
	if zero, _ := big.int_is_zero(&raw_remainder, scratch); zero {
		return store_divmod(quotient, remainder, &raw_quotient, &raw_remainder, scratch)
	}
	rem_neg, _ := big.int_is_negative(&raw_remainder, scratch)
	num_neg, _ := big.int_is_negative(a, scratch)
	if rem_neg == num_neg {
		return store_divmod(quotient, remainder, &raw_quotient, &raw_remainder, scratch)
	}
	step: big.Int
	defer big.int_destroy(&step)
	one: big.Int
	defer big.int_destroy(&one)
	if error := map_big_error(big.int_add_digit(&one, &one, 1, scratch)); error != .None {
		return error
	}
	// Adjustment runs exactly when the true quotient is negative and not
	// exact, where every floor-style rounding lands one below truncation.
	if error := map_big_error(big.int_add(&step, &raw_quotient, &one, scratch)); error != .None {
		return error
	}
	fixed: big.Int
	defer big.int_destroy(&fixed)
	if error := map_big_error(big.int_mul(&fixed, &step, b, scratch)); error != .None {
		return error
	}
	if error := map_big_error(big.int_sub(&fixed, a, &fixed, scratch)); error != .None {
		return error
	}
	return store_divmod(quotient, remainder, &step, &fixed, scratch)
}

@(private="package", require_results)
store_divmod :: proc(quotient, remainder, q, r: ^big.Int, scratch: mem.Allocator) -> Error {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	if quotient != nil {
		if error := map_big_error(big.int_copy(quotient, q, false, scratch)); error != .None {
			return error
		}
	}
	if remainder != nil {
		if error := map_big_error(big.int_copy(remainder, r, false, scratch)); error != .None {
			return error
		}
	}
	return .None
}

// Floored modulo from the truncated remainder: when the remainder is
// nonzero and disagrees in sign with the divisor, one divisor step moves
// it across.
@(private="package", require_results)
floored_mod :: proc(result, a, b: ^big.Int, scratch: mem.Allocator) -> Error {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	quotient: big.Int
	defer big.int_destroy(&quotient)
	remainder: big.Int
	defer big.int_destroy(&remainder)
	if error := trunc_divmod(&quotient, &remainder, a, b, scratch); error != .None {
		return error
	}
	if zero, _ := big.int_is_zero(&remainder, scratch); zero {
		return map_big_error(big.int_copy(result, &remainder, false, scratch))
	}
	rem_neg, _ := big.int_is_negative(&remainder, scratch)
	div_neg, _ := big.int_is_negative(b, scratch)
	if rem_neg != div_neg {
		return map_big_error(big.int_add(result, &remainder, b, scratch))
	}
	return map_big_error(big.int_copy(result, &remainder, false, scratch))
}

// Arithmetic shifts with a fitting non-negative count. Negative counts
// fail as the reference does; counts beyond the platform int fail closed
// instead of hanging the compiler. The count parses straight from text:
// canonical shift counts are small, and bigness there is a defect, not a
// value.
@(private="package", require_results)
shifted :: proc(result, value: ^big.Int, count_text: string, left: bool, out_len: int, scratch: mem.Allocator) -> Error {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	digits := count_text
	if len(digits) == 0 {
		return .Invalid_Value
	}
	if digits[0] == '-' {
		return .Negative_Shift
	}
	bits := 0
	for i in 0..<len(digits) {
		digit := digits[i]
		if digit < '0' || digit > '9' {
			return .Invalid_Value
		}
		if bits > (max(int) - int(digit - '0')) / 10 {
			return .Invalid_Value
		}
		bits = bits * 10 + int(digit - '0')
	}
	if left {
		if error := shift_fits(value, bits, out_len, scratch); error != .None {
			return error
		}
		return map_big_error(big.int_shl(result, value, bits, scratch))
	}
	return arithmetic_shr(result, value, bits, scratch)
}

// Bounds the shifted result before allocating it: decimal digits never
// exceed a third of the bit count plus sign and slack, so anything past
// the caller's buffer fails closed here instead of exploding inside big.
@(private="package", require_results)
shift_fits :: proc(value: ^big.Int, bits: int, out_len: int, scratch: mem.Allocator) -> Error {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	length, length_error := big.count_bits(value, scratch)
	if length_error != nil {
		return map_big_error(length_error)
	}
	total := u64(length) + u64(bits)
	if total / 3 + 3 > u64(out_len) {
		return .Too_Small
	}
	return .None
}

// Arithmetic shift right with floor semantics for negatives, computed
// from the non-negative shift the library certainly gets right: shifting
// past the bit length yields zero, or negative one below zero.
@(private="package", require_results)
arithmetic_shr :: proc(result, value: ^big.Int, bits: int, scratch: mem.Allocator) -> Error {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	if negative, _ := big.int_is_negative(value, scratch); negative {
		magnitude: big.Int
		defer big.int_destroy(&magnitude)
		if error := map_big_error(big.int_neg(&magnitude, value, scratch)); error != .None {
			return error
		}
		length, length_error := big.count_bits(&magnitude, scratch)
		if length_error != nil {
			return map_big_error(length_error)
		}
		if bits >= length {
			return map_big_error(big.int_set_from_integer(result, -1, false, scratch))
		}
		// floor(-m / 2^bits) with m > 0: negate the ceiling of m / 2^bits.
		ceiling, ceiling_error := shr_ceiling(&magnitude, bits, scratch)
		if ceiling_error != .None {
			return ceiling_error
		}
		defer big.int_destroy(&ceiling)
		return map_big_error(big.int_neg(result, &ceiling, scratch))
	}
	length, length_error := big.count_bits(value, scratch)
	if length_error != nil {
		return map_big_error(length_error)
	}
	if bits >= length {
		return map_big_error(big.int_mul_digit(result, value, 0, scratch))
	}
	return map_big_error(big.int_shr(result, value, bits, scratch))
}

@(private="package", require_results)
shr_ceiling :: proc(magnitude: ^big.Int, bits: int, scratch: mem.Allocator) -> (big.Int, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	// ceiling(m / 2^bits) = floor((m + 2^bits - 1) / 2^bits).
	offset: big.Int
	defer big.int_destroy(&offset)
	one: big.Int
	defer big.int_destroy(&one)
	if error := map_big_error(big.int_add_digit(&one, &one, 1, scratch)); error != .None {
		return {}, error
	}
	if error := map_big_error(big.int_shl(&offset, &one, bits, scratch)); error != .None {
		return {}, error
	}
	if error := map_big_error(big.int_sub(&offset, &offset, &one, scratch)); error != .None {
		return {}, error
	}
	raised: big.Int
	defer big.int_destroy(&raised)
	if error := map_big_error(big.int_add(&raised, magnitude, &offset, scratch)); error != .None {
		return {}, error
	}
	ceiling: big.Int
	if error := map_big_error(big.int_shr(&ceiling, &raised, bits, scratch)); error != .None {
		return {}, error
	}
	return ceiling, .None
}

// Compares two constants exactly across kinds by cross multiplication.
// Returns -1, 0, or 1, so `0.1 + 0.2 == 0.3` holds without any float.
@(require_results)
const_cmp :: proc(a, b: string, scratch: mem.Allocator) -> (int, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	a_num, a_den, a_error := parse_rational(a, scratch)
	if a_error != .None {
		return 0, a_error
	}
	defer big.int_destroy(&a_num)
	defer big.int_destroy(&a_den)
	b_num, b_den, b_error := parse_rational(b, scratch)
	if b_error != .None {
		return 0, b_error
	}
	defer big.int_destroy(&b_num)
	defer big.int_destroy(&b_den)
	left: big.Int
	defer big.int_destroy(&left)
	right: big.Int
	defer big.int_destroy(&right)
	if error := map_big_error(big.int_mul(&left, &a_num, &b_den, scratch)); error != .None {
		return 0, error
	}
	if error := map_big_error(big.int_mul(&right, &b_num, &a_den, scratch)); error != .None {
		return 0, error
	}
	return compare_ints(&left, &right, scratch)
}

@(private="package", require_results)
compare_ints :: proc(a, b: ^big.Int, scratch: mem.Allocator) -> (int, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	difference: big.Int
	defer big.int_destroy(&difference)
	if error := map_big_error(big.int_sub(&difference, a, b, scratch)); error != .None {
		return 0, error
	}
	if zero, _ := big.int_is_zero(&difference, scratch); zero {
		return 0, .None
	}
	if negative, _ := big.int_is_negative(&difference, scratch); negative {
		return -1, .None
	}
	return 1, .None
}

// Exact rational division. Mixed integers promote, so `7.5 / 2` is `15/4`
// while integer-only quo stays truncated.
@(require_results)
const_div :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	a_num, a_den, a_error := parse_rational(a, scratch)
	if a_error != .None {
		return "", a_error
	}
	defer big.int_destroy(&a_num)
	defer big.int_destroy(&a_den)
	b_num, b_den, b_error := parse_rational(b, scratch)
	if b_error != .None {
		return "", b_error
	}
	defer big.int_destroy(&b_num)
	defer big.int_destroy(&b_den)
	if zero, _ := big.int_is_zero(&b_num, scratch); zero {
		return "", .Division_By_Zero
	}
	result_num: big.Int
	defer big.int_destroy(&result_num)
	result_den: big.Int
	defer big.int_destroy(&result_den)
	if error := map_big_error(big.int_mul(&result_num, &a_num, &b_den, scratch)); error != .None {
		return "", error
	}
	if error := map_big_error(big.int_mul(&result_den, &a_den, &b_num, scratch)); error != .None {
		return "", error
	}
	if negative, _ := big.int_is_negative(&result_den, scratch); negative {
		flipped_num: big.Int
		defer big.int_destroy(&flipped_num)
		flipped_den: big.Int
		defer big.int_destroy(&flipped_den)
		if error := map_big_error(big.int_neg(&flipped_num, &result_num, scratch)); error != .None {
			return "", error
		}
		if error := map_big_error(big.int_neg(&flipped_den, &result_den, scratch)); error != .None {
			return "", error
		}
		return emit_rational(&flipped_num, &flipped_den, out, scratch)
	}
	return emit_rational(&result_num, &result_den, out, scratch)
}

// Whether canonical text is an integer (no denominator part).
@(require_results)
const_is_integer :: proc(text: string) -> bool {
	for i in 0..<len(text) {
		if text[i] == '/' {
			return false
		}
	}
	return true
}

// Renders a value the way the reference names it in diagnostics: integers
// as digits, rationals as `{num}.0/{den}` (so 39/10 reads `39.0/10`),
// and whole-valued rationals as their numerator (so 3/1 reads `3`).
@(require_results)
const_render_truncation :: proc(text: string, out: []u8) -> (string, Error) {
	slash := -1
	for i in 0..<len(text) {
		if text[i] == '/' {
			slash = i
			break
		}
	}
	if slash < 0 {
		if len(text) > len(out) {
			return "", .Too_Small
		}
		copy(out, text)
		return string(out[:len(text)]), .None
	}
	num := text[:slash]
	den := text[slash + 1:]
	if den == "1" {
		if len(num) > len(out) {
			return "", .Too_Small
		}
		copy(out, num)
		return string(out[:len(num)]), .None
	}
	need := len(num) + 3 + len(den)
	if need > len(out) {
		return "", .Too_Small
	}
	at := 0
	copy(out[at:], num)
	at += len(num)
	copy(out[at:], ".0/")
	at += 3
	copy(out[at:], den)
	at += len(den)
	return string(out[:at]), .None
}

// Appends a unit denominator to whole canonical text (`3` becomes
// `3/1`) so whole-valued decimal literals keep their float domain
// through recording. Scratch-owned.
@(require_results)
const_unit_pair :: proc(text: string, scratch: mem.Allocator) -> (string, bool) {
	out := make([]u8, len(text) + 2, scratch)
	if out == nil {
		return "", false
	}
	copy(out, text)
	out[len(text)] = '/'
	out[len(text) + 1] = '1'
	return string(out[:len(text) + 2]), true
}

// Exact integer value of a constant text when it denotes one: integer
// texts parse directly while rational pairs divide exactly, so `4/2`
// and `20/10` answer 2. Anything with a nonzero remainder fails as
// truncation; malformed texts fail with their parse error.
@(private="package", require_results)
const_whole_value :: proc(text: string, scratch: mem.Allocator) -> (big.Int, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	if const_is_integer(text) {
		return parse_int(text, scratch)
	}
	num, den, parse_error := parse_rational(text, scratch)
	if parse_error != .None {
		return {}, parse_error
	}
	defer big.int_destroy(&num)
	defer big.int_destroy(&den)
	quo: big.Int
	rem: big.Int
	if error := trunc_divmod(&quo, &rem, &num, &den, scratch); error != .None {
		big.int_destroy(&quo)
		big.int_destroy(&rem)
		return {}, error
	}
	if zero, _ := big.int_is_zero(&rem, scratch); zero {
		big.int_destroy(&rem)
		return quo, .None
	}
	big.int_destroy(&quo)
	big.int_destroy(&rem)
	return {}, .Truncates
}

// Canonical integer digits for a whole constant value, sign included,
// rendered into the caller's buffer.
@(private="package", require_results)
const_whole_text :: proc(text: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	value, value_error := const_whole_value(text, scratch)
	if value_error != .None {
		return "", value_error
	}
	defer big.int_destroy(&value)
	return emit_int(&value, out, scratch)
}

// Constrains a canonical value to a signed or unsigned width, resolving
// machine and pointer widths against the target description. Anything outside
// the range fails as overflow — the reference never wraps or saturates —
// and fractional values fail as truncation, which the checker reports
// with the rendered value. Whole rationals constrain like integers.
// Returns the value as raw bits.
@(require_results)
const_to_integer :: proc(text: string, signed: bool, bits: u16, description: target.Description, scratch: mem.Allocator) -> (u64, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	if !const_is_integer(text) {
		whole, whole_error := const_whole_value(text, scratch)
		if whole_error != .None {
			return 0, whole_error
		}
		defer big.int_destroy(&whole)
		return const_fit_u64(&whole, signed, bits, description, scratch)
	}
	value, parse_error := parse_int(text, scratch)
	if parse_error != .None {
		return 0, parse_error
	}
	defer big.int_destroy(&value)
	return const_fit_u64(&value, signed, bits, description, scratch)
}

// Range-checks a parsed integer value against a signed or unsigned
// width and answers its raw bits, wrapping negatives into two's
// complement like the integer path always has.
@(private="package", require_results)
const_fit_u64 :: proc(value: ^big.Int, signed: bool, bits: u16, description: target.Description, scratch: mem.Allocator) -> (u64, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	width, width_error := integer_width(Type_Info{kind = .Integer, bits = bits}, description)
	if width_error != .None {return 0, width_error}
	limit, limit_error := width_limit(signed, width, scratch)
	if limit_error != .None {
		return 0, limit_error
	}
	defer big.int_destroy(&limit)
	fits, fits_error := in_integer_range(value, signed, width, &limit, scratch)
	if fits_error != .None {
		return 0, fits_error
	}
	if !fits {
		return 0, .Overflow
	}
	magnitude: big.Int
	defer big.int_destroy(&magnitude)
	if negative, _ := big.int_is_negative(value, scratch); negative {
		power: big.Int
		defer big.int_destroy(&power)
		one: big.Int
		defer big.int_destroy(&one)
		if error := map_big_error(big.int_add_digit(&one, &one, 1, scratch)); error != .None {
			return 0, error
		}
		if error := map_big_error(big.int_shl(&power, &one, int(width), scratch)); error != .None {
			return 0, error
		}
		if error := map_big_error(big.int_add(&magnitude, value, &power, scratch)); error != .None {
			return 0, error
		}
	} else if error := map_big_error(big.int_copy(&magnitude, value, false, scratch)); error != .None {
		return 0, error
	}
	return integer_bits(&magnitude, scratch)
}

@(private="package", require_results)
width_limit :: proc(signed: bool, width: u16, scratch: mem.Allocator) -> (big.Int, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	// Returns 2^(width - signed) as the exclusive upper magnitude bound:
	// unsigned values must be below 2^width, signed below 2^(width-1).
	// Width 0 is rejected by the caller.
	one: big.Int
	defer big.int_destroy(&one)
	if error := map_big_error(big.int_add_digit(&one, &one, 1, scratch)); error != .None {
		return {}, error
	}
	limit: big.Int
	shift := int(width)
	if signed {
		shift -= 1
	}
	if error := map_big_error(big.int_shl(&limit, &one, shift, scratch)); error != .None {
		return {}, error
	}
	return limit, .None
}

@(private="package", require_results)
in_integer_range :: proc(value: ^big.Int, signed: bool, width: u16, limit: ^big.Int, scratch: mem.Allocator) -> (bool, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	if negative, _ := big.int_is_negative(value, scratch); negative {
		if !signed {
			return false, .None
		}
		lower: big.Int
		defer big.int_destroy(&lower)
		if error := map_big_error(big.int_neg(&lower, limit, scratch)); error != .None {
			return false, error
		}
		at_or_above, compare_error := compare_ints(value, &lower, scratch)
		if compare_error != .None {
			return false, compare_error
		}
		return at_or_above >= 0, .None
	}
	below, compare_error := compare_ints(value, limit, scratch)
	if compare_error != .None {
		return false, compare_error
	}
	return below < 0, .None
}

// Reads a range-checked magnitude (below 2^64) digit by digit. The range
// check above guarantees no overflow here; the guard stays regardless.
@(private="package", require_results)
integer_bits :: proc(value: ^big.Int, scratch: mem.Allocator) -> (u64, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	buffer := make([]u8, 32, scratch)
	defer delete(buffer, scratch)
	text, text_error := emit_int(value, buffer, scratch)
	if text_error != .None {
		return 0, text_error
	}
	acc: u64 = 0
	for i in 0..<len(text) {
		digit := text[i]
		if digit < '0' || digit > '9' {
			return 0, .Invalid_Value
		}
		if acc > (max(u64) - u64(digit - '0')) / 10 {
			return 0, .Overflow
		}
		acc = acc * 10 + u64(digit - '0')
	}
	return acc, .None
}

// Converts an exact rational to binary floating-point bits with
// round-to-nearest-even, subnormals included. Overflow fails — the
// reference never produces infinities from constants — while underflow
// settles to zero, both observed. Widths are 16, 32, or 64.
@(require_results)
const_to_float :: proc(text: string, bits: u16, scratch: mem.Allocator) -> (u64, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	mbits: int
	bias: int
	emax: int
	switch bits {
	case 16:
		mbits, bias, emax = 11, 15, 15
	case 32:
		mbits, bias, emax = 24, 127, 127
	case 64:
		mbits, bias, emax = 53, 1023, 1023
	case:
		return 0, .Invalid_Kind
	}
	num, den, parse_error := parse_rational(text, scratch)
	if parse_error != .None {
		return 0, parse_error
	}
	defer big.int_destroy(&num)
	defer big.int_destroy(&den)
	if zero, _ := big.int_is_zero(&num, scratch); zero {
		return 0, .None
	}
	negative, _ := big.int_is_negative(&num, scratch)
	magnitude: big.Int
	defer big.int_destroy(&magnitude)
	if negative {
		if error := map_big_error(big.int_neg(&magnitude, &num, scratch)); error != .None {
			return 0, error
		}
	} else if error := map_big_error(big.int_copy(&magnitude, &num, false, scratch)); error != .None {
		return 0, error
	}
	exponent, exponent_error := binary_exponent(&magnitude, &den, scratch)
	if exponent_error != .None {
		return 0, exponent_error
	}
	if exponent > emax {
		return 0, .Overflow
	}
	emin := 1 - emax
	mantissa: u64
	if exponent >= emin {
		rounded, overflow, round_error := round_mantissa(&magnitude, &den, exponent, mbits, scratch)
		if round_error != .None {
			return 0, round_error
		}
		if overflow {
			exponent += 1
			if exponent > emax {
				return 0, .Overflow
			}
			mantissa = 0
		} else {
			mantissa = rounded - (u64(1) << u64(mbits - 1))
		}
		return assemble_float(negative, exponent + bias, mantissa, bits), .None
	}
	rounded, _, round_error := round_mantissa(&magnitude, &den, emin, mbits, scratch)
	if round_error != .None {
		return 0, round_error
	}
	if rounded == 0 {
		return 0, .None
	}
	if rounded >= u64(1) << u64(mbits - 1) {
		return assemble_float(negative, emin + bias, 0, bits), .None
	}
	return assemble_float(negative, 0, rounded, bits), .None
}

// floor(log2(num/den)) for positive num and den through bit lengths with
// one adjustment step. Only the lengths are astronomical-safe; the single
// comparison shift stays within a few thousand bits for finite floats.
@(private="package", require_results)
binary_exponent :: proc(num, den: ^big.Int, scratch: mem.Allocator) -> (int, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	num_bits, num_error := big.count_bits(num, scratch)
	if num_error != nil {
		return 0, map_big_error(num_error)
	}
	den_bits, den_error := big.count_bits(den, scratch)
	if den_error != nil {
		return 0, map_big_error(den_error)
	}
	exponent := num_bits - den_bits
	if exponent >= -4096 && exponent <= 4096 {
		shifted_den: big.Int
		defer big.int_destroy(&shifted_den)
		if exponent >= 0 {
			if error := map_big_error(big.int_shl(&shifted_den, den, exponent, scratch)); error != .None {
				return 0, error
			}
		} else {
			shifted_num: big.Int
			defer big.int_destroy(&shifted_num)
			if error := map_big_error(big.int_shl(&shifted_num, num, -exponent, scratch)); error != .None {
				return 0, error
			}
			less, compare_error := compare_ints(&shifted_num, den, scratch)
			if compare_error != .None {
				return 0, compare_error
			}
			if less < 0 {
				return exponent - 1, .None
			}
			return exponent, .None
		}
		less, compare_error := compare_ints(num, &shifted_den, scratch)
		if compare_error != .None {
			return 0, compare_error
		}
		if less < 0 {
			return exponent - 1, .None
		}
	}
	return exponent, .None
}

// Rounds |v| * 2^(mbits-1-exponent) to mbits bits, ties to even. Reports
// whether rounding carried into a new leading bit. All shifts stay near
// float scale; the exponent gate keeps astronomical values out.
@(private="package", require_results)
round_mantissa :: proc(num, den: ^big.Int, exponent, mbits: int, scratch: mem.Allocator) -> (u64, bool, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	places := mbits - 1 - exponent
	scaled_num: big.Int
	defer big.int_destroy(&scaled_num)
	scaled_den: big.Int
	defer big.int_destroy(&scaled_den)
	if places >= 0 {
		if error := map_big_error(big.int_shl(&scaled_num, num, places, scratch)); error != .None {
			return 0, false, error
		}
		if error := map_big_error(big.int_copy(&scaled_den, den, false, scratch)); error != .None {
			return 0, false, error
		}
	} else {
		if error := map_big_error(big.int_copy(&scaled_num, num, false, scratch)); error != .None {
			return 0, false, error
		}
		if error := map_big_error(big.int_shl(&scaled_den, den, -places, scratch)); error != .None {
			return 0, false, error
		}
	}
	quotient: big.Int
	defer big.int_destroy(&quotient)
	remainder: big.Int
	defer big.int_destroy(&remainder)
	if error := map_big_error(big.int_divmod(&quotient, &remainder, &scaled_num, &scaled_den, scratch)); error != .None {
		return 0, false, error
	}
	mantissa, mantissa_error := integer_bits(&quotient, scratch)
	if mantissa_error != .None {
		return 0, false, mantissa_error
	}
	double: big.Int
	defer big.int_destroy(&double)
	if error := map_big_error(big.int_add(&double, &remainder, &remainder, scratch)); error != .None {
		return 0, false, error
	}
	decision, decision_error := compare_ints(&double, &scaled_den, scratch)
	if decision_error != .None {
		return 0, false, decision_error
	}
	if decision > 0 || (decision == 0 && mantissa & 1 == 1) {
		mantissa += 1
	}
	if mantissa >= u64(1) << u64(mbits) {
		return 0, true, .None
	}
	return mantissa, false, .None
}

@(private="package", require_results)
assemble_float :: proc(negative: bool, biased_exponent: int, mantissa: u64, bits: u16) -> u64 {
	sign := u64(0)
	if negative {
		sign = 1
	}
	switch bits {
	case 16:
		return sign << 15 | u64(biased_exponent) << 10 | mantissa
	case 32:
		return sign << 31 | u64(biased_exponent) << 23 | mantissa
	case:
		return sign << 63 | u64(biased_exponent) << 52 | mantissa
	}
}

// Reads hexadecimal bit-pattern digit values into a width and payload.
// Only 4, 8, and 16 digits map to 16, 32, and 64 bit floats; anything
// else is a malformed pattern, never a guess.
@(require_results)
const_bits_from_hex :: proc(digits: []u8) -> (width: u16, payload: u64, error: Error) {
	if len(digits) != 4 && len(digits) != 8 && len(digits) != 16 {
		return 0, 0, .Invalid_Value
	}
	acc: u64 = 0
	for digit in digits {
		if digit > 15 {
			return 0, 0, .Invalid_Value
		}
		acc = acc << 4 | u64(digit)
	}
	return u16(len(digits) * 4), acc, .None
}

// Bitwise integer operations with infinite two's-complement semantics,
// so untyped negatives work exactly and typed operands only need a range
// check afterward: bitwise results never escape their inputs' width.
@(require_results)
const_bit_and :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	return const_bitwise(a, b, .And, out, scratch)
}

@(require_results)
const_bit_or :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	return const_bitwise(a, b, .Or, out, scratch)
}

@(require_results)
const_bit_xor :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	return const_bitwise(a, b, .Xor, out, scratch)
}

@(require_results)
const_bit_and_not :: proc(a, b: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	masked, masked_error := const_bit_complement_text(b, scratch)
	if masked_error != .None {
		return "", masked_error
	}
	defer delete(masked, scratch)
	return const_bit_and(a, masked, out, scratch)
}

@(private="package")
Bitwise_Op :: enum {
	And,
	Or,
	Xor,
}

@(private="package", require_results)
const_bitwise :: proc(a, b: string, op: Bitwise_Op, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	a_value, a_error := parse_int(a, scratch)
	if a_error != .None {
		return "", a_error
	}
	defer big.int_destroy(&a_value)
	b_value, b_error := parse_int(b, scratch)
	if b_error != .None {
		return "", b_error
	}
	defer big.int_destroy(&b_value)
	result: big.Int
	defer big.int_destroy(&result)
	bit_error: big.Error
	switch op {
	case .And:
		bit_error = big.int_bit_and(&result, &a_value, &b_value, scratch)
	case .Or:
		bit_error = big.int_bit_or(&result, &a_value, &b_value, scratch)
	case .Xor:
		bit_error = big.int_bit_xor(&result, &a_value, &b_value, scratch)
	}
	if error := map_big_error(bit_error); error != .None {
		return "", error
	}
	return emit_int(&result, out, scratch)
}

// Infinite two's-complement text of a value for and-not composition.
// The view borrows a scratch buffer the caller releases.
@(private="package", require_results)
const_bit_complement_text :: proc(value: string, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	// ~v == -v - 1 exactly, with no width involved. The intermediate
	// buffer frees before return; the result borrows out for the caller.
	negated_buffer := make([]u8, len(value) + 8, scratch)
	negated, negated_error := const_neg(value, negated_buffer, scratch)
	if negated_error != .None {
		delete(negated_buffer, scratch)
		return "", negated_error
	}
	out := make([]u8, len(negated) + 8, scratch)
	flipped, flipped_error := const_sub(negated, "1", out, scratch)
	delete(negated_buffer, scratch)
	if flipped_error != .None {
		delete(out, scratch)
		return "", flipped_error
	}
	return flipped, .None
}

// Width-bound complement for typed operands: the value wraps into the
// width, flips within the mask, and reinterprets the sign. Untyped
// operands never reach here; the reference rejects their complement.
@(require_results)
const_complement :: proc(value: string, signed: bool, bits: u16, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	if bits == 0 || bits > 128 {
		return "", .Invalid_Kind
	}
	width: [4]u8
	width_text := render_u64(u64(bits), width[:])
	power := make([]u8, 48, scratch)
	defer delete(power, scratch)
	two_pow, power_error := const_shl("1", width_text, power, scratch)
	if power_error != .None {
		return "", power_error
	}
	span := make([]u8, len(value) + 48, scratch)
	defer delete(span, scratch)
	wrapped, wrapped_error := const_mod(value, two_pow, span, scratch)
	if wrapped_error != .None {
		return "", wrapped_error
	}
	one_less := make([]u8, 48, scratch)
	defer delete(one_less, scratch)
	mask, mask_error := const_sub(two_pow, "1", one_less, scratch)
	if mask_error != .None {
		return "", mask_error
	}
	flipped, flipped_error := const_sub(mask, wrapped, out, scratch)
	if flipped_error != .None {
		return "", flipped_error
	}
	if !signed {
		return flipped, .None
	}
	half := make([]u8, 48, scratch)
	defer delete(half, scratch)
	half_pow, half_error := const_shr(two_pow, "1", half, scratch)
	if half_error != .None {
		return "", half_error
	}
	order, order_error := const_cmp(flipped, half_pow, scratch)
	if order_error != .None {
		return "", order_error
	}
	if order < 0 {
		return flipped, .None
	}
	return const_sub(flipped, two_pow, out, scratch)
}

// Classification of a float-bits payload for constant folding.
Float_Class :: enum {
	Zero,
	Subnormal,
	Normal,
	Inf,
	Nan,
}

// Splits a payload into its class and sign. Widths are 16, 32, or 64.
@(require_results)
const_float_classify :: proc(payload: u64, width: u16) -> (class: Float_Class, negative: bool, error: Error) {
	mbits, ebits: int
	switch width {
	case 16:
		mbits, ebits = 10, 5
	case 32:
		mbits, ebits = 23, 8
	case 64:
		mbits, ebits = 52, 11
	case:
		return .Zero, false, .Invalid_Kind
	}
	negative = (payload >> u64(mbits + ebits) & 1) == 1
	raw := int(payload >> u64(mbits)) & (int(u64(1) << uint(ebits)) - 1)
	fraction := payload & ((u64(1) << u64(mbits)) - 1)
	if raw == (1 << uint(ebits)) - 1 {
		if fraction == 0 {
			return .Inf, negative, .None
		}
		return .Nan, negative, .None
	}
	if raw == 0 {
		if fraction == 0 {
			return .Zero, negative, .None
		}
		return .Subnormal, negative, .None
	}
	return .Normal, negative, .None
}

// Exact canonical rational text of a finite payload. Infinities and NaNs
// fail; signed zeros map to "0" and callers preserve the sign.
@(require_results)
const_float_to_rational :: proc(payload: u64, width: u16, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	mbits, ebits, bias: int
	switch width {
	case 16:
		mbits, ebits, bias = 10, 5, 15
	case 32:
		mbits, ebits, bias = 23, 8, 127
	case 64:
		mbits, ebits, bias = 52, 11, 1023
	case:
		return "", .Invalid_Kind
	}
	raw := int(payload >> u64(mbits)) & (int(u64(1) << uint(ebits)) - 1)
	fraction := payload & ((u64(1) << u64(mbits)) - 1)
	if raw == (1 << uint(ebits)) - 1 {
		return "", .Invalid_Value
	}
	mantissa := fraction
	shift: int
	if raw == 0 {
		shift = 1 - bias - mbits
	} else {
		mantissa |= u64(1) << u64(mbits)
		shift = raw - bias - mbits
	}
	digits: [24]u8
	coefficient := render_u64(mantissa, digits[:])
	if shift >= 0 {
		count: [8]u8
		return const_shl(coefficient, render_u64(u64(shift), count[:]), out, scratch)
	}
	power := make([]u8, 384, scratch)
	defer delete(power, scratch)
	count: [8]u8
	two_pow, power_error := const_shl("1", render_u64(u64(-shift), count[:]), power, scratch)
	if power_error != .None {
		return "", power_error
	}
	return const_div(coefficient, two_pow, out, scratch)
}

// Canonical quiet NaN: sign set with the leading mantissa bit, matching
// the reference's constant-folded NaN payloads.
@(require_results)
const_float_nan :: proc(width: u16) -> (u64, Error) {
	switch width {
	case 16:
		return (u64(1) << 15) | (u64(0x1F) << 10) | (u64(1) << 9), .None
	case 32:
		return (u64(1) << 31) | (u64(0xFF) << 23) | (u64(1) << 22), .None
	case 64:
		return (u64(1) << 63) | (u64(0x7FF) << 52) | (u64(1) << 51), .None
	}
	return 0, .Invalid_Kind
}

// Signed zero payload: only the sign bit when negative.
@(require_results)
const_float_zero :: proc(negative: bool, width: u16) -> (u64, Error) {
	switch width {
	case 16:
		if negative {
			return u64(1) << 15, .None
		}
		return 0, .None
	case 32:
		if negative {
			return u64(1) << 31, .None
		}
		return 0, .None
	case 64:
		if negative {
			return u64(1) << 63, .None
		}
		return 0, .None
	}
	return 0, .Invalid_Kind
}

// Infinity payload with the requested sign.
@(require_results)
const_float_inf :: proc(negative: bool, width: u16) -> (u64, Error) {
	switch width {
	case 16:
		if negative {
			return (u64(1) << 15) | (u64(0x1F) << 10), .None
		}
		return (u64(0x1F) << 10), .None
	case 32:
		if negative {
			return (u64(1) << 31) | (u64(0xFF) << 23), .None
		}
		return (u64(0xFF) << 23), .None
	case 64:
		if negative {
			return (u64(1) << 63) | (u64(0x7FF) << 52), .None
		}
		return (u64(0x7FF) << 52), .None
	}
	return 0, .Invalid_Kind
}

@(private="package", require_results)
map_big_error :: proc(err: big.Error) -> Error {
	#partial switch err {
	case .None:
		return .None
	case .Out_Of_Memory:
		return .Allocation_Failed
	case .Buffer_Overflow:
		return .Too_Small
	}
	return .Invalid_Value
}

@(private="package", require_results)
parse_int :: proc(text: string, scratch: mem.Allocator) -> (big.Int, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	digits := text
	negative := false
	if len(digits) > 0 && digits[0] == '-' {
		negative = true
		digits = digits[1:]
	}
	value: big.Int
	if big.atoi(&value, digits, 10, scratch) != .None {
		big.int_destroy(&value)
		return {}, .Invalid_Value
	}
	if negative {
		negated: big.Int
		if map_big_error(big.int_neg(&negated, &value, scratch)) != .None {
			big.int_destroy(&value)
			return {}, .Invalid_Value
		}
		big.int_destroy(&value)
		return negated, .None
	}
	return value, .None
}

@(private="package", require_results)
parse_rational :: proc(text: string, scratch: mem.Allocator) -> (big.Int, big.Int, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	slash := -1
	for i in 0..<len(text) {
		if text[i] == '/' {
			slash = i
			break
		}
	}
	if slash < 0 {
		value, value_error := parse_int(text, scratch)
		if value_error != .None {
			return {}, {}, value_error
		}
		one: big.Int
		if big.int_add_digit(&one, &one, 1, scratch) != .None {
			big.int_destroy(&value)
			big.int_destroy(&one)
			return {}, {}, .Allocation_Failed
		}
		return value, one, .None
	}
	num, num_error := parse_int(text[:slash], scratch)
	if num_error != .None {
		return {}, {}, num_error
	}
	den, den_error := parse_int(text[slash + 1:], scratch)
	if den_error != .None {
		big.int_destroy(&num)
		return {}, {}, den_error
	}
	return num, den, .None
}

// Writes canonical decimal for any integer, adding the sign explicitly and
// rendering digit groups manually, so output never depends on library
// rendering quirks or sign policy.
@(private="package", require_results)
emit_int :: proc(value: ^big.Int, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	negative, _ := big.int_is_negative(value, scratch)
	work: big.Int
	defer big.int_destroy(&work)
	if negative {
		if error := map_big_error(big.int_neg(&work, value, scratch)); error != .None {
			return "", error
		}
	} else if error := map_big_error(big.int_copy(&work, value, false, scratch)); error != .None {
		return "", error
	}
	if zero, _ := big.int_is_zero(&work, scratch); zero {
		if len(out) < 1 {
			return "", .Too_Small
		}
		out[0] = '0'
		return string(out[:1]), .None
	}
	groups := make([dynamic]u64, 0, 8, scratch)
	defer delete(groups)
	step: big.Int
	defer big.int_destroy(&step)
	for {
		if zero, _ := big.int_is_zero(&work, scratch); zero {
			break
		}
		if error := map_big_error(big.int_copy(&step, &work, false, scratch)); error != .None {
			return "", error
		}
		remainder, remainder_error := big.int_divmod_digit(&work, &step, big.DIGIT(1000000000), scratch)
		if remainder_error != nil {
			return "", map_big_error(remainder_error)
		}
		append(&groups, u64(remainder))
	}
	sign := 0
	if negative {
		sign = 1
	}
	need := decimal_digits(groups[len(groups) - 1]) + 9 * (len(groups) - 1) + sign
	if need > len(out) {
		return "", .Too_Small
	}
	at := 0
	if negative {
		out[0] = '-'
		at = 1
	}
	at += write_digits(out[at:], groups[len(groups) - 1], 0)
	for i := len(groups) - 2; i >= 0; i -= 1 {
		at += write_digits(out[at:], groups[i], 9)
	}
	return string(out[:at]), .None
}

@(private="package", require_results)
decimal_digits :: proc(value: u64) -> int {
	count := 1
	rest := value
	for rest >= 10 {
		rest /= 10
		count += 1
	}
	return count
}

@(private="package", require_results)
write_digits :: proc(out: []u8, value: u64, width: int) -> int {
	scratch: [20]u8
	count := 0
	rest := value
	for {
		scratch[count] = u8(rest % 10) + '0'
		count += 1
		rest /= 10
		if rest == 0 {
			break
		}
	}
	for count < width {
		scratch[count] = '0'
		count += 1
	}
	for i in 0..<count {
		out[i] = scratch[count - 1 - i]
	}
	return count
}

// Writes the canonical form: integers stay integers, zero stays zero, and
// anything else normalizes to `num/den` with a positive denominator.
@(private="package", require_results)
emit_rational :: proc(num, den: ^big.Int, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	if zero, _ := big.int_is_zero(num, scratch); zero {
		return emit_int(num, out, scratch)
	}
	divisor: big.Int
	defer big.int_destroy(&divisor)
	magnitude: big.Int
	defer big.int_destroy(&magnitude)
	if negative, _ := big.int_is_negative(num, scratch); negative {
		if error := map_big_error(big.int_neg(&magnitude, num, scratch)); error != .None {
			return "", error
		}
	} else if error := map_big_error(big.int_copy(&magnitude, num, false, scratch)); error != .None {
		return "", error
	}
	if error := map_big_error(big.int_gcd(&divisor, &magnitude, den, scratch)); error != .None {
		return "", error
	}
	reduced_num: big.Int
	defer big.int_destroy(&reduced_num)
	reduced_den: big.Int
	defer big.int_destroy(&reduced_den)
	quotient: big.Int
	defer big.int_destroy(&quotient)
	remainder: big.Int
	defer big.int_destroy(&remainder)
	if error := map_big_error(big.int_divmod(&quotient, &remainder, num, &divisor, scratch)); error != .None {
		return "", error
	}
	if error := map_big_error(big.int_copy(&reduced_num, &quotient, false, scratch)); error != .None {
		return "", error
	}
	if error := map_big_error(big.int_divmod(&quotient, &remainder, den, &divisor, scratch)); error != .None {
		return "", error
	}
	if error := map_big_error(big.int_copy(&reduced_den, &quotient, false, scratch)); error != .None {
		return "", error
	}
	one, one_error := is_one(&reduced_den, scratch)
	if one_error != .None {
		return "", one_error
	}
	if one {
		return emit_int(&reduced_num, out, scratch)
	}
	num_text, num_error := emit_int(&reduced_num, out, scratch)
	if num_error != .None {
		return "", num_error
	}
	if len(num_text) + 1 >= len(out) {
		return "", .Too_Small
	}
	out[len(num_text)] = '/'
	den_text, den_error := emit_int(&reduced_den, out[len(num_text) + 1:], scratch)
	if den_error != .None {
		return "", den_error
	}
	return string(out[:len(num_text) + 1 + len(den_text)]), .None
}

@(private="package", require_results)
is_one :: proc(value: ^big.Int, scratch: mem.Allocator) -> (bool, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	one: big.Int
	defer big.int_destroy(&one)
	if error := map_big_error(big.int_add_digit(&one, &one, 1, scratch)); error != .None {
		return false, error
	}
	equal, compare_error := compare_ints(value, &one, scratch)
	if compare_error != .None {
		return false, compare_error
	}
	return equal == 0, .None
}

@(private="package", require_results)
rational_add :: proc(result_num, result_den, a_num, a_den, b_num, b_den: ^big.Int, scratch: mem.Allocator) -> Error {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	left: big.Int
	defer big.int_destroy(&left)
	right: big.Int
	defer big.int_destroy(&right)
	if error := map_big_error(big.int_mul(&left, a_num, b_den, scratch)); error != .None {
		return error
	}
	if error := map_big_error(big.int_mul(&right, b_num, a_den, scratch)); error != .None {
		return error
	}
	if error := map_big_error(big.int_add(result_num, &left, &right, scratch)); error != .None {
		return error
	}
	return map_big_error(big.int_mul(result_den, a_den, b_den, scratch))
}

@(private="package", require_results)
rational_sub :: proc(result_num, result_den, a_num, a_den, b_num, b_den: ^big.Int, scratch: mem.Allocator) -> Error {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	left: big.Int
	defer big.int_destroy(&left)
	right: big.Int
	defer big.int_destroy(&right)
	if error := map_big_error(big.int_mul(&left, a_num, b_den, scratch)); error != .None {
		return error
	}
	if error := map_big_error(big.int_mul(&right, b_num, a_den, scratch)); error != .None {
		return error
	}
	if error := map_big_error(big.int_sub(result_num, &left, &right, scratch)); error != .None {
		return error
	}
	return map_big_error(big.int_mul(result_den, a_den, b_den, scratch))
}

@(private="package", require_results)
rational_mul :: proc(result_num, result_den, a_num, a_den, b_num, b_den: ^big.Int, scratch: mem.Allocator) -> Error {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	if error := map_big_error(big.int_mul(result_num, a_num, b_num, scratch)); error != .None {
		return error
	}
	return map_big_error(big.int_mul(result_den, a_den, b_den, scratch))
}
