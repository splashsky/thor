package semantic

import "core:mem"

@(private="package", require_results)
retained_typeid_bind_name :: proc(artifact: Artifact, type: Type_ID, canonical_name: string) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if type == 0 || u64(type) > u64(len(data.types)) {return .Invalid_Type}
	if data.types[int(type) - 1].kind != .Distinct || len(canonical_name) == 0 {return .Invalid_Kind}
	info := data.types[int(type) - 1]
	if info.typeid_name_len != 0 {
		if pool_text(data, info.typeid_name_off, info.typeid_name_len) == canonical_name {return .None}
		return .Invalid_Value
	}
	if u64(len(canonical_name)) > u64(max(u32)) - u64(len(data.pool)) {return .Too_Large}
	if len(canonical_name) > max(int) - len(data.pool) {return .Too_Large}
	copy_name, allocation_error := make([]u8, len(canonical_name), data.allocator)
	if allocation_error != nil {return .Allocation_Failed}
	defer delete(copy_name, data.allocator)
	copy(copy_name, canonical_name)
	if reserve(&data.pool, len(data.pool) + len(canonical_name)) != nil {return .Allocation_Failed}
	offset := u32(len(data.pool))
	append(&data.pool, ..copy_name)
	data.types[int(type) - 1].typeid_name_off = offset
	data.types[int(type) - 1].typeid_name_len = u32(len(canonical_name))
	return .None
}

@(private="package", require_results)
retained_typeid_append :: proc(buffer: ^[dynamic]u8, text: string) -> Error {
	if len(text) > max(int) - len(buffer^) {return .Too_Large}
	if reserve(buffer, len(buffer^) + len(text)) != nil {return .Allocation_Failed}
	append(buffer, text)
	return .None
}

@(private="package", require_results)
retained_typeid_number :: proc(buffer: ^[dynamic]u8, value: u64) -> Error {
	digits: [24]u8
	text := render_u64(value, digits[:])
	if text == "" {return .Invalid_Value}
	return retained_typeid_append(buffer, text)
}

@(private="package", require_results)
retained_typeid_signed :: proc(buffer: ^[dynamic]u8, value: i64) -> Error {
	if value < 0 {
		if error := retained_typeid_append(buffer, "-"); error != .None {return error}
		return retained_typeid_number(buffer, u64(-(value + 1)) + 1)
	}
	return retained_typeid_number(buffer, u64(value))
}

@(private="package", require_results)
retained_typeid_quote :: proc(buffer: ^[dynamic]u8, text: string) -> Error {
	if error := retained_typeid_append(buffer, "\""); error != .None {return error}
	hex := "0123456789abcdef"
	for r, index in text {
		quoted: [10]u8
		length := 0
		if r == 0xfffd && !(index + 2 < len(text) && text[index] == 0xef && text[index + 1] == 0xbf && text[index + 2] == 0xbd) {
			quoted[0], quoted[1], quoted[2], quoted[3] = '\\', 'x', hex[text[index] >> 4], hex[text[index] & 15]
			length = 4
		} else {
			length = exact_quote_rune(quoted[:], 0, r)
		}
		if error := retained_typeid_append(buffer, string(quoted[:length])); error != .None {return error}
	}
	return retained_typeid_append(buffer, "\"")
}

@(private="package", require_results)
retained_typeid_parameters :: proc(data: ^Artifact_Data, scope: Scope_ID, info: Type_Info, results: bool, buffer: ^[dynamic]u8, depth: int) -> Error {
	if error := retained_typeid_append(buffer, "("); error != .None {return error}
	count := 0
	for symbol in data.symbols {
		if symbol.scope != scope {continue}
		if symbol.kind != .Variable {return .Uncovered_Construct}
		if count != 0 {
			if error := retained_typeid_append(buffer, ","); error != .None {return error}
		}
		name := member_name(data, symbol)
		if !results && name == "" {name = "_"}
		if error := retained_typeid_append(buffer, name); error != .None {return error}
		if error := retained_typeid_append(buffer, ":"); error != .None {return error}
		element := symbol.type
		if !results && info.retained_proc_variadic && u32(count) == info.retained_proc_variadic_index {
			if info.retained_proc_c_vararg {
				if error := retained_typeid_append(buffer, "#c_vararg"); error != .None {return error}
			}
			if error := retained_typeid_append(buffer, ".."); error != .None {return error}
			canonical, valid := canonical_id(data, element)
			if !valid || data.types[int(canonical) - 1].kind != .Slice {return .Uncovered_Construct}
			element = data.types[int(canonical) - 1].elem_a
		}
		if error := retained_typeid_write(data, element, buffer, depth + 1); error != .None {return error}
		count += 1
	}
	return retained_typeid_append(buffer, ")")
}

