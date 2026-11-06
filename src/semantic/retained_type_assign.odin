package semantic

import "../target"

@(private="package", require_results)
retained_type_proven :: proc "contextless" (data: ^Artifact_Data, id: Type_ID, path: ^[65]Type_ID, depth: int) -> bool {
	if depth >= len(path) {return false}
	canonical, valid := canonical_id(data, id)
	if !valid {return false}
	info := data.types[int(canonical) - 1]
	if value_chain_type(info.kind) {
		// These constructors only refer to older types, so a contiguous
		// chain cannot cycle without passing through a named type.
		path[depth] = canonical
		current := canonical
		for {
			if info.kind == .Map && info.retained_invalid_map_key {return false}
			if (info.kind == .Array || info.kind == .Fixed_Dynamic_Array ||
			    info.kind == .Enumerated_Array || info.kind == .SIMD) &&
			   !retained_array_count_proven(info.count) {return false}
			if info.kind == .SIMD && (info.count == 0 || info.count > 64 || info.count & (info.count - 1) != 0) {
				return false
			}
			if info.kind == .Matrix &&
			   (info.rows == 0 || info.cols == 0 || info.rows > 64 || info.cols > 64 ||
			    info.rows * info.cols > 64 || !retained_matrix_element_proven(data, info.elem_a)) {
				return false
			}
			element := info.elem_a
			side := Type_ID(0)
			if info.kind == .Enumerated_Array {
				side = info.elem_b
			} else if info.kind == .Map {
				side = info.elem_a
				element = info.elem_b
			}
			if info.kind == .Enumerated_Array || info.kind == .Map {
				if side == 0 || u64(side) >= u64(current) ||
				   !retained_type_proven(data, side, path, depth + 1) {return false}
			}
			if element == 0 || u64(element) >= u64(current) {return false}
			nested, valid_nested := canonical_id(data, element)
			if !valid_nested {return false}
			nested_info := data.types[int(nested) - 1]
			if !value_chain_type(nested_info.kind) {
				return retained_type_proven(data, nested, path, depth)
			}
			current = nested
			info = nested_info
		}
	}
	for previous, index in path[:depth] {
		if previous != canonical {continue}
		for member in path[index:depth] {
			if data.types[int(member) - 1].kind == .Distinct && is_reserved_named(data, member) {
				return true
			}
		}
		return false
	}
	path[depth] = canonical
	next := depth + 1
	#partial switch info.kind {
	case .Basic:
		return info.basic.untyped == .Invalid && info.basic.typed != .Invalid
	case .Boolean, .Integer, .Float, .String, .CString, .Raw_Pointer, .Any, .Typeid:
		return true
	case .Distinct:
		return info.elem_a != 0 && retained_type_proven(data, info.elem_a, path, next)
	case .Enum:
		return info.retained_enum && info.enum_complete && retained_type_proven(data, info.elem_a, path, next)
	case .Bit_Set:
		if !info.retained_bit_set || !retained_type_proven(data, info.elem_a, path, next) {return false}
		return info.elem_b == 0 || retained_type_proven(data, info.elem_b, path, next)
	case .Bit_Field:
		if info.members == 0 || u64(info.members) > u64(len(data.scopes)) ||
		   !retained_bit_field_backing_proven(data, info.elem_a) ||
		   !retained_type_proven(data, info.elem_a, path, next) {return false}
		for symbol, index in data.symbols {
			if symbol.scope != info.members {continue}
			if symbol.kind != .Variable || !retained_type_proven(data, symbol.type, path, next) {return false}
			found := false
			for field in data.bit_fields {
				if field.owner != canonical || field.symbol != Symbol_ID(index + 1) {continue}
				if found || field.bits == 0 {return false}
				found = true
			}
			if !found {return false}
		}
		for field in data.bit_fields {
			if field.owner != canonical {continue}
			if field.symbol == 0 || u64(field.symbol) > u64(len(data.symbols)) ||
			   data.symbols[int(field.symbol) - 1].scope != info.members {return false}
		}
		return true
	case .Struct, .Union:
		if info.retained_aggregate_invalid || info.kind == .Struct && !info.retained_struct ||
		   info.kind == .Union && (!info.retained_union || info.retained_union_invalid_nil) || info.members == 0 ||
		   u64(info.members) > u64(len(data.scopes)) {return false}
		if _, found := find_policy(data, canonical); found {return false}
		if info.retained_soa &&
		   (!info.retained_soa_slice && !info.retained_soa_dynamic && !retained_array_count_proven(info.count) ||
		    !retained_type_proven(data, info.elem_a, path, next)) {return false}
		for symbol_id := data.scope_last_symbol[int(info.members) - 1]; symbol_id != 0; {
			if u64(symbol_id) > u64(len(data.symbols)) || u64(symbol_id) > u64(len(data.previous_symbol)) {return false}
			index := int(symbol_id) - 1
			symbol := data.symbols[index]
			if symbol.scope != info.members || symbol.kind != .Variable ||
			   !retained_type_proven(data, symbol.type, path, next) {return false}
			symbol_id = data.previous_symbol[index]
		}
		return true
	case .Proc:
		if !info.retained_proc || info.retained_proc_invalid || info.params == 0 || info.results == 0 ||
		   u64(info.params) > u64(len(data.scopes)) || u64(info.results) > u64(len(data.scopes)) {return false}
		convention, valid_convention := conv_canonical(data, info.conv_off, info.conv_len)
		if !valid_convention {return false}
		parameter_count, result_count := 0, 0
		for scope, scope_index in ([2]Scope_ID{info.params, info.results}) {
			for symbol_id := data.scope_last_symbol[int(scope) - 1]; symbol_id != 0; {
				if u64(symbol_id) > u64(len(data.symbols)) || u64(symbol_id) > u64(len(data.previous_symbol)) {return false}
				index := int(symbol_id) - 1
				symbol := data.symbols[index]
				if symbol.scope != scope || symbol.kind != .Variable ||
				   !retained_type_proven(data, symbol.type, path, next) {return false}
				if scope_index == 0 {parameter_count += 1} else {result_count += 1}
				symbol_id = data.previous_symbol[index]
			}
		}
		variadic_type := Type_ID(0)
		parameter_index := parameter_count
		for symbol_id := data.scope_last_symbol[int(info.params) - 1]; symbol_id != 0; {
			index := int(symbol_id) - 1
			parameter_index -= 1
			if info.retained_proc_variadic && u64(parameter_index) > u64(info.retained_proc_variadic_index) {
				found_default := false
				for value in data.defaults {
					if value.symbol == symbol_id {found_default = true; break}
				}
				if !found_default {return false}
			}
			if u64(parameter_index) == u64(info.retained_proc_variadic_index) {
				variadic_type = data.symbols[index].type
			}
			symbol_id = data.previous_symbol[index]
		}
		if info.retained_proc_c_vararg && (!info.retained_proc_variadic || convention == "" || convention == "contextless") {return false}
		if info.retained_proc_variadic && (parameter_count == 0 ||
		   u64(info.retained_proc_variadic_index) >= u64(parameter_count) ||
		   info.retained_proc_c_vararg && u64(info.retained_proc_variadic_index) + 1 != u64(parameter_count) ||
		   variadic_type == 0 || data.types[int(variadic_type) - 1].kind != .Slice) {return false}
		if info.retained_proc_diverging && result_count != 0 ||
		   info.retained_proc_optional && result_count != 2 {return false}
		if result_count == 0 {return info.elem_a == 0}
		if result_count == 1 {
			return info.elem_a == data.symbols[int(data.scope_last_symbol[int(info.results) - 1]) - 1].type
		}
		elements, valid_tuple := retained_tuple_range(data, info.elem_a)
		if !valid_tuple || len(elements) != result_count {return false}
		index := result_count
		for symbol_id := data.scope_last_symbol[int(info.results) - 1]; symbol_id != 0; {
			symbol_index := int(symbol_id) - 1
			index -= 1
			if elements[index].type != data.symbols[symbol_index].type {return false}
			symbol_id = data.previous_symbol[symbol_index]
		}
		return true
	case .Tuple:
		elements, valid_tuple := retained_tuple_range(data, canonical)
		if !valid_tuple {return false}
		for element in elements {
			if !retained_type_proven(data, element.type, path, next) {return false}
		}
		return true
	}
	return false
}

