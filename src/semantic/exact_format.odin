package semantic

import "core:mem"

@(private="package", require_results)
exact_append :: proc(out: []u8, at: int, text: string) -> (int, Error) {
	if at < 0 || at > len(out) || len(text) > len(out) - at {return at, .Too_Small}
	copy(out[at:], transmute([]u8)text)
	return at + len(text), .None
}

@(private="package", require_results)
exact_format :: proc(value: Exact_Value, string_limit: int, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	#partial switch value.kind {
	case .Invalid, .Pointer, .Typeid:
		return "", .None
	case .Bool:
		text := "true" if value.boolean else "false"
		end, error := exact_append(out, 0, text)
		return string(out[:end]), error
	case .String:
		return exact_format_string(value.string_value, string_limit, out, scratch)
	case .String16:
		return exact_format_string16(value, string_limit, out, scratch)
	case .Integer, .Rational, .Float:
		return exact_format_scalar(value.components[0], false, out, scratch)
	case .Complex, .Quaternion:
		count := 2 if value.kind == .Complex else 4
		position := 0
		for i in 0..<count {
			if i != 0 {
				next, error := exact_append(out, position, "+")
				if error != .None {return "", error}
				position = next
			}
			part, error := exact_format_scalar(value.components[i], true, out[position:], scratch)
			if error != .None {return "", error}
			position += len(part)
			if i != 0 {
				suffix := "i" if i == 1 else "j" if i == 2 else "k"
				next, suffix_error := exact_append(out, position, suffix)
				if suffix_error != .None {return "", suffix_error}
				position = next
			}
		}
		return string(out[:position]), .None
	case .Procedure, .Compound:
		return "", .Invalid_Value
	}
	return "", .Invalid_Kind
}

@(private="package", require_results)
exact_format_scalar :: proc(value: Exact_Scalar, component: bool, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	if component {
		if value.kind == .Invalid {return exact_format_float(0, out)}
		number, error := exact_scalar_float(value, scratch)
		if error != .None {return "", error}
		limit: f64 = 9223372036854775808.0
		if (value.kind == .Integer || value.kind == .Rational) && !(number >= -limit && number <= limit) {
			return exact_format_scalar(value, false, out, scratch)
		}
		return exact_format_float(number, out)
	}
	#partial switch value.kind {
	case .Invalid:
		return "", .None
	case .Integer:
		end, error := exact_append(out, 0, value.text)
		return string(out[:end]), error
	case .Rational:
		return const_render_truncation(value.text, out)
	case .Float:
		return exact_format_float(value.float, out)
	case:
		return "", .Invalid_Value
	}
}

@(private="package")
exact_float_integer :: proc(value: f64) -> u64 {
	if !(value < 18446744073709551616.0) {return 0x8000000000000000}
	if value < 0 {
		if value > -1 {return 0}
		if value <= -9223372036854775808.0 {return 0x8000000000000000}
		return u64(i64(value))
	}
	return u64(value)
}

@(private="package", require_results)
exact_format_float :: proc(value: f64, out: []u8) -> (string, Error) {
	position := 0
	number := value
	if number == 0 {
		end, error := exact_append(out, 0, "0")
		return string(out[:end]), error
	}
	if number < 0 {
		next, error := exact_append(out, position, "-")
		if error != .None {return "", error}
		position, number = next, -number
	}
	whole := exact_float_integer(number)
	digits: [32]u8
	text := render_u64(whole, digits[:])
	next, error := exact_append(out, position, text)
	if error != .None {return "", error}
	position, error = exact_append(out, next, ".")
	if error != .None {return "", error}
	remainder := number - f64(whole)
	scale: u64 = 10
	for _ in 0..<17 {
		part := exact_float_integer(remainder * f64(scale))
		text = render_u64(part, digits[:])
		position, error = exact_append(out, position, text)
		if error != .None {return "", error}
		remainder -= f64(part) / f64(scale)
		scale *= 10
	}
	return string(out[:position]), .None
}