@(private="package", require_results)
retained_typeid_write :: proc(data: ^Artifact_Data, type: Type_ID, buffer: ^[dynamic]u8, depth: int) -> Error {
	if depth >= 64 {return .Uncovered_Construct}
	canonical, valid := canonical_id(data, type)
	if !valid {return .Invalid_Type}
	info := data.types[int(canonical) - 1]
	#partial switch info.kind {
	case .Distinct:
		if info.typeid_name_len == 0 {return .Uncovered_Construct}
		if u64(info.typeid_name_off) + u64(info.typeid_name_len) > u64(len(data.pool)) {return .Dangling_Reference}
		return retained_typeid_append(buffer, pool_text(data, info.typeid_name_off, info.typeid_name_len))
	case .Basic, .Boolean, .Integer, .Float, .String, .CString, .Raw_Pointer, .Any, .Typeid:
		basic := retained_legacy_basic(info)
		name := retained_basic_spelling({typed = basic})
		if name == "" {return .Uncovered_Construct}
		return retained_typeid_append(buffer, name)
	case .Pointer, .Multi_Pointer, .SOA_Pointer, .Array, .Slice, .Dynamic_Array, .Fixed_Dynamic_Array, .SIMD, .Matrix:
		prefix := ""
		#partial switch info.kind {
		case .Pointer: prefix = "^"
		case .Multi_Pointer: prefix = "[^]"
		case .SOA_Pointer: prefix = "#soa^"
		case .Array: prefix = "["
		case .Slice: prefix = "[]"
		case .Dynamic_Array: prefix = "[dynamic]"
		case .Fixed_Dynamic_Array: prefix = "[dynamic;"
		case .SIMD: prefix = "#simd["
		case .Matrix: prefix = "#row_major matrix[" if info.matrix_row_major else "matrix["
		case:
		}
		if error := retained_typeid_append(buffer, prefix); error != .None {return error}
		if info.kind == .Array || info.kind == .Fixed_Dynamic_Array || info.kind == .SIMD || info.kind == .Matrix {
			count := info.rows if info.kind == .Matrix else info.count
			if error := retained_typeid_number(buffer, count); error != .None {return error}
			if info.kind == .Matrix {
				if error := retained_typeid_append(buffer, ", "); error != .None {return error}
				if error := retained_typeid_number(buffer, info.cols); error != .None {return error}
			}
			if error := retained_typeid_append(buffer, "]"); error != .None {return error}
		}
		return retained_typeid_write(data, info.elem_a, buffer, depth + 1)
	case .Map:
		if error := retained_typeid_append(buffer, "map["); error != .None {return error}
		if error := retained_typeid_write(data, info.elem_a, buffer, depth + 1); error != .None {return error}
		if error := retained_typeid_append(buffer, "]"); error != .None {return error}
		return retained_typeid_write(data, info.elem_b, buffer, depth + 1)
	case .Enumerated_Array:
		if info.retained_enum_array_sparse {
			if error := retained_typeid_append(buffer, "#sparse"); error != .None {return error}
		}
		if error := retained_typeid_append(buffer, "["); error != .None {return error}
		if error := retained_typeid_write(data, info.elem_b, buffer, depth + 1); error != .None {return error}
		if error := retained_typeid_append(buffer, "]"); error != .None {return error}
		return retained_typeid_write(data, info.elem_a, buffer, depth + 1)
	case .Enum:
		if !info.retained_enum || !info.enum_complete {return .Uncovered_Construct}
		if error := retained_typeid_append(buffer, "enum "); error != .None {return error}
		if error := retained_typeid_write(data, info.elem_a, buffer, depth + 1); error != .None {return error}
		if error := retained_typeid_append(buffer, " {"); error != .None {return error}
		first := true
		for member in data.enum_values {
			if member.owner != canonical {continue}
			if member.symbol == 0 || u64(member.symbol) > u64(len(data.symbols)) ||
			   member.value == 0 || u64(member.value) > u64(len(data.constants)) {return .Dangling_Reference}
			symbol := data.symbols[int(member.symbol) - 1]
			value := data.constants[int(member.value) - 1]
			if value.kind != .Integer ||
			   u64(value.text_off) + u64(value.text_len) > u64(len(data.pool)) {return .Dangling_Reference}
			if !first {
				if error := retained_typeid_append(buffer, ","); error != .None {return error}
			}
			first = false
			if error := retained_typeid_append(buffer, pool_text(data, symbol.name_off, symbol.name_len)); error != .None {return error}
			if error := retained_typeid_append(buffer, "="); error != .None {return error}
			if error := retained_typeid_append(buffer, pool_text(data, value.text_off, value.text_len)); error != .None {return error}
		}
		return retained_typeid_append(buffer, "}")
	case .Union:
		if !info.retained_union {return .Uncovered_Construct}
		if error := retained_typeid_append(buffer, "union"); error != .None {return error}
		if info.retained_union_nil == .No_Nil {
			if error := retained_typeid_append(buffer, "#no_nil"); error != .None {return error}
		} else if info.retained_union_nil == .Shared_Nil {
			if error := retained_typeid_append(buffer, "#shared_nil"); error != .None {return error}
		}
		if info.retained_union_align != 0 {
			if error := retained_typeid_append(buffer, "#align("); error != .None {return error}
			if error := retained_typeid_number(buffer, info.retained_union_align); error != .None {return error}
			if error := retained_typeid_append(buffer, ")"); error != .None {return error}
		}
		if error := retained_typeid_append(buffer, "{"); error != .None {return error}
		first := true
		for symbol in data.symbols {
			if symbol.scope != info.members {continue}
			if !first {
				if error := retained_typeid_append(buffer, ","); error != .None {return error}
			}
			first = false
			if error := retained_typeid_write(data, symbol.type, buffer, depth + 1); error != .None {return error}
		}
		return retained_typeid_append(buffer, "}")
	case .Bit_Set:
		if !info.retained_bit_set {return .Uncovered_Construct}
		if error := retained_typeid_append(buffer, "bit_set["); error != .None {return error}
		if info.retained_bit_set_range {
			if error := retained_typeid_signed(buffer, info.retained_bit_set_lower); error != .None {return error}
			if error := retained_typeid_append(buffer, "..="); error != .None {return error}
			if error := retained_typeid_write(data, info.elem_a, buffer, depth + 1); error != .None {return error}
			if error := retained_typeid_append(buffer, "("); error != .None {return error}
			if error := retained_typeid_signed(buffer, info.retained_bit_set_upper); error != .None {return error}
			if error := retained_typeid_append(buffer, ")"); error != .None {return error}
		} else {
			if error := retained_typeid_write(data, info.elem_a, buffer, depth + 1); error != .None {return error}
		}
		if info.elem_b != 0 {
			if error := retained_typeid_append(buffer, ";"); error != .None {return error}
			if error := retained_typeid_write(data, info.elem_b, buffer, depth + 1); error != .None {return error}
		}
		return retained_typeid_append(buffer, "]")
	case .Bit_Field:
		if error := retained_typeid_append(buffer, "bit_field"); error != .None {return error}
		if error := retained_typeid_write(data, info.elem_a, buffer, depth + 1); error != .None {return error}
		if error := retained_typeid_append(buffer, " {"); error != .None {return error}
		first := true
		for field in data.bit_fields {
			if field.owner != canonical {continue}
			if field.symbol == 0 || u64(field.symbol) > u64(len(data.symbols)) {return .Dangling_Reference}
			symbol := data.symbols[int(field.symbol) - 1]
			if !first {
				if error := retained_typeid_append(buffer, ","); error != .None {return error}
			}
			first = false
			if error := retained_typeid_append(buffer, member_name(data, symbol)); error != .None {return error}
			if error := retained_typeid_append(buffer, ":"); error != .None {return error}
			if error := retained_typeid_write(data, symbol.type, buffer, depth + 1); error != .None {return error}
			if error := retained_typeid_append(buffer, "|"); error != .None {return error}
			if error := retained_typeid_number(buffer, u64(field.bits)); error != .None {return error}
		}
		return retained_typeid_append(buffer, " }")
	case .Proc:
		if !info.retained_proc {return .Uncovered_Construct}
		convention, convention_ok := conv_canonical(data, info.conv_off, info.conv_len)
		if !convention_ok {return .Dangling_Reference}
		if error := retained_typeid_append(buffer, "proc"); error != .None {return error}
		if convention != "" {
			if error := retained_typeid_append(buffer, "\""); error != .None {return error}
			if error := retained_typeid_append(buffer, convention); error != .None {return error}
			if error := retained_typeid_append(buffer, "\""); error != .None {return error}
		}
		if error := retained_typeid_parameters(data, info.params, info, false, buffer, depth); error != .None {return error}
		if info.elem_a != 0 {
			if error := retained_typeid_append(buffer, "->"); error != .None {return error}
			if error := retained_typeid_parameters(data, info.results, info, true, buffer, depth); error != .None {return error}
		}
		if info.retained_proc_diverging {
			if error := retained_typeid_append(buffer, "!"); error != .None {return error}
		}
		if info.retained_proc_optional {
			if error := retained_typeid_append(buffer, "#optional_ok"); error != .None {return error}
		}
		return .None
	case .Tuple:
		elements, tuple_valid := retained_tuple_range(data, canonical)
		if !tuple_valid {return .Uncovered_Construct}
		if error := retained_typeid_append(buffer, "params("); error != .None {return error}
		for element, index in elements {
			if u64(element.name_off) + u64(element.name_len) > u64(len(data.pool)) {return .Dangling_Reference}
			if index != 0 {
				if error := retained_typeid_append(buffer, ","); error != .None {return error}
			}
			if error := retained_typeid_append(buffer, pool_text(data, element.name_off, element.name_len)); error != .None {
				return error
			}
			if error := retained_typeid_append(buffer, ":"); error != .None {return error}
			if error := retained_typeid_write(data, element.type, buffer, depth + 1); error != .None {return error}
		}
		return retained_typeid_append(buffer, ")")
	case .Struct:
		if info.retained_soa {
			prefix := "#soa[" if !info.retained_soa_slice && !info.retained_soa_dynamic else
			          "#soa[]" if info.retained_soa_slice else "#soa[dynamic]"
			if error := retained_typeid_append(buffer, prefix); error != .None {return error}
			if !info.retained_soa_slice && !info.retained_soa_dynamic {
				if error := retained_typeid_number(buffer, info.count); error != .None {return error}
				if error := retained_typeid_append(buffer, "]"); error != .None {return error}
			}
			return retained_typeid_write(data, info.elem_a, buffer, depth + 1)
		}
		if error := retained_typeid_append(buffer, "struct"); error != .None {return error}
		if info.retained_struct_packed {
			if error := retained_typeid_append(buffer, "#packed"); error != .None {return error}
		}
		if info.retained_struct_raw_union {
			if error := retained_typeid_append(buffer, "#raw_union"); error != .None {return error}
		}
		if info.retained_struct_all_or_none {
			if error := retained_typeid_append(buffer, "#all_or_none"); error != .None {return error}
		}
		minimum, maximum := retained_field_alignment(data, canonical)
		if minimum != 0 {
			if error := retained_typeid_append(buffer, "#min_field_align("); error != .None {return error}
			if error := retained_typeid_number(buffer, minimum); error != .None {return error}
			if error := retained_typeid_append(buffer, ")"); error != .None {return error}
		}
		if maximum != 0 {
			if error := retained_typeid_append(buffer, "#max_field_align("); error != .None {return error}
			if error := retained_typeid_number(buffer, maximum); error != .None {return error}
			if error := retained_typeid_append(buffer, ")"); error != .None {return error}
		}
		if info.retained_struct_align != 0 {
			if error := retained_typeid_append(buffer, "#align("); error != .None {return error}
			if error := retained_typeid_number(buffer, info.retained_struct_align); error != .None {return error}
			if error := retained_typeid_append(buffer, ")"); error != .None {return error}
		}
		if error := retained_typeid_append(buffer, "{"); error != .None {return error}
		first := true
		for symbol, index in data.symbols {
			if symbol.scope != info.members {continue}
			id := Symbol_ID(index + 1)
			if !first {
				if error := retained_typeid_append(buffer, ","); error != .None {return error}
			}
			first = false
			using_field := retained_field_using_target(data, info.members, id) != 0
			if using_field || retained_field_subtype(data, id) {
				if error := retained_typeid_append(buffer, "#subtype "); error != .None {return error}
			}
			if using_field {
				if error := retained_typeid_append(buffer, "using "); error != .None {return error}
			}
			if error := retained_typeid_append(buffer, member_name(data, symbol)); error != .None {return error}
			if error := retained_typeid_append(buffer, ":"); error != .None {return error}
			if error := retained_typeid_write(data, symbol.type, buffer, depth + 1); error != .None {return error}
			tag := retained_field_tag_text(data, id)
			if len(tag) != 0 {
				if error := retained_typeid_quote(buffer, tag); error != .None {return error}
			}
		}
		return retained_typeid_append(buffer, "}")
	case:
		return .Uncovered_Construct
	}
}

