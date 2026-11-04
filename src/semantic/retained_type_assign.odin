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
		if info.kind == .Struct && !info.retained_struct ||
		   info.kind == .Union && !info.retained_union || info.members == 0 ||
		   u64(info.members) > u64(len(data.scopes)) {return false}
		if _, found := find_policy(data, canonical); found {return false}
		if info.retained_soa && !retained_type_proven(data, info.elem_a, path, next) {return false}
		for symbol in data.symbols {
			if symbol.scope != info.members {continue}
			if symbol.kind != .Variable || !retained_type_proven(data, symbol.type, path, next) {return false}
		}
		return true
	case .Proc:
		if !info.retained_proc || info.params == 0 || info.results == 0 ||
		   u64(info.params) > u64(len(data.scopes)) || u64(info.results) > u64(len(data.scopes)) {return false}
		convention, valid_convention := conv_canonical(data, info.conv_off, info.conv_len)
		if !valid_convention {return false}
		parameter_count := 0
		variadic_type := Type_ID(0)
		result_count := 0
		sole_result := Type_ID(0)
		for symbol in data.symbols {
			if symbol.scope != info.params && symbol.scope != info.results {continue}
			if symbol.kind != .Variable || !retained_type_proven(data, symbol.type, path, next) {return false}
			if symbol.scope == info.params {
				if u64(parameter_count) == u64(info.retained_proc_variadic_index) {variadic_type = symbol.type}
				parameter_count += 1
			}
			if symbol.scope == info.results {
				result_count += 1
				sole_result = symbol.type
			}
		}
		if info.retained_proc_c_vararg && (!info.retained_proc_variadic || convention == "" || convention == "contextless") {return false}
		if info.retained_proc_variadic && (parameter_count == 0 ||
		   u64(info.retained_proc_variadic_index) + 1 != u64(parameter_count) ||
		   variadic_type == 0 || data.types[int(variadic_type) - 1].kind != .Slice) {return false}
		if info.retained_proc_diverging && result_count != 0 ||
		   info.retained_proc_optional && result_count != 2 {return false}
		if result_count == 0 {return info.elem_a == 0}
		if result_count == 1 {return info.elem_a == sole_result}
		elements, valid_tuple := retained_tuple_range(data, info.elem_a)
		if !valid_tuple || len(elements) != result_count {return false}
		index := 0
		for symbol in data.symbols {
			if symbol.scope != info.results {continue}
			if elements[index].type != symbol.type {return false}
			index += 1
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
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	_, source_error := type_identity(artifact, source)
	if source_error != .None {return false, source_error}
	_, target_error := type_identity(artifact, destination)
	if target_error != .None {return false, target_error}
	path: [65]Type_ID
	if !retained_type_proven(data, source, &path, 0) ||
	   !retained_type_proven(data, destination, &path, 0) {return false, .Uncovered_Construct}
	return retained_type_assignable_proven(artifact, source, destination, 0)
}

@(private="package", require_results)
retained_type_assignable_proven :: proc(artifact: Artifact, source, destination: Type_ID, depth: int) -> (bool, Error) {
	if depth >= 64 {return false, .Uncovered_Construct}
	same, same_error := types_equal(artifact, source, destination)
	if same_error != .None || same {return same, same_error}
	data := (^Artifact_Data)(artifact)
	source_base, source_error := retained_underlying_type(artifact, source)
	if source_error != .None {return false, source_error}
	target_base, target_error := retained_underlying_type(artifact, destination)
	if target_error != .None {return false, target_error}
	from, to := data.types[int(source_base) - 1], data.types[int(target_base) - 1]
	if to.kind == .Union {
		count := 0
		variant := Type_ID(0)
		for symbol in data.symbols {
			if symbol.scope != to.members {continue}
			count += 1
			variant = symbol.type
			equal, equal_error := types_equal(artifact, source, variant)
			if equal_error != .None || equal {return equal, equal_error}
			variant_base, variant_error := retained_underlying_type(artifact, variant)
			if variant_error != .None {return false, variant_error}
			if from.kind == .Proc && data.types[int(variant_base) - 1].kind == .Proc {
				equal, equal_error = types_equal(artifact, source_base, variant_base)
				if equal_error != .None || equal {return equal, equal_error}
			}
		}
		if from.kind == .Struct {return false, .Uncovered_Construct}
		if from.kind == .Pointer || from.kind == .Multi_Pointer {
			elem, elem_error := retained_underlying_type(artifact, from.elem_a)
			if elem_error != .None {return false, elem_error}
			if data.types[int(elem) - 1].kind == .Struct {return false, .Uncovered_Construct}
		}
		if count == 1 {return retained_type_assignable_proven(artifact, source, variant, depth + 1)}
		return false, .None
	}
	if from.kind == .Proc && to.kind == .Proc {
		equal, equal_error := types_equal(artifact, source_base, target_base)
		if equal_error != .None || equal {return equal, equal_error}
		return retained_type_proc_assignable(data, from, to)
	}
	if (from.kind == .Pointer || from.kind == .Multi_Pointer) &&
	   (to.kind == .Pointer || to.kind == .Multi_Pointer) {
		equal, equal_error := types_equal(artifact, from.elem_a, to.elem_a)
		if equal_error != .None {return false, equal_error}
		if equal && from.kind != to.kind {return true, .None}
		elem, elem_error := retained_underlying_type(artifact, from.elem_a)
		if elem_error != .None {return false, elem_error}
		if data.types[int(elem) - 1].kind == .Struct {return false, .Uncovered_Construct}
		return false, .None
	}
	if from.kind == .Pointer || from.kind == .Multi_Pointer {
		canonical, identity_error := type_identity(artifact, destination)
		if identity_error != .None {return false, identity_error}
		actual := data.types[int(canonical) - 1]
		if actual.kind == .Raw_Pointer || actual.kind == .Basic && actual.basic.typed == .Rawptr {return true, .None}
	}
	if from.kind == .Basic && to.kind == .Basic {
		#partial switch to.basic.typed {
		case .Complex32, .Quaternion64: return from.basic.typed == .F16, .None
		case .Complex64, .Quaternion128: return from.basic.typed == .F32, .None
		case .Complex128, .Quaternion256: return from.basic.typed == .F64, .None
		case .Any: return false, .Uncovered_Construct
		}
		return false, .None
	}
	return false, .Uncovered_Construct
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
