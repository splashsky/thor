package semantic

@(private="package", require_results)
retained_type_unique_tuples_equal :: proc(artifact: Artifact, left, right: Type_ID) -> (bool, Error) {
	left_id, left_error := type_identity(artifact, left)
	if left_error != .None {return false, left_error}
	right_id, right_error := type_identity(artifact, right)
	if right_error != .None {return false, right_error}
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	path: [65]Type_ID
	if !retained_type_proven(data, left_id, &path, 0) ||
	   !retained_type_proven(data, right_id, &path, 0) {return false, .Uncovered_Construct}
	equal, equal_error := types_equal(artifact, left_id, right_id)
	if equal_error != .None || !equal {return equal, equal_error}
	return retained_unique_tuple_names(data, left_id, right_id, 0)
}

@(private="package", require_results)
retained_unique_scope_names :: proc(data: ^Artifact_Data, left, right: Scope_ID, compare_names: bool, depth: int) -> (bool, Error) {
	li, ri := 0, 0
	for {
		for li < len(data.symbols) && data.symbols[li].scope != left {li += 1}
		for ri < len(data.symbols) && data.symbols[ri].scope != right {ri += 1}
		if li == len(data.symbols) || ri == len(data.symbols) {
			return li == len(data.symbols) && ri == len(data.symbols), .None
		}
		a, b := data.symbols[li], data.symbols[ri]
		if a.kind != .Variable || b.kind != .Variable {return false, .Uncovered_Construct}
		if compare_names {
			if u64(a.name_off) + u64(a.name_len) > u64(len(data.pool)) ||
			   u64(b.name_off) + u64(b.name_len) > u64(len(data.pool)) {return false, .Dangling_Reference}
			if member_name(data, a) != member_name(data, b) {return false, .None}
		}
		equal, error := retained_unique_tuple_names(data, a.type, b.type, depth + 1)
		if error != .None || !equal {return equal, error}
		li += 1
		ri += 1
	}
}

@(private="package", require_results)
retained_unique_tuple_names :: proc(data: ^Artifact_Data, left, right: Type_ID, depth: int) -> (bool, Error) {
	if depth >= 65 {return false, .Uncovered_Construct}
	current_left, current_right := left, right
	a, b: Type_ID
	x, y: Type_Info
	for {
		a_ok, b_ok: bool
		a, a_ok = canonical_id(data, current_left)
		b, b_ok = canonical_id(data, current_right)
		if !a_ok || !b_ok {return false, .Dangling_Reference}
		if a == b {return true, .None}
		x, y = data.types[int(a) - 1], data.types[int(b) - 1]
		if x.kind != y.kind {return true, .None}
		if !value_chain_type(x.kind) {break}
		if x.kind == .Map || x.kind == .Enumerated_Array {
			a_side, b_side := x.elem_b, y.elem_b
			if x.kind == .Map {a_side, b_side = x.elem_a, y.elem_a}
			equal, error := retained_unique_tuple_names(data, a_side, b_side, depth + 1)
			if error != .None || !equal {return equal, error}
		}
		if x.kind == .Map {
			current_left, current_right = x.elem_b, y.elem_b
		} else {
			current_left, current_right = x.elem_a, y.elem_a
		}
	}
	#partial switch x.kind {
	case .Basic, .Boolean, .Integer, .Float, .String, .Any, .CString, .Typeid, .Raw_Pointer:
		return true, .None
	case .Enum:
		return retained_unique_tuple_names(data, x.elem_a, y.elem_a, depth + 1)
	case .Bit_Set:
		equal, error := retained_unique_tuple_names(data, x.elem_a, y.elem_a, depth + 1)
		if error != .None || !equal {return equal, error}
		if x.elem_b == 0 && y.elem_b == 0 {return true, .None}
		return retained_unique_tuple_names(data, x.elem_b, y.elem_b, depth + 1)
	case .Bit_Field:
		equal, error := retained_unique_tuple_names(data, x.elem_a, y.elem_a, depth + 1)
		if error != .None || !equal {return equal, error}
		return retained_unique_scope_names(data, x.members, y.members, false, depth)
	case .Struct, .Union:
		if x.retained_soa {
			equal, error := retained_unique_tuple_names(data, x.elem_a, y.elem_a, depth + 1)
			if error != .None || !equal {return equal, error}
		}
		return retained_unique_scope_names(data, x.members, y.members, false, depth)
	case .Proc:
		equal, error := retained_unique_scope_names(data, x.params, y.params, true, depth)
		if error != .None || !equal {return equal, error}
		return retained_unique_scope_names(data, x.results, y.results, true, depth)
	case .Tuple:
		xs, x_ok := retained_tuple_range(data, a)
		ys, y_ok := retained_tuple_range(data, b)
		if !x_ok || !y_ok || len(xs) != len(ys) {return false, .Dangling_Reference}
		for item, index in xs {
			other := ys[index]
			if u64(item.name_off) + u64(item.name_len) > u64(len(data.pool)) ||
			   u64(other.name_off) + u64(other.name_len) > u64(len(data.pool)) {return false, .Dangling_Reference}
			first := string(data.pool[item.name_off:item.name_off + item.name_len])
			second := string(data.pool[other.name_off:other.name_off + other.name_len])
			if is_blank(first) {first = ""}
			if is_blank(second) {second = ""}
			if first != second {return false, .None}
			equal, error := retained_unique_tuple_names(data, item.type, other.type, depth + 1)
			if error != .None || !equal {return equal, error}
		}
		return true, .None
	}
	return false, .Uncovered_Construct
}