@(private="package", require_results)
retained_type_assignable :: proc(artifact: Artifact, source, destination: Type_ID) -> (bool, Error) {
	relation, error := retained_type_assignment_query(artifact, source, destination, false)
	if error != .None {return false, error}
	return relation.kind != .Not_Assignable, .None
}

@(private="package", require_results)
retained_type_proc_assignable :: proc(data: ^Artifact_Data, from, to: Type_Info, use_layout := false, description := target.Description{}) -> (bool, Error) {
	from_convention, from_ok := conv_canonical(data, from.conv_off, from.conv_len)
	to_convention, to_ok := conv_canonical(data, to.conv_off, to.conv_len)
	if !from_ok || !to_ok {return false, .Uncovered_Construct}
	if from_convention != to_convention || from.retained_proc_variadic != to.retained_proc_variadic ||
	   from.retained_proc_c_vararg != to.retained_proc_c_vararg || from.retained_proc_diverging != to.retained_proc_diverging ||
	   from.retained_proc_optional != to.retained_proc_optional ||
	   !retained_proc_scope_equal(data, from.results, to.results, false) {return false, .None}
	fi, ti := 0, 0
	for {
		for fi < len(data.symbols) && data.symbols[fi].scope != from.params {fi += 1}
		for ti < len(data.symbols) && data.symbols[ti].scope != to.params {ti += 1}
		if fi == len(data.symbols) || ti == len(data.symbols) {
			return fi == len(data.symbols) && ti == len(data.symbols), .None
		}
		left, right := data.symbols[fi], data.symbols[ti]
		if !operands_equal(data, left.type, right.type) {
			artifact := Artifact(data)
			left_id, left_error := type_identity(artifact, left.type)
			right_id, right_error := type_identity(artifact, right.type)
			if left_error != .None {return false, left_error}
			if right_error != .None {return false, right_error}
			left_info, right_info := data.types[int(left_id) - 1], data.types[int(right_id) - 1]
			if left_info.kind == .Pointer && right_info.kind == .Pointer {
				elem, elem_error := retained_underlying_type(artifact, left_info.elem_a)
				if elem_error != .None {return false, elem_error}
				if data.types[int(elem) - 1].kind == .Struct {
					if !use_layout {return false, .Uncovered_Construct}
					subtype, found, subtype_error := retained_find_pointer_subtype(artifact, left.type, right.type, description)
					if subtype_error != .None {return false, subtype_error}
					if found && subtype.load_pointer {return false, .Uncovered_Construct}
					if found && subtype.offset == 0 {
						fi += 1
						ti += 1
						continue
					}
				}
			}
			return false, .None
		}
		fi += 1
		ti += 1
	}
}
