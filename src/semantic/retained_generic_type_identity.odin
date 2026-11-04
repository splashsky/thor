package semantic

@(private="package", require_results)
retained_generic_unique_type_equal :: proc(artifact: Artifact, left, right: Type_ID) -> (bool, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {return false, data_error}
	_, left_error := type_identity(artifact, left)
	if left_error != .None {return false, left_error}
	_, right_error := type_identity(artifact, right)
	if right_error != .None {return false, right_error}
	path: [65]Type_ID
	if !retained_type_proven(data, left, &path, 0) ||
	   !retained_type_proven(data, right, &path, 0) {return false, .Uncovered_Construct}
	equal, error := types_equal(artifact, left, right)
	if error != .None || !equal {return equal, error}
	return retained_generic_unique_type_names(data, left, right, 0)
}

@(private="package", require_results)
retained_generic_unique_scope_names :: proc(data: ^Artifact_Data, left, right: Scope_ID, compare_names: bool, depth: int) -> (bool, Error) {
	li, ri := 0, 0
	for {
		for li < len(data.symbols) && data.symbols[li].scope != left {li += 1}
		for ri < len(data.symbols) && data.symbols[ri].scope != right {ri += 1}
		if li == len(data.symbols) || ri == len(data.symbols) {
			return li == len(data.symbols) && ri == len(data.symbols), .None
		}
		a, b := data.symbols[li], data.symbols[ri]
		if a.kind != b.kind {return false, .None}
		if a.kind != .Variable {return false, .Uncovered_Construct}
		if compare_names && member_name(data, a) != member_name(data, b) {return false, .None}
		equal, error := retained_generic_unique_type_names(data, a.type, b.type, depth + 1)
		if error != .None || !equal {return equal, error}
		li += 1
		ri += 1
	}
}

@(private="package", require_results)
retained_generic_unique_type_names :: proc(data: ^Artifact_Data, left, right: Type_ID, depth: int) -> (bool, Error) {
	if depth >= 128 {return false, .Uncovered_Construct}
	a, a_ok := canonical_id(data, left)
	b, b_ok := canonical_id(data, right)
	if !a_ok || !b_ok {return false, .Invalid_Type}
	if a == b {return true, .None}
	x, y := data.types[int(a) - 1], data.types[int(b) - 1]
	if x.kind != y.kind {
		if retained_legacy_basic(x) != .Invalid && retained_legacy_basic(x) == retained_legacy_basic(y) {
			return true, .None
		}
		return false, .Uncovered_Construct
	}
	#partial switch x.kind {
	case .Basic, .Void, .Boolean, .Integer, .Float, .String, .Any, .CString, .Typeid, .Raw_Pointer, .Enum:
		return true, .None
	case .Pointer, .Multi_Pointer, .SOA_Pointer, .Slice, .Dynamic_Array, .Fixed_Dynamic_Array, .Array, .SIMD, .Matrix:
		return retained_generic_unique_type_names(data, x.elem_a, y.elem_a, depth + 1)
	case .Map, .Enumerated_Array:
		equal, error := retained_generic_unique_type_names(data, x.elem_a, y.elem_a, depth + 1)
		if error != .None || !equal {return equal, error}
		return retained_generic_unique_type_names(data, x.elem_b, y.elem_b, depth + 1)
	case .Struct, .Union:
		if x.retained_soa {
			equal, error := retained_generic_unique_type_names(data, x.elem_a, y.elem_a, depth + 1)
			if error != .None || !equal {return equal, error}
		}
		return retained_generic_unique_scope_names(data, x.members, y.members, false, depth + 1)
	case .Proc:
		equal, error := retained_generic_unique_scope_names(data, x.params, y.params, true, depth + 1)
		if error != .None || !equal {return equal, error}
		return retained_generic_unique_scope_names(data, x.results, y.results, true, depth + 1)
	case .Tuple:
		xs, x_ok := retained_tuple_range(data, a)
		ys, y_ok := retained_tuple_range(data, b)
		if !x_ok || !y_ok || len(xs) != len(ys) {return false, .Invalid_Type}
		for item, i in xs {
			other := ys[i]
			if u64(item.name_off) + u64(item.name_len) > u64(len(data.pool)) ||
			   u64(other.name_off) + u64(other.name_len) > u64(len(data.pool)) {
				return false, .Dangling_Reference
			}
			first := string(data.pool[item.name_off:item.name_off + item.name_len])
			second := string(data.pool[other.name_off:other.name_off + other.name_len])
			if is_blank(first) {first = ""}
			if is_blank(second) {second = ""}
			if first != second {return false, .None}
			equal, error := retained_generic_unique_type_names(data, item.type, other.type, depth + 1)
			if error != .None || !equal {return equal, error}
		}
		return true, .None
	case .Bit_Set:
		if x.elem_a == 0 && y.elem_a == 0 {return true, .None}
		if x.elem_a == 0 || y.elem_a == 0 {return false, .Uncovered_Construct}
		equal, error := retained_generic_unique_type_names(data, x.elem_a, y.elem_a, depth + 1)
		if error != .None || !equal {return equal, error}
		if x.elem_b == 0 && y.elem_b == 0 {return true, .None}
		if x.elem_b == 0 || y.elem_b == 0 {return false, .Uncovered_Construct}
		return retained_generic_unique_type_names(data, x.elem_b, y.elem_b, depth + 1)
	case:
		return false, .Uncovered_Construct
	}
}