@(private="package", require_results)
exact_format_string :: proc(value: string, string_limit: int, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	if len(value) > (max(int) - 2) / 10 {return "", .Too_Large}
	quoted := make([]u8, len(value) * 10 + 2, scratch)
	if quoted == nil {return "", .Allocation_Failed}
	defer delete(quoted, scratch)
	position := 0
	position, _ = exact_append(quoted, position, "\"")
	hex := "0123456789abcdef"
	for r, index in value {
		if r == 0xfffd && !(index + 2 < len(value) && value[index] == 0xef && value[index + 1] == 0xbf && value[index + 2] == 0xbd) {
			escaped := [4]u8{'\\', 'x', hex[value[index] >> 4], hex[value[index] & 15]}
			position, _ = exact_append(quoted, position, string(escaped[:]))
		} else {
			position = exact_quote_rune(quoted, position, r)
		}
	}
	position, _ = exact_append(quoted, position, "\"")
	return exact_format_quoted(quoted[:position], string_limit, out)
}

@(private="package")
exact_quote_rune :: proc(quoted: []u8, start: int, r: rune) -> int {
	position := start
	hex := "0123456789abcdef"
	if r == '"' || r == '\\' {
		escaped := [2]u8{'\\', u8(r)}
		position, _ = exact_append(quoted, position, string(escaped[:]))
	} else if r >= 32 && r < 127 {
		escaped := [1]u8{u8(r)}
		position, _ = exact_append(quoted, position, string(escaped[:]))
	} else {
		if r < 32 {
			escaped := [4]u8{'\\', 'x', hex[u8(r) >> 4], hex[u8(r) & 15]}
			position, _ = exact_append(quoted, position, string(escaped[:]))
		}
		width := 4 if r < 0x10000 else 8
		escaped: [10]u8
		escaped[0] = '\\'
		escaped[1] = 'u' if width == 4 else 'U'
		for i in 0..<width {
			shift := uint((width - i - 1) * 4)
			escaped[i + 2] = hex[(u32(r) >> shift) & 15]
		}
		position, _ = exact_append(quoted, position, string(escaped[:width + 2]))
	}
	return position
}

@(private="package", require_results)
exact_format_string16 :: proc(value: Exact_Value, string_limit: int, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	count, count_error := exact_string16_len(value)
	if count_error != .None {return "", count_error}
	if count > (max(int) - 2) / 10 {return "", .Too_Large}
	quoted := make([]u8, count * 10 + 2, scratch)
	if quoted == nil {return "", .Allocation_Failed}
	defer delete(quoted, scratch)
	position := 0
	position, _ = exact_append(quoted, position, "\"")
	index := 0
	for index < count {
		first, _ := exact_string16_index(value, index)
		r := rune(first)
		index += 1
		if first >= 0xd800 && first <= 0xdbff && index < count {
			second, _ := exact_string16_index(value, index)
			if second >= 0xdc00 && second <= 0xdfff {
				r = rune(0x10000 + (u32(first) - 0xd800) * 1024 + u32(second) - 0xdc00)
				index += 1
			}
		}
		position = exact_quote_rune(quoted, position, r)
	}
	position, _ = exact_append(quoted, position, "\"")
	return exact_format_quoted(quoted[:position], string_limit, out)
}

@(private="package", require_results)
exact_format_quoted :: proc(quoted: []u8, string_limit: int, out: []u8) -> (string, Error) {
	position := len(quoted)
	limit := max(string_limit, 36)
	if position <= limit {
		end, error := exact_append(out, 0, string(quoted[:position]))
		return string(out[:end]), error
	}
	side := limit / 5
	at, error := exact_append(out, 0, string(quoted[:side]))
	if error != .None {return "", error}
	at, error = exact_append(out, at, "\"..")
	if error != .None {return "", error}
	digits: [32]u8
	at, error = exact_append(out, at, render_u64(u64(position - 2 * side), digits[:]))
	if error != .None {return "", error}
	at, error = exact_append(out, at, " chars..\"")
	if error != .None {return "", error}
	at, error = exact_append(out, at, string(quoted[position - side:position]))
	if error != .None {return "", error}
	return string(out[:at]), .None
}
