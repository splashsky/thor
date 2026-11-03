package semantic

@(private="package", require_results)
exact_string_to_string16 :: proc(value: Exact_Value, out: []u8) -> (Exact_Value, Error) {
	if value.kind != .String {return {}, .Invalid_Value}
	units := 0
	for r, index in value.string_value {
		if r == 0xfffd && !(index + 2 < len(value.string_value) &&
			value.string_value[index] == 0xef && value.string_value[index + 1] == 0xbf &&
			value.string_value[index + 2] == 0xbd) {
			return Exact_Value{kind = .String16, string16_null = true}, .None
		}
		count := 2 if r >= 0x10000 else 1
		if units > max(int) / 2 - count {return {}, .Too_Large}
		units += count
	}
	if units == 0 {return Exact_Value{kind = .String16, string16_null = true}, .None}
	if units * 2 > len(out) {return {}, .Too_Small}
	at := 0
	for r in value.string_value {
		code := u32(r)
		if code >= 0x10000 {
			code -= 0x10000
			high := u16(0xd800 + (code >> 10))
			low := u16(0xdc00 + (code & 0x3ff))
			out[at], out[at + 1] = u8(high & 0xff), u8(high >> 8)
			out[at + 2], out[at + 3] = u8(low & 0xff), u8(low >> 8)
			at += 4
		} else {
			out[at], out[at + 1] = u8(code & 0xff), u8(code >> 8)
			at += 2
		}
	}
	return Exact_Value{kind = .String16, string_value = string(out[:at])}, .None
}

@(private="package", require_results)
exact_string16_len :: proc(value: Exact_Value) -> (int, Error) {
	if value.kind != .String16 || len(value.string_value) % 2 != 0 ||
	   value.string16_null && len(value.string_value) != 0 {
		return 0, .Invalid_Value
	}
	return len(value.string_value) / 2, .None
}

@(private="package", require_results)
exact_string16_index :: proc(value: Exact_Value, index: int) -> (u16, Error) {
	count, error := exact_string16_len(value)
	if error != .None {return 0, error}
	if index < 0 || index >= count {return 0, .Invalid_Value}
	at := index * 2
	return u16(value.string_value[at]) | u16(value.string_value[at + 1]) << 8, .None
}

@(private="package", require_results)
exact_string16_index_value :: proc(value: Exact_Value, index: int, out: []u8) -> (Exact_Value, Error) {
	unit, error := exact_string16_index(value, index)
	if error != .None {return {}, error}
	text := render_u64(u64(unit), out)
	if len(text) == 0 {return {}, .Too_Small}
	scalar := Exact_Scalar{kind = .Integer, text = text}
	return Exact_Value{kind = .Integer, components = {scalar, {}, {}, {}}}, .None
}

@(private="package", require_results)
exact_string16_slice :: proc(value: Exact_Value, start, end: int) -> (Exact_Value, Error) {
	count, error := exact_string16_len(value)
	if error != .None {return {}, error}
	if start < 0 || end < start || end > count {return {}, .Invalid_Value}
	return Exact_Value{
		kind = .String16,
		string_value = value.string_value[start * 2:end * 2],
		string16_null = value.string16_null,
	}, .None
}

@(private="package", require_results)
exact_string16_concat :: proc(left, right: Exact_Value, out: []u8) -> (Exact_Value, Error) {
	_, left_error := exact_string16_len(left)
	if left_error != .None {return {}, left_error}
	_, right_error := exact_string16_len(right)
	if right_error != .None {return {}, right_error}
	if len(left.string_value) > len(out) || len(right.string_value) > len(out) - len(left.string_value) {
		return {}, .Too_Small
	}
	size := len(left.string_value) + len(right.string_value)
	if size == 0 {return Exact_Value{kind = .String16, string16_null = true}, .None}
	copy(out, transmute([]u8)left.string_value)
	copy(out[len(left.string_value):], transmute([]u8)right.string_value)
	return Exact_Value{kind = .String16, string_value = string(out[:size])}, .None
}

@(private="package", require_results)
exact_string16_compare :: proc(op: Exact_Comparison, left, right: Exact_Value) -> (bool, Error) {
	_, left_error := exact_string16_len(left)
	if left_error != .None {return false, left_error}
	_, right_error := exact_string16_len(right)
	if right_error != .None {return false, right_error}
	order := 0
	if op != .Equal && op != .Not_Equal && left.string16_null != right.string16_null {
		order = -1 if left.string16_null else 1
	} else {
		for i in 0..<min(len(left.string_value), len(right.string_value)) {
			if left.string_value[i] < right.string_value[i] {order = -1; break}
			if left.string_value[i] > right.string_value[i] {order = 1; break}
		}
		if order == 0 {
			if len(left.string_value) < len(right.string_value) {order = -1}
			if len(left.string_value) > len(right.string_value) {order = 1}
		}
	}
	return exact_order_compare(op, order), .None
}
