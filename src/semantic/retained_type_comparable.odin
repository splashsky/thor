package semantic

@(private="package", require_results)
retained_type_comparable :: proc(artifact: Artifact, type: Type_ID) -> (bool, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	_, type_error := type_identity(artifact, type)
	if type_error != .None {return false, type_error}
	path: [65]Type_ID
	if !retained_type_proven(data, type, &path, 0) {return false, .Uncovered_Construct}
	return retained_type_comparable_proven(artifact, type, false, 0)
}

@(private="package", require_results)
retained_type_comparable_proven :: proc(artifact: Artifact, type: Type_ID, simple: bool, depth: int) -> (bool, Error) {
	if depth >= 64 {return false, .Uncovered_Construct}
	data := (^Artifact_Data)(artifact)
	current := type
	base: Type_ID
	info: Type_Info
	steps := 0
	for {
		if steps > len(data.types) {return false, .Uncovered_Construct}
		steps += 1
		base_error: Error
		base, base_error = retained_underlying_type(artifact, current)
		if base_error != .None {return false, base_error}
		info = data.types[int(base) - 1]
		if info.kind != .Array && info.kind != .Enumerated_Array && info.kind != .Matrix {break}
		if info.elem_a == 0 || u64(info.elem_a) >= u64(base) {return false, .Uncovered_Construct}
		current = info.elem_a
	}
	#partial switch info.kind {
	case .Basic:
		if !simple {return info.basic.typed != .Any, .None}
		kind := info.basic.typed
		return kind >= .Bool && kind <= .Uintptr || kind == .Rawptr || kind == .Typeid ||
		       kind >= .I16le && kind <= .U128be, .None
	case .Boolean, .Integer, .Raw_Pointer, .Typeid, .Pointer, .Multi_Pointer, .SOA_Pointer, .Proc, .Bit_Set:
		return true, .None
	case .Float, .String, .CString:
		return !simple, .None
	case .Any, .Slice, .Dynamic_Array, .Fixed_Dynamic_Array, .Map:
		return false, .None
	case .Tuple:
		if !simple {return false, .None}
		elements, valid := retained_tuple_range(data, base)
		if !valid {return false, .Uncovered_Construct}
		if len(elements) != 1 {return false, .None}
		return retained_type_comparable_proven(artifact, elements[0].type, true, depth + 1)
	case .Enum:
		return retained_type_comparable_proven(artifact, info.elem_a, simple, depth + 1)
	case .Bit_Field:
		if simple {return true, .None}
		return retained_type_comparable_proven(artifact, info.elem_a, false, depth + 1)
	case .SIMD:
		if !simple {return true, .None}
		return retained_type_comparable_proven(artifact, info.elem_a, true, depth + 1)
	case .Struct:
		if info.retained_soa && !simple {return false, .None}
		if info.retained_struct_simple && (simple || info.retained_struct_raw_union) {return true, .None}
		require_simple := simple || info.retained_struct_raw_union
		for symbol in data.symbols {
			if symbol.scope != info.members {continue}
			comparable, error := retained_type_comparable_proven(artifact, symbol.type, require_simple, depth + 1)
			if error != .None || !comparable {return comparable, error}
		}
		return true, .None
	case .Union:
		count := 0
		for symbol in data.symbols {
			if symbol.scope != info.members {continue}
			count += 1
			comparable, error := retained_type_comparable_proven(artifact, symbol.type, simple, depth + 1)
			if error != .None || !comparable {return comparable, error}
		}
		return !simple || count == 1, .None
	}
	return false, .Uncovered_Construct
}
