package semantic

import "../source"
import "../target"
import "core:mem"

@(private="package", require_results)
retained_enum_base :: proc(artifact: Artifact, base: Type_ID, description: target.Description) -> (Exact_Type, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	current := base
	for _ in 0..=len(data.types) {
		id, identity_error := type_identity(artifact, current)
		if identity_error != .None {return {}, identity_error}
		info := data.types[int(id) - 1]
		if info.kind == .Distinct {
			if info.elem_a == 0 {return {}, .Invalid_Type}
			current = info.elem_a
			continue
		}
		kind := retained_legacy_basic(info)
		signed := false
		#partial switch kind {
		case .I8, .I16, .I32, .I64, .Rune, .Int, .I16le, .I32le, .I64le, .I16be, .I32be, .I64be:
			signed = true
		case .U8, .U16, .U32, .U64, .Byte, .Uint, .Uintptr, .U16le, .U32le, .U64le, .U16be, .U32be, .U64be:
		case:
			return {}, .Invalid_Kind
		}
		extent := target.basic_layout(description, kind)
		if extent.size != 1 && extent.size != 2 && extent.size != 4 && extent.size != 8 {
			return {}, .Invalid_Kind
		}
		return Exact_Type{kind = .Int if signed else .Uint, size_bytes = extent.size, signed = signed}, .None
	}
	return {}, .Invalid_Type
}

@(private="package", require_results)
retained_enum_type :: proc(artifact: Artifact, members: Scope_ID, base: Type_ID, description: target.Description) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if members == 0 || u64(members) > u64(len(data.scopes)) {return 0, .Invalid_Scope}
	if data.scopes[int(members) - 1].kind != .Block {return 0, .Invalid_Scope}
	for symbol in data.symbols {
		if symbol.scope == members {return 0, .Invalid_Scope}
	}
	for info in data.types {
		if info.members == members || info.params == members || info.results == members {return 0, .Invalid_Scope}
	}
	base_type, base_error := retained_enum_base(artifact, base, description)
	if base_error != .None {return 0, base_error}
	return append_type(data, Type_Info{kind = .Enum, elem_a = base, members = members, retained_enum = true, enum_base_size = base_type.size_bytes})
}

@(private="package", require_results)
retained_enum_underlying :: proc(data: ^Artifact_Data, id: Type_ID) -> (Type_ID, bool) {
	current := id
	for _ in 0..=len(data.types) {
		canonical, ok := canonical_id(data, current)
		if !ok {return 0, false}
		info := data.types[int(canonical) - 1]
		if info.kind != .Distinct {return canonical, true}
		current = info.elem_a
	}
	return 0, false
}

@(private="package", require_results)
retained_enum_add :: proc(artifact: Artifact, enum_type, value_type: Type_ID, name: string, value: Exact_Value, implicit: bool, span: source.Span, description: target.Description, scratch: mem.Allocator) -> (Symbol_ID, Error) {
	return retained_enum_add_field(artifact, enum_type, value_type, name, value, implicit, span, description, scratch, !is_blank(name))
}

@(private="package", require_results)
retained_enum_add_synthetic :: proc(artifact: Artifact, enum_type, value_type: Type_ID, name: string, value: Exact_Value, span: source.Span, description: target.Description, scratch: mem.Allocator) -> (Symbol_ID, Error) {
	return retained_enum_add_field(artifact, enum_type, value_type, name, value, false, span, description, scratch, true)
}

