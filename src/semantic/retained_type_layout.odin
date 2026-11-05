package semantic

import "../target"

@(private="package", require_results)
retained_field_alignment_set :: proc(artifact: Artifact, owner: Type_ID, minimum, maximum: u64) -> Error {
	if minimum == 0 && maximum == 0 {return .None}
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if owner == 0 || u64(owner) > u64(len(data.types)) || data.types[int(owner) - 1].kind != .Struct {
		return .Invalid_Type
	}
	for row in data.field_tags {
		if row.owner == owner {return .Invalid_Value}
	}
	if len(data.field_tags) == max(int) {return .Too_Large}
	if reserve(&data.field_tags, len(data.field_tags) + 1) != nil {return .Allocation_Failed}
	append(&data.field_tags, Retained_Field_Tag{owner = owner, min_align = minimum, max_align = maximum})
	return .None
}

@(private="package", require_results)
retained_field_alignment :: proc "contextless" (data: ^Artifact_Data, owner: Type_ID) -> (u64, u64) {
	for row in data.field_tags {
		if row.owner == owner {return row.min_align, row.max_align}
	}
	return 0, 0
}

@(private="package", require_results)
retained_layout_round :: proc "contextless" (value, alignment: u64) -> (u64, Error) {
	if alignment == 0 {return 0, .Invalid_Kind}
	remainder := value % alignment
	if remainder == 0 {return value, .None}
	add := alignment - remainder
	if value > max(u64) - add {return 0, .Overflow}
	return value + add, .None
}

@(private="package", require_results)
retained_layout_add :: proc "contextless" (a, b: u64) -> (u64, Error) {
	if a > max(u64) - b {return 0, .Overflow}
	return a + b, .None
}

@(private="package", require_results)
retained_layout_clamp :: proc "contextless" (value, minimum, maximum: u64) -> u64 {
	result := value
	if minimum != 0 && result < minimum {result = minimum}
	if maximum != 0 && result > maximum {result = maximum}
	return result
}

// Returns byte size and alignment for a retained type on the supplied target.
@(require_results)
retained_type_extent :: proc "contextless" (artifact: Artifact, id: Type_ID, description: target.Description) -> (u64, u64, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, 0, error}
	return retained_layout_extent(data, id, description, 0)
}

