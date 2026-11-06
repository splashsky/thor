package semantic

import "../source"
import "../target"

@(private="package")
Retained_Bit_Field :: struct {
	name: string,
	type: Type_ID,
	bits: u64,
	span: source.Span,
}

@(private="package")
Retained_Bit_Field_Entry :: struct {
	owner: Type_ID,
	symbol: Symbol_ID,
	offset: u64,
	bits: u8,
}

@(private="package")
Retained_Bit_Field_Endian :: enum {
	Unknown,
	Native,
	Little,
	Big,
}

@(private="package", require_results)
retained_bit_field_backing_proven :: proc "contextless" (data: ^Artifact_Data, backing: Type_ID) -> bool {
	current := backing
	array_allowed := true
	for _ in 0..=len(data.types) {
		id, valid := canonical_id(data, current)
		if !valid {return false}
		info := data.types[int(id) - 1]
		if info.kind == .Distinct {
			current = info.elem_a
			continue
		}
		if info.kind == .Array && array_allowed {
			current = info.elem_a
			array_allowed = false
			continue
		}
		kind := retained_legacy_basic(info)
		return kind >= .I8 && kind <= .Uintptr || kind >= .I16le && kind <= .U128be
	}
	return false
}

@(private="package", require_results)
retained_bit_field_scalar :: proc(artifact: Artifact, type: Type_ID, allow_enum, allow_bool: bool) -> (target.Basic_Kind, Error) {
	base, error := retained_underlying_type(artifact, type)
	if error != .None {return .Invalid, error}
	info, info_error := type_info(artifact, base)
	if info_error != .None {return .Invalid, info_error}
	if info.kind == .Enum {
		if !allow_enum {return .Invalid, .Invalid_Kind}
		base, error = retained_underlying_type(artifact, info.elem_a)
		if error != .None {return .Invalid, error}
		info, info_error = type_info(artifact, base)
		if info_error != .None {return .Invalid, info_error}
	}
	kind := retained_legacy_basic(info)
	if kind >= .I8 && kind <= .Uintptr || kind >= .I16le && kind <= .U128be ||
	   allow_bool && kind >= .Bool && kind <= .B64 {
		return kind, .None
	}
	return .Invalid, .Invalid_Kind
}

@(private="package", require_results)
retained_bit_field_endian :: proc "contextless" (kind: target.Basic_Kind, size: u64) -> Retained_Bit_Field_Endian {
	if size < 2 || kind >= .Bool && kind <= .B64 {return .Unknown}
	if kind >= .I16le && kind <= .U128le {return .Little}
	if kind >= .I16be && kind <= .U128be {return .Big}
	return .Native
}