@(private="package", require_results)
retained_enum_add_field :: proc(artifact: Artifact, enum_type, value_type: Type_ID, name: string, value: Exact_Value, implicit: bool, span: source.Span, description: target.Description, scratch: mem.Allocator, member: bool) -> (Symbol_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if scratch.procedure == nil {return 0, .Invalid_Allocator}
	if enum_type == 0 || u64(enum_type) > u64(len(data.types)) {return 0, .Invalid_Type}
	info := data.types[int(enum_type) - 1]
	if info.kind != .Enum || !info.retained_enum || info.enum_complete {return 0, .Invalid_Kind}
	if len(name) == 0 {return 0, .Invalid_Value}
	if info.enum_next_index == max(u32) {return 0, .Too_Large}
	constant_type := enum_type if value_type == 0 else value_type
	underlying, valid_type := retained_enum_underlying(data, constant_type)
	if !valid_type || underlying != enum_type {return 0, .Invalid_Type}
	if value.kind != .Integer && value.kind != .Rational && value.kind != .Float {return 0, .Invalid_Value}
	destination, base_error := retained_enum_base(artifact, info.elem_a, description)
	if base_error != .None {return 0, base_error}
	if destination.size_bytes != info.enum_base_size {return 0, .Invalid_Value}
	if implicit {
		if value.kind != .Integer {return 0, .Invalid_Value}
		text := value.components[0].text
		if len(text) == 0 {return 0, .Invalid_Value}
		if text[0] != '-' {
			destination.kind = .Uint
			destination.signed = false
		}
	}
	buffer: [32]u8
	converted, convert_error := exact_convert(value, destination, buffer[:], scratch)
	if convert_error != .None {return 0, convert_error}
	text := converted.components[0].text
	if member {
		for symbol in data.symbols {
			if symbol.scope == info.members && pool_text(data, symbol.name_off, symbol.name_len) == name {return 0, .Invalid_Value}
		}
	}
	new_min, new_max := info.enum_min == 0, info.enum_max == 0
	if member && info.enum_min != 0 {
		minimum := data.constants[int(info.enum_min) - 1]
		order, compare_error := const_cmp(text, pool_text(data, minimum.text_off, minimum.text_len), scratch)
		if compare_error != .None {return 0, compare_error}
		new_min = order < 0
		maximum := data.constants[int(info.enum_max) - 1]
		order, compare_error = const_cmp(text, pool_text(data, maximum.text_off, maximum.text_len), scratch)
		if compare_error != .None {return 0, compare_error}
		new_max = order > 0
	}
	name_copy: []u8
	if member {
		name_copy = make([]u8, len(name), scratch)
		if name_copy == nil {return 0, .Allocation_Failed}
		copy(name_copy, name)
	}
	defer if name_copy != nil {delete(name_copy, scratch)}
	if len(name_copy) > max(int) - len(text) {return 0, .Too_Large}
	pool_extra := len(text) + len(name_copy)
	if u64(len(data.pool)) + u64(pool_extra) > u64(max(u32)) ||
	   u64(len(data.constants)) >= u64(max(u32)) ||
	   member && (u64(len(data.symbols)) >= u64(max(u32)) || u64(len(data.enum_values)) >= u64(max(u32))) {
		return 0, .Too_Large
	}
	if member {
		if index_error := scope_name_prepare(data, info.members, string(name_copy)); index_error != .None {
			return 0, index_error
		}
	}
	if reserve(&data.pool, len(data.pool) + pool_extra) != nil ||
	   reserve(&data.constants, len(data.constants) + 1) != nil ||
	   member && (reserve(&data.symbols, len(data.symbols) + 1) != nil ||
	              reserve(&data.previous_symbol, len(data.previous_symbol) + 1) != nil ||
	              reserve(&data.enum_values, len(data.enum_values) + 1) != nil) {
		return 0, .Allocation_Failed
	}
	text_offset := u32(len(data.pool))
	append(&data.pool, text)
	append(&data.constants, Constant{type = constant_type, kind = .Integer, text_off = text_offset, text_len = u32(len(text))})
	constant := Constant_ID(len(data.constants))
	symbol := Symbol_ID(0)
	if member {
		name_offset := u32(len(data.pool))
		append(&data.pool, string(name_copy))
		append(&data.symbols, Symbol{name_off = name_offset, name_len = u32(len(name_copy)), scope = info.members, kind = .Constant, type = constant_type, span = span})
		artifact_index_last_symbol(data, info.members)
		symbol = Symbol_ID(len(data.symbols))
		append(&data.enum_values, Enum_Value{enum_type, symbol, constant})
	}
	entry := &data.types[int(enum_type) - 1]
	if member && new_min {entry.enum_min, entry.enum_min_index = constant, info.enum_next_index}
	if member && new_max {entry.enum_max, entry.enum_max_index = constant, info.enum_next_index}
	entry.enum_last = constant
	entry.enum_next_index += 1
	return symbol, .None
}

@(private="package", require_results)
retained_enum_finish :: proc(artifact: Artifact, enum_type: Type_ID) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if enum_type == 0 || u64(enum_type) > u64(len(data.types)) {return .Invalid_Type}
	entry := &data.types[int(enum_type) - 1]
	if entry.kind != .Enum || !entry.retained_enum || entry.enum_complete {return .Invalid_Kind}
	entry.enum_complete = true
	return .None
}

