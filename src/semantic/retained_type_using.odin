package semantic

import "../source"
import "../target"
import "core:mem"

@(private="package")
Retained_Field_Step :: struct {
	symbol: Symbol_ID,
	array_index: int,
}

@(private="package")
Retained_Field_Selection :: struct {
	field: Symbol_ID,
	path: []Retained_Field_Step,
	offset: u64,
	indirect: bool,
	bit_offset: u64,
	bit_width: u8,
}

@(private="package")
Retained_Field_Frame :: struct {
	scope: Scope_ID,
	type: Type_ID,
	carrier: Symbol_ID,
	index: int,
	offset: u64,
	indirect: bool,
}

@(private="package", require_results)
retained_field_base :: proc "contextless" (data: ^Artifact_Data, id: Type_ID) -> (Type_ID, bool, Error) {
	current := id
	indirect := false
	for _ in 0..=len(data.types) {
		if current == 0 || u64(current) > u64(len(data.types)) {return 0, false, .Invalid_Type}
		info := data.types[int(current) - 1]
		if info.kind == .Alias || info.kind == .Distinct {
			current = info.elem_a
		} else if info.kind == .Pointer && !indirect {
			current = info.elem_a
			indirect = true
		} else {
			return current, indirect, .None
		}
	}
	return 0, false, .Invalid_Type
}

@(private="package", require_results)
retained_field_using_target :: proc "contextless" (data: ^Artifact_Data, scope: Scope_ID, symbol: Symbol_ID) -> Scope_ID {
	for edge in data.usings {
		if edge.scope == scope && edge.symbol == symbol {return edge.target}
	}
	return 0
}

@(private="package", require_results)
retained_struct_add_using :: proc(artifact: Artifact, scope: Scope_ID, symbol: Symbol_ID, span: source.Span) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {return .Invalid_Symbol}
	base, _, base_error := retained_field_base(data, data.symbols[int(symbol) - 1].type)
	if base_error != .None {return base_error}
	info := data.types[int(base) - 1]
	if info.retained_soa {return .Invalid_Kind}
	target_scope: Scope_ID
	#partial switch info.kind {
	case .Struct, .Bit_Field:
		target_scope = info.members
	case .Array:
		if info.count > 4 {return .Invalid_Kind}
		scope_error: Error
		target_scope, scope_error = artifact_scope(artifact, 0, .Block)
		if scope_error != .None {return scope_error}
		coordinates := [?]string{"x", "y", "z", "w"}
		colours := [?]string{"r", "g", "b", "a"}
		for i in 0..<int(info.count) {
			_, symbol_error := artifact_symbol(artifact, coordinates[i], target_scope, .Variable, info.elem_a, false, span)
			if symbol_error != .None {return symbol_error}
			_, colour_error := artifact_symbol(artifact, colours[i], target_scope, .Variable, info.elem_a, false, span)
			if colour_error != .None {return colour_error}
		}
	case:
		return .Invalid_Kind
	}
	if target_scope == 0 || target_scope == scope {return .Invalid_Kind}
	return artifact_using(artifact, scope, target_scope, symbol, span)
}

@(private="package", require_results)
retained_struct_using_names :: proc(artifact: Artifact, scope: Scope_ID, scratch: mem.Allocator) -> Error {
	data, data_error := artifact_data(artifact)
	if data_error != .None {return data_error}
	has_using := false
	for edge in data.usings {
		if edge.scope == scope {
			has_using = true
			break
		}
	}
	if !has_using {return .None}
	if scratch.procedure == nil {return .Invalid_Allocator}
	frames := make([dynamic]Retained_Field_Frame, 0, 0, scratch)
	defer delete(frames)
	seen := make([dynamic]Symbol_ID, 0, 0, scratch)
	defer delete(seen)
	if reserve(&frames, 1) != nil {return .Allocation_Failed}
	append(&frames, Retained_Field_Frame{scope = scope})
	for len(frames) != 0 {
		index := len(frames) - 1
		frame := &frames[index]
		for frame.index < len(data.symbols) && data.symbols[frame.index].scope != frame.scope {frame.index += 1}
		if frame.index == len(data.symbols) {
			resize(&frames, index)
			continue
		}
		id := Symbol_ID(frame.index + 1)
		symbol := data.symbols[frame.index]
		frame.index += 1
		if symbol.kind != .Variable {return .Invalid_Kind}
		name := member_name(data, symbol)
		if len(name) != 0 && !is_blank(name) {
			for previous in seen {
				if member_name(data, data.symbols[int(previous) - 1]) == name {return .Invalid_Kind}
			}
			if reserve(&seen, len(seen) + 1) != nil {return .Allocation_Failed}
			append(&seen, id)
		}
		target_scope := retained_field_using_target(data, frame.scope, id)
		if target_scope == 0 {continue}
		for active in frames {
			if active.scope == target_scope {return .Invalid_Kind}
		}
		if reserve(&frames, len(frames) + 1) != nil {return .Allocation_Failed}
		append(&frames, Retained_Field_Frame{scope = target_scope})
	}
	return .None
}