@(private="package", require_results)
retained_bit_field_type :: proc(artifact: Artifact, backing: Type_ID, fields: []Retained_Bit_Field, description: target.Description, tags: []string = nil) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if len(tags) != 0 && len(tags) != len(fields) {return 0, .Invalid_Value}
	if data.retained_layout_bound && data.retained_layout != description.layout {return 0, .Invalid_Kind}
	base, base_error := retained_underlying_type(artifact, backing)
	if base_error != .None {return 0, base_error}
	info, info_error := type_info(artifact, base)
	if info_error != .None {return 0, info_error}
	element := backing
	if info.kind == .Array {element = info.elem_a}
	backing_kind, backing_error := retained_bit_field_scalar(artifact, element, false, false)
	if backing_error != .None {return 0, backing_error}
	backing_size, _, extent_error := retained_type_extent(artifact, backing, description)
	if extent_error != .None {return 0, extent_error}
	element_size, _, element_error := retained_type_extent(artifact, element, description)
	if element_error != .None {return 0, element_error}
	if backing_size > max(u64) / 8 {return 0, .Overflow}
	backing_endian := retained_bit_field_endian(backing_kind, element_size)
	endian := Retained_Bit_Field_Endian.Unknown
	total: u64
	name_bytes: u64
	for field, i in fields {
		if len(field.name) == 0 {return 0, .Invalid_Value}
		if u64(len(field.name)) > u64(max(u32)) - name_bytes {return 0, .Too_Large}
		name_bytes += u64(len(field.name))
		if !is_blank(field.name) {
			for previous in fields[:i] {
				if previous.name == field.name {return 0, .Invalid_Value}
			}
		}
		kind, kind_error := retained_bit_field_scalar(artifact, field.type, true, true)
		if kind_error != .None {return 0, kind_error}
		size, _, size_error := retained_type_extent(artifact, field.type, description)
		if size_error != .None {return 0, size_error}
		if size == 0 || size > 8 || field.bits == 0 || field.bits > 64 || field.bits > size * 8 {
			return 0, .Invalid_Value
		}
		if total > backing_size * 8 || field.bits > backing_size * 8 - total {return 0, .Invalid_Value}
		total += field.bits
		field_endian := retained_bit_field_endian(kind, size)
		if field_endian != .Unknown && field_endian != backing_endian && size > 1 && element_size > 1 {
			return 0, .Invalid_Value
		}
		if endian == .Unknown {endian = field_endian} else if field_endian != .Unknown && field_endian != endian && size > 1 {
			return 0, .Invalid_Value
		}
	}
	tag_count := 0
	for tag in tags {
		if u64(len(tag)) > u64(max(u32)) - name_bytes {return 0, .Too_Large}
		name_bytes += u64(len(tag))
		if len(tag) != 0 {tag_count += 1}
	}
	if len(fields) > max(int) - len(data.bit_fields) || len(fields) > max(int) - len(data.symbols) ||
	   tag_count > max(int) - len(data.field_tags) ||
	   u64(len(data.bit_fields)) + u64(len(fields)) > u64(max(u32)) ||
	   u64(len(data.symbols)) + u64(len(fields)) > u64(max(u32)) ||
	   u64(len(data.pool)) + name_bytes > u64(max(u32)) ||
	   name_bytes > u64(max(int) - len(data.pool)) ||
	   u64(len(data.scopes)) >= u64(max(u32)) || u64(len(data.types)) >= u64(max(u32)) {
		return 0, .Too_Large
	}
	if reserve(&data.bit_fields, len(data.bit_fields) + len(fields)) != nil ||
	   reserve(&data.field_tags, len(data.field_tags) + tag_count) != nil ||
	   reserve(&data.symbols, len(data.symbols) + len(fields)) != nil ||
	   reserve(&data.pool, len(data.pool) + int(name_bytes)) != nil ||
	   reserve(&data.scopes, len(data.scopes) + 1) != nil ||
	   !retained_reserve(&data.types, len(data.types) + 1) {return 0, .Allocation_Failed}
	members, scope_error := artifact_scope(artifact, 0, .Block)
	if scope_error != .None {return 0, scope_error}
	id, type_error := append_type(data, Type_Info{kind = .Bit_Field, elem_a = backing, members = members})
	if type_error != .None {return 0, type_error}
	offset := u64(0)
	for field, index in fields {
		symbol, symbol_error := artifact_symbol(artifact, field.name, members, .Variable, field.type, false, field.span)
		if symbol_error != .None {return 0, symbol_error}
		if len(tags) != 0 {
			tag_error := retained_field_tag_set(artifact, symbol, tags[index])
			if tag_error != .None {return 0, tag_error}
		}
		append(&data.bit_fields, Retained_Bit_Field_Entry{owner = id, symbol = symbol, offset = offset, bits = u8(field.bits)})
		offset += field.bits
	}
	data.retained_layout, data.retained_layout_bound = description.layout, true
	return id, .None
}

@(private="package", require_results)
retained_bit_field_equal :: proc "contextless" (data: ^Artifact_Data, a_id, b_id: Type_ID, a, b: Type_Info, shape: bool) -> bool {
	if !operands_equal(data, a.elem_a, b.elem_a) {return false}
	ai, bi := 0, 0
	for {
		for ai < len(data.bit_fields) && data.bit_fields[ai].owner != a_id {ai += 1}
		for bi < len(data.bit_fields) && data.bit_fields[bi].owner != b_id {bi += 1}
		if ai == len(data.bit_fields) || bi == len(data.bit_fields) {
			return ai == len(data.bit_fields) && bi == len(data.bit_fields)
		}
		left, right := data.bit_fields[ai], data.bit_fields[bi]
		if left.symbol == 0 || right.symbol == 0 ||
		   u64(left.symbol) > u64(len(data.symbols)) || u64(right.symbol) > u64(len(data.symbols)) ||
		   left.bits != right.bits || left.offset != right.offset {return false}
		ls, rs := data.symbols[int(left.symbol) - 1], data.symbols[int(right.symbol) - 1]
		if member_name(data, ls) != member_name(data, rs) {return false}
		if shape {
			if !shape_equal(data, ls.type, rs.type) {return false}
		} else if !operands_equal(data, ls.type, rs.type) {
			return false
		}
		ai += 1
		bi += 1
	}
}

@(private="package", require_results)
retained_bit_field_member :: proc(artifact: Artifact, type: Type_ID, symbol: Symbol_ID) -> (u64, u8, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, 0, error}
	base, base_error := retained_underlying_type(artifact, type)
	if base_error != .None {return 0, 0, base_error}
	info := data.types[int(base) - 1]
	if info.kind != .Bit_Field {return 0, 0, .Invalid_Kind}
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {return 0, 0, .Invalid_Symbol}
	for field in data.bit_fields {
		if field.owner == base && field.symbol == symbol {return field.offset, field.bits, .None}
	}
	return 0, 0, .Unresolved
}