@(private="package")
retained_typeid_rotate :: proc "contextless" (value: u64, bits: uint) -> u64 {
	return (value << bits) | (value >> (64 - bits))
}

@(private="package")
retained_typeid_round :: proc "contextless" (v: ^[4]u64) {
	v[0] += v[1]
	v[1] = retained_typeid_rotate(v[1], 13) ~ v[0]
	v[0] = retained_typeid_rotate(v[0], 32)
	v[2] += v[3]
	v[3] = retained_typeid_rotate(v[3], 16) ~ v[2]
	v[0] += v[3]
	v[3] = retained_typeid_rotate(v[3], 21) ~ v[0]
	v[2] += v[1]
	v[1] = retained_typeid_rotate(v[1], 17) ~ v[2]
	v[2] = retained_typeid_rotate(v[2], 32)
}

@(private="package", require_results)
retained_typeid_hash :: proc "contextless" (text: []u8, webkit: bool) -> u64 {
	key0, key1 := u64(0xa6592ea25e04ac3c), u64(0xba3cba04ed28a9ae)
	v := [4]u64{
		0x736f6d6570736575 ~ key0, 0x646f72616e646f6d ~ key1,
		0x6c7967656e657261 ~ key0, 0x7465646279746573 ~ key1,
	}
	at := 0
	for at + 8 <= len(text) {
		word: u64
		for i in 0..<8 {word |= u64(text[at + i]) << uint(i * 8)}
		v[3] ~= word
		for _ in 0..<2 {retained_typeid_round(&v)}
		v[0] ~= word
		at += 8
	}
	last := u64(len(text) & 255) << 56
	for i in 0..<len(text) - at {last |= u64(text[at + i]) << uint(i * 8)}
	v[3] ~= last
	for _ in 0..<2 {retained_typeid_round(&v)}
	v[0] ~= last
	v[2] ~= 255
	for _ in 0..<4 {retained_typeid_round(&v)}
	value := v[0] ~ v[1] ~ v[2] ~ v[3]
	if webkit {value &= 0x7fffffffffffffff}
	return value if value != 0 else 1
}

@(private="package")
Retained_Typeid_Encoding :: enum {
	Unknown,
	Canonical_SipHash24,
}

@(private="package", require_results)
retained_typeid_value :: proc(artifact: Artifact, type: Type_ID, encoding: Retained_Typeid_Encoding, webkit: bool, scratch: mem.Allocator) -> (u64, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	if scratch.procedure == nil {return 0, .Invalid_Allocator}
	if _, identity_error := type_identity(artifact, type); identity_error != .None {return 0, identity_error}
	if encoding != .Canonical_SipHash24 {return 0, .Uncovered_Construct}
	path: [65]Type_ID
	if !retained_type_proven(data, type, &path, 0) {return 0, .Uncovered_Construct}
	buffer := make([dynamic]u8, 0, 0, scratch)
	defer delete(buffer)
	if write_error := retained_typeid_write(data, type, &buffer, 0); write_error != .None {return 0, write_error}
	return retained_typeid_hash(buffer[:], webkit), .None
}