@(private="package", require_results)
retained_enum_equal :: proc "contextless" (data: ^Artifact_Data, a_id, b_id: Type_ID, a, b: Type_Info) -> bool {
	if !a.retained_enum || !b.retained_enum || !a.enum_complete || !b.enum_complete ||
	   a.enum_min_index != b.enum_min_index || a.enum_max_index != b.enum_max_index ||
	   !operands_equal(data, a.elem_a, b.elem_a) {
		return false
	}
	ai, bi := 0, 0
	for {
		for ai < len(data.enum_values) && data.enum_values[ai].owner != a_id {ai += 1}
		for bi < len(data.enum_values) && data.enum_values[bi].owner != b_id {bi += 1}
		if ai == len(data.enum_values) || bi == len(data.enum_values) {
			return ai == len(data.enum_values) && bi == len(data.enum_values)
		}
		left, right := data.enum_values[ai], data.enum_values[bi]
		if left.symbol == 0 || right.symbol == 0 ||
		   u64(left.symbol) > u64(len(data.symbols)) || u64(right.symbol) > u64(len(data.symbols)) ||
		   left.value == 0 || right.value == 0 ||
		   u64(left.value) > u64(len(data.constants)) || u64(right.value) > u64(len(data.constants)) {
			return false
		}
		ls, rs := data.symbols[int(left.symbol) - 1], data.symbols[int(right.symbol) - 1]
		lc, rc := data.constants[int(left.value) - 1], data.constants[int(right.value) - 1]
		if pool_text(data, ls.name_off, ls.name_len) != pool_text(data, rs.name_off, rs.name_len) ||
		   pool_text(data, lc.text_off, lc.text_len) != pool_text(data, rc.text_off, rc.text_len) {
			return false
		}
		ai += 1
		bi += 1
	}
}

@(private="package", require_results)
retained_enum_member :: proc(artifact: Artifact, enum_type: Type_ID, name: string) -> (Symbol_ID, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	underlying, valid := retained_enum_underlying(data, enum_type)
	if !valid {return 0, .Invalid_Type}
	info := data.types[int(underlying) - 1]
	if info.kind != .Enum || !info.retained_enum || !info.enum_complete {return 0, .Invalid_Kind}
	if is_blank(name) || len(name) == 0 {return 0, .Unresolved}
	symbol := scope_member(data, info.members, name, false)
	if symbol == 0 {return 0, .Unresolved}
	for row in data.enum_values {
		if row.owner == underlying && row.symbol == symbol {return symbol, .None}
	}
	return 0, .Unresolved
}

@(private="package", require_results)
retained_enum_member_exact :: proc(checker: Retained_Checker, enum_type: Type_ID, symbol: Symbol_ID, allow_incomplete := false) -> (Exact_ID, Error) {
	if checker == nil {return 0, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	underlying, valid := retained_enum_underlying(artifact, enum_type)
	if !valid {return 0, .Invalid_Type}
	info := artifact.types[int(underlying) - 1]
	if info.kind != .Enum || !info.retained_enum || !info.enum_complete && !allow_incomplete {return 0, .Invalid_Kind}
	for row in artifact.enum_values {
		if row.owner != underlying || row.symbol != symbol {continue}
		if row.value == 0 || u64(row.value) > u64(len(artifact.constants)) {return 0, .Dangling_Reference}
		for prior, index in data.values {
			if prior.symbol == symbol {return Exact_ID(index + 1), .None}
		}
		constant := artifact.constants[int(row.value) - 1]
		text := pool_text(artifact, constant.text_off, constant.text_len)
		value := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}}
		return retained_store_exact(data, symbol, value)
	}
	return 0, .Invalid_Symbol
}

@(private="package", require_results)
retained_pending_enum_member :: proc(checker: Retained_Checker, symbol: Symbol_ID) -> (Retained_Operand, bool, Error) {
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, false, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return {}, false, .Invalid_Symbol}
	member := artifact.symbols[int(symbol) - 1]
	if member.kind != .Constant || member.type == 0 || u64(member.type) > u64(len(artifact.types)) {return {}, false, .None}
	info := artifact.types[int(member.type) - 1]
	if info.kind != .Enum || !info.retained_enum || info.enum_complete || member.scope != info.members {
		return {}, false, .None
	}
	for row in artifact.enum_values {
		if row.symbol != symbol || row.owner != member.type {continue}
		if row.value == 0 || u64(row.value) > u64(len(artifact.constants)) {return {}, false, .Invalid_Value}
		constant := artifact.constants[int(row.value) - 1]
		if constant.type != row.owner || constant.kind != .Integer {return {}, false, .Invalid_Value}
		exact, exact_error := retained_enum_member_exact(checker, row.owner, symbol, true)
		if exact_error != .None {return {}, false, exact_error}
		return {mode = .Constant, type = row.owner, symbol = symbol, exact = exact}, true, .None
	}
	return {}, false, .None
}
