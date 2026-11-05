package semantic

@(private="package", require_results)
retained_nilable :: proc "contextless" (artifact: Artifact, type: Type_ID) -> (bool, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	return retained_nilable_data(data, type)
}

@(private="package", require_results)
retained_nilable_data :: proc "contextless" (data: ^Artifact_Data, id: Type_ID) -> (bool, Error) {
	current := id
	for _ in 0..=len(data.types) {
		canonical, valid := canonical_id(data, current)
		if !valid {return false, .Invalid_Type}
		info := data.types[int(canonical) - 1]
		#partial switch info.kind {
		case .Distinct:
			if info.elem_a == 0 {return false, .Invalid_Type}
			current = info.elem_a
		case .Basic:
			return info.basic.typed == .Rawptr || info.basic.typed == .Any ||
			       info.basic.typed == .CString || info.basic.typed == .CString16 ||
			       info.basic.typed == .Typeid, .None
		case .Raw_Pointer, .Any, .CString, .Typeid, .Enum, .Bit_Set,
		     .Slice, .Proc, .Pointer, .Multi_Pointer, .SOA_Pointer, .Dynamic_Array, .Map:
			return true, .None
		case .Union:
			policy := Nil_Policy.Tagged
			if info.retained_union {
				policy = info.retained_union_nil
			} else if legacy, found := find_policy(data, canonical); found {
				policy = legacy.nil_policy
			}
			return policy != .No_Nil, .None
		case .Struct:
			return info.retained_soa && (info.retained_soa_slice || info.retained_soa_dynamic), .None
		case .Void, .Boolean, .Integer, .Float, .String, .Array, .Enumerated_Array,
		     .Fixed_Dynamic_Array, .Matrix, .Bit_Field, .SIMD, .Tuple:
			return false, .None
		case:
			return false, .Invalid_Kind
		}
	}
	return false, .Invalid_Type
}