@(private="package", require_results)
retained_array_member_index :: proc "contextless" (name: string) -> (int, bool) {
	switch name {
	case "x", "r": return 0, true
	case "y", "g": return 1, true
	case "z", "b": return 2, true
	case "w", "a": return 3, true
	}
	return 0, false
}

@(private="package", require_results)
retained_lookup_field :: proc(artifact: Artifact, type: Type_ID, name: string, description: target.Description, scratch: mem.Allocator) -> (Retained_Field_Selection, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {return {}, data_error}
	if scratch.procedure == nil {return {}, .Invalid_Allocator}
	if data.retained_layout_bound && data.retained_layout != description.layout {return {}, .Invalid_Kind}
	if len(name) == 0 || is_blank(name) {return {}, .Unresolved}
	root, indirect, base_error := retained_field_base(data, type)
	if base_error != .None {return {}, base_error}
	info := data.types[int(root) - 1]
	if info.kind != .Struct && info.kind != .Bit_Field {return {}, .Invalid_Kind}
	if info.retained_soa {return {}, .Invalid_Kind}
	frames := make([dynamic]Retained_Field_Frame, 0, 0, scratch)
	defer delete(frames)
	if reserve(&frames, 1) != nil {return {}, .Allocation_Failed}
	append(&frames, Retained_Field_Frame{scope = info.members, type = root, indirect = indirect})
	for len(frames) != 0 {
		index := len(frames) - 1
		frame := &frames[index]
		for frame.index < len(data.symbols) && data.symbols[frame.index].scope != frame.scope {frame.index += 1}
		if frame.index == len(data.symbols) {
			resize(&frames, index)
			continue
		}
		symbol_id := Symbol_ID(frame.index + 1)
		symbol := data.symbols[frame.index]
		frame.index += 1
		if symbol.kind != .Variable {continue}
		container := data.types[int(frame.type) - 1]
		array_index := -1
		field_offset_value: u64
		bit_offset: u64
		bit_width: u8
		if member_name(data, symbol) == name {
			if container.kind == .Array {
				position, ok := retained_array_member_index(name)
				if !ok || u64(position) >= container.count {return {}, .Invalid_Kind}
				array_index = position
				if !frame.indirect {
					size, _, size_error := retained_type_extent(artifact, container.elem_a, description)
					if size_error != .None {return {}, size_error}
					if position != 0 && size > max(u64) / u64(position) {return {}, .Overflow}
					field_offset_value = size * u64(position)
				}
			} else if container.kind == .Bit_Field {
				bit_error: Error
				bit_offset, bit_width, bit_error = retained_bit_field_member(artifact, frame.type, symbol_id)
				if bit_error != .None {return {}, bit_error}
			} else if !frame.indirect {
				offset_error: Error
				field_offset_value, offset_error = retained_field_offset(artifact, frame.type, symbol_id, description)
				if offset_error != .None {return {}, offset_error}
			}
			offset, offset_error := retained_layout_add(frame.offset, field_offset_value)
			if offset_error != .None {return {}, offset_error}
			path, allocation_error := make([]Retained_Field_Step, len(frames), scratch)
			if allocation_error != nil {return {}, .Allocation_Failed}
			for i in 1..<len(frames) {path[i - 1] = {symbol = frames[i].carrier, array_index = -1}}
			path[len(path) - 1] = {symbol = symbol_id, array_index = array_index}
			return {
				field = symbol_id, path = path, offset = offset, indirect = frame.indirect,
				bit_offset = bit_offset, bit_width = bit_width,
			}, .None
		}
		target_scope := retained_field_using_target(data, frame.scope, symbol_id)
		if target_scope == 0 {continue}
		nested, pointer, nested_error := retained_field_base(data, symbol.type)
		if nested_error != .None {return {}, nested_error}
		nested_info := data.types[int(nested) - 1]
		if nested_info.retained_soa {return {}, .Invalid_Kind}
		if nested_info.kind != .Struct && nested_info.kind != .Array && nested_info.kind != .Bit_Field {
			return {}, .Invalid_Kind
		}
		for active in frames {
			if active.scope == target_scope {return {}, .Invalid_Kind}
		}
		next_offset := frame.offset
		next_indirect := frame.indirect || pointer
		if !next_indirect {
			carrier_offset, carrier_error := retained_field_offset(artifact, frame.type, symbol_id, description)
			if carrier_error != .None {return {}, carrier_error}
			offset_error: Error
			next_offset, offset_error = retained_layout_add(next_offset, carrier_offset)
			if offset_error != .None {return {}, offset_error}
		} else {
			next_offset = 0
		}
		if reserve(&frames, len(frames) + 1) != nil {return {}, .Allocation_Failed}
		append(&frames, Retained_Field_Frame{scope = target_scope, type = nested, carrier = symbol_id, offset = next_offset, indirect = next_indirect})
	}
	return {}, .Unresolved
}