@(private="package", require_results)
retained_layout_extent :: proc "contextless" (data: ^Artifact_Data, id: Type_ID, description: target.Description, depth: int) -> (u64, u64, Error) {
	if data.retained_layout_bound && data.retained_layout != description.layout {return 0, 0, .Invalid_Kind}
	if id == 0 || u64(id) > u64(len(data.types)) {return 0, 0, .Invalid_Type}
	if depth >= 64 {return 0, 0, .Invalid_Type}
	info := data.types[int(id) - 1]
	if info.kind == .Alias || info.kind == .Distinct {
		current := id
		for _ in 0..=len(data.types) {
			if current == 0 || u64(current) > u64(len(data.types)) {return 0, 0, .Invalid_Type}
			nested := data.types[int(current) - 1]
			if nested.kind != .Alias && nested.kind != .Distinct {
				return retained_layout_extent(data, current, description, depth)
			}
			current = nested.elem_a
		}
		return 0, 0, .Invalid_Type
	}
	basic := retained_legacy_basic(info)
	if info.kind == .Pointer || info.kind == .Multi_Pointer || info.kind == .Proc {
		basic = .Rawptr
	}
	if basic != .Invalid {
		layout := target.basic_layout(description, basic)
		if layout.size == 0 && layout.align == 0 {return 0, 0, .Invalid_Kind}
		return u64(layout.size), u64(layout.align), .None
	}
	#partial switch info.kind {
	case .Enum, .Bit_Field:
		return retained_layout_extent(data, info.elem_a, description, depth + 1)
	case .Array, .Enumerated_Array, .Fixed_Dynamic_Array, .SIMD, .Matrix:
		size, alignment, error := retained_layout_extent(data, info.elem_a, description, depth + 1)
		if error != .None {return 0, 0, error}
		element_size := size
		count := info.count
		if info.kind == .Matrix {
			if info.rows != 0 && size > max(u64) / info.rows {return 0, 0, .Overflow}
			size *= info.rows
			count = info.cols
			if info.retained_matrix {
				limit := u64(description.layout.max_simd_align)
				if limit == 0 {return 0, 0, .Invalid_Kind}
				alignment = min(alignment, limit)
			}
		}
		if count != 0 && size > max(u64) / count {return 0, 0, .Overflow}
		size *= count
		if info.kind == .SIMD {
			limit := u64(description.layout.max_simd_align)
			if limit == 0 || element_size == 0 {return 0, 0, .Invalid_Kind}
			alignment = 1
			for alignment < size && alignment < limit {alignment *= 2}
			alignment = min(alignment, limit)
		} else if info.kind == .Fixed_Dynamic_Array {
			word := u64(description.layout.int_size)
			if word == 0 {return 0, 0, .Invalid_Kind}
			size, error = retained_layout_round(size, word)
			if error != .None {return 0, 0, error}
			if size > max(u64) - word {return 0, 0, .Overflow}
			alignment = max(alignment, word)
			size, error = retained_layout_round(size + word, alignment)
			if error != .None {return 0, 0, error}
		}
		return size, alignment, .None
	case .Slice, .Dynamic_Array, .SOA_Pointer:
		word, pointer := u64(description.layout.int_size), u64(description.layout.pointer_size)
		if word == 0 || pointer == 0 {return 0, 0, .Invalid_Kind}
		if info.kind == .Dynamic_Array {return 3 * word + 2 * pointer, word, .None}
		return 2 * word, word, .None
	case .Map:
		pointer := u64(description.layout.pointer_size)
		if pointer == 0 {return 0, 0, .Invalid_Kind}
		return 4 * pointer, pointer, .None
	case .Bit_Set:
		if info.elem_b != 0 {return retained_layout_extent(data, info.elem_b, description, depth + 1)}
		kind := target.Basic_Kind.Invalid
		switch {
		case info.count <= 8: kind = .U8
		case info.count <= 16: kind = .U16
		case info.count <= 32: kind = .U32
		case info.count <= 64: kind = .U64
		case info.count <= 128: kind = .U128
		case: return 0, 0, .Too_Small
		}
		layout := target.basic_layout(description, kind)
		if layout.size == 0 && layout.align == 0 {return 0, 0, .Invalid_Kind}
		return u64(layout.size), u64(layout.align), .None
	case .Tuple:
		elements, ok := retained_tuple_range(data, id)
		if !ok {return 0, 0, .Dangling_Reference}
		size, alignment := u64(0), u64(1)
		for element in elements {
			field_size, field_align, error := retained_layout_extent(data, element.type, description, depth + 1)
			if error != .None {return 0, 0, error}
			size, error = retained_layout_round(size, field_align)
			if error != .None {return 0, 0, error}
			if size > max(u64) - field_size {return 0, 0, .Overflow}
			size += field_size
			alignment = max(alignment, field_align)
		}
		rounded, error := retained_layout_round(size, alignment)
		return rounded, alignment, error
	case .Struct:
		if !info.retained_struct {return 0, 0, .Invalid_Kind}
		minimum, maximum := retained_field_alignment(data, id)
		size, alignment := u64(0), u64(1)
		for symbol in data.symbols {
			if symbol.scope != info.members || symbol.kind != .Variable {continue}
			field_size, field_align, error := retained_layout_extent(data, symbol.type, description, depth + 1)
			if error != .None {return 0, 0, error}
			if info.retained_struct_packed {field_align = 1} else {
				field_align = retained_layout_clamp(field_align, minimum, maximum)
			}
			alignment = max(alignment, field_align)
			if info.retained_struct_raw_union {
				size = max(size, field_size)
			} else {
				size, error = retained_layout_round(size, field_align)
				if error != .None {return 0, 0, error}
				if size > max(u64) - field_size {return 0, 0, .Overflow}
				size += field_size
			}
		}
		if !info.retained_struct_packed {
			alignment = retained_layout_clamp(alignment, minimum, maximum)
		}
		if info.retained_struct_align != 0 {alignment = info.retained_struct_align}
		rounded, error := retained_layout_round(size, alignment)
		return rounded, alignment, error
	case .Union:
		if !info.retained_union {return 0, 0, .Invalid_Kind}
		size, alignment, count := u64(0), u64(1), 0
		single_pointer := false
		for symbol in data.symbols {
			if symbol.scope != info.members || symbol.kind != .Variable || member_name(data, symbol) != "" {continue}
			field_size, field_align, error := retained_layout_extent(data, symbol.type, description, depth + 1)
			if error != .None {return 0, 0, error}
			size, alignment = max(size, field_size), max(alignment, field_align)
			count += 1
			single_pointer = retained_union_pointer_like(data, symbol.type)
		}
		if count == 0 {return 0, 1, .None}
		if info.retained_union_align != 0 {alignment = info.retained_union_align}
		if count == 1 && single_pointer {
			rounded, error := retained_layout_round(size, alignment)
			return rounded, alignment, error
		}
		limit := u64(description.layout.max_align)
		if limit == 0 {return 0, 0, .Invalid_Kind}
		tag := u64(1)
		if count >= 256 {tag = 2}
		if count >= 65536 {tag = 4}
		if u64(count) >= 4294967296 {tag = 8}
		tag = min(max(tag, alignment), min(limit, u64(8)))
		at, error := retained_layout_round(size, tag)
		if error != .None {return 0, 0, error}
		if at > max(u64) - tag {return 0, 0, .Overflow}
		result, result_error := retained_layout_round(at + tag, alignment)
		return result, alignment, result_error
	}
	return 0, 0, .Invalid_Kind
}

// Returns a retained struct field's byte offset on the supplied target.
@(require_results)
retained_field_offset :: proc "contextless" (artifact: Artifact, owner: Type_ID, symbol: Symbol_ID, description: target.Description) -> (u64, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	if data.retained_layout_bound && data.retained_layout != description.layout {return 0, .Invalid_Kind}
	if owner == 0 || u64(owner) > u64(len(data.types)) {return 0, .Invalid_Type}
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {return 0, .Invalid_Symbol}
	info := data.types[int(owner) - 1]
	if info.kind != .Struct || !info.retained_struct {return 0, .Invalid_Kind}
	if data.symbols[int(symbol) - 1].scope != info.members {return 0, .Invalid_Symbol}
	if info.retained_struct_raw_union {return 0, .None}
	minimum, maximum := retained_field_alignment(data, owner)
	offset: u64
	for field, index in data.symbols {
		if field.scope != info.members || field.kind != .Variable {continue}
		size, alignment, extent_error := retained_layout_extent(data, field.type, description, 0)
		if extent_error != .None {return 0, extent_error}
		if info.retained_struct_packed {alignment = 1} else {
			alignment = retained_layout_clamp(alignment, minimum, maximum)
		}
		offset, error = retained_layout_round(offset, alignment)
		if error != .None {return 0, error}
		if Symbol_ID(index + 1) == symbol {return offset, .None}
		if offset > max(u64) - size {return 0, .Overflow}
		offset += size
	}
	return 0, .Invalid_Symbol
}
