package semantic

import "../source"
import "core:mem"

@(private="package", require_results)
retained_soa_pointer :: proc(artifact: Artifact, element: Type_ID) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	base, base_error := retained_underlying_type(artifact, element)
	if base_error != .None {return 0, base_error}
	info := data.types[int(base) - 1]
	if info.kind != .Struct || !info.retained_soa {return 0, .Invalid_Kind}
	return append_type(data, Type_Info{kind = .SOA_Pointer, elem_a = element})
}

@(private="package", require_results)
retained_soa_type :: proc(artifact: Artifact, element: Type_ID, count: u64, slice: bool, scratch: mem.Allocator, dynamic_form := false, allocator_type := Type_ID(0)) -> (Type_ID, Error) {
	if scratch.procedure == nil {return 0, .Invalid_Allocator}
	if count > u64(max(i32)) || (slice || dynamic_form) && count != 0 || slice && dynamic_form ||
	   dynamic_form && allocator_type == 0 || !dynamic_form && allocator_type != 0 {return 0, .Invalid_Value}
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if dynamic_form {
		_, allocator_error := type_info(artifact, allocator_type)
		if allocator_error != .None {return 0, allocator_error}
	}
	base, base_error := retained_underlying_type(artifact, element)
	if base_error != .None {return 0, base_error}
	info := data.types[int(base) - 1]
	if info.kind == .Struct {
		if !info.retained_struct || info.retained_soa {return 0, .Invalid_Kind}
	} else if info.kind != .Array || info.count > 4 {
		return 0, .Invalid_Kind
	}
	initial_symbols := len(data.symbols)
	if info.kind == .Struct {
		for symbol in data.symbols[:initial_symbols] {
			if symbol.scope != info.members {continue}
			if symbol.kind != .Variable || symbol.type == 0 {return 0, .Invalid_Kind}
			name := member_name(data, symbol)
			if name == "Base_Type" || dynamic_form && name == "allocator" {return 0, .Invalid_Value}
		}
	}
	members, scope_error := artifact_scope(artifact, 0, .Block)
	if scope_error != .None {return 0, scope_error}
	if info.kind == .Array {
		coordinates := [?]string{"x", "y", "z", "w"}
		for i in 0..<int(info.count) {
			field_error := retained_soa_add_field(artifact, members, coordinates[i], "", info.elem_a, count, slice || dynamic_form, {}, scratch)
			if field_error != .None {return 0, field_error}
		}
	} else {
		for i in 0..<initial_symbols {
			symbol := data.symbols[i]
			if symbol.scope != info.members {continue}
			name := member_name(data, symbol)
			tag := retained_field_tag_text(data, Symbol_ID(i + 1))
			field_error := retained_soa_add_field(artifact, members, name, tag, symbol.type, count, slice || dynamic_form, symbol.span, scratch)
			if field_error != .None {return 0, field_error}
		}
	}
	if slice || dynamic_form {
		integer, integer_error := retained_typed_basic(artifact, .Int)
		if integer_error != .None {return 0, integer_error}
		_, symbol_error := artifact_symbol(artifact, "__$len", members, .Variable, integer, false, {})
		if symbol_error != .None {return 0, symbol_error}
		if dynamic_form {
			_, capacity_error := artifact_symbol(artifact, "__$cap", members, .Variable, integer, false, {})
			if capacity_error != .None {return 0, capacity_error}
			_, allocator_error := artifact_symbol(artifact, "allocator", members, .Variable, allocator_type, false, {})
			if allocator_error != .None {return 0, allocator_error}
		}
	}
	id, type_error := retained_struct_type(artifact, members)
	if type_error != .None {return 0, type_error}
	data.types[int(id) - 1].retained_soa = true
	data.types[int(id) - 1].retained_soa_slice = slice
	data.types[int(id) - 1].retained_soa_dynamic = dynamic_form
	data.types[int(id) - 1].elem_a = element
	data.types[int(id) - 1].count = count
	return id, .None
}

@(private="package", require_results)
retained_soa_add_field :: proc(artifact: Artifact, members: Scope_ID, name, tag: string, element: Type_ID, count: u64, slice: bool, span: source.Span, scratch: mem.Allocator) -> Error {
	name_copy, allocation_error := make([]u8, len(name), scratch)
	if allocation_error != nil {return .Allocation_Failed}
	defer delete(name_copy, scratch)
	copy(name_copy, name)
	tag_copy, tag_allocation_error := make([]u8, len(tag), scratch)
	if tag_allocation_error != nil {return .Allocation_Failed}
	defer delete(tag_copy, scratch)
	copy(tag_copy, tag)
	field_type: Type_ID
	type_error: Error
	if slice {
		field_type, type_error = artifact_multi_pointer(artifact, element)
	} else {
		field_type, type_error = artifact_array(artifact, element, count)
	}
	if type_error != .None {return type_error}
	symbol, symbol_error := artifact_symbol(artifact, string(name_copy), members, .Variable, field_type, false, span)
	if symbol_error != .None {return symbol_error}
	return retained_field_tag_set(artifact, symbol, string(tag_copy))
}
