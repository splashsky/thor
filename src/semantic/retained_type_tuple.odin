package semantic

import "../target"

@(private="package", require_results)
retained_tuple_type :: proc(artifact: Artifact, elements: []Type_ID) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	for element in elements {
		if element == 0 || u64(element) > u64(len(data.types)) {return 0, .Invalid_Type}
	}
	if u64(len(data.tuple_elements)) + u64(len(elements)) > u64(max(u32)) ||
	   len(elements) > max(int) - len(data.tuple_elements) ||
	   u64(len(data.types)) >= u64(max(u32)) {return 0, .Too_Large}
	if reserve(&data.tuple_elements, len(data.tuple_elements) + len(elements)) != nil ||
	   reserve(&data.types, len(data.types) + 1) != nil {return 0, .Allocation_Failed}
	start := u32(len(data.tuple_elements))
	append(&data.tuple_elements, ..elements)
	return append_type(data, Type_Info{kind = .Tuple, tuple_start = start, count = u64(len(elements))})
}

@(private="package", require_results)
retained_tuple_range :: proc "contextless" (data: ^Artifact_Data, info: Type_Info) -> ([]Type_ID, bool) {
	if info.kind != .Tuple || u64(info.tuple_start) + info.count > u64(len(data.tuple_elements)) {return nil, false}
	start := int(info.tuple_start)
	return data.tuple_elements[start:start + int(info.count)], true
}

@(private="package", require_results)
retained_tuple_count :: proc(artifact: Artifact, type: Type_ID) -> (int, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	if type == 0 || u64(type) > u64(len(data.types)) {return 0, .Invalid_Type}
	info := data.types[int(type) - 1]
	if info.kind != .Tuple {return 0, .Invalid_Kind}
	elements, ok := retained_tuple_range(data, info)
	if !ok {return 0, .Dangling_Reference}
	return len(elements), .None
}

@(private="package", require_results)
retained_tuple_element :: proc(artifact: Artifact, type: Type_ID, index: int) -> (Type_ID, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	if type == 0 || u64(type) > u64(len(data.types)) {return 0, .Invalid_Type}
	info := data.types[int(type) - 1]
	if info.kind != .Tuple {return 0, .Invalid_Kind}
	elements, ok := retained_tuple_range(data, info)
	if !ok {return 0, .Dangling_Reference}
	if index < 0 || index >= len(elements) {return 0, .Invalid_Value}
	return elements[index], .None
}

@(private="package", require_results)
retained_tuple_equal :: proc "contextless" (data: ^Artifact_Data, a, b: Type_Info, shape: bool) -> bool {
	left, left_ok := retained_tuple_range(data, a)
	right, right_ok := retained_tuple_range(data, b)
	if !left_ok || !right_ok || len(left) != len(right) {return false}
	for element, index in left {
		if shape {
			if !shape_equal(data, element, right[index]) {return false}
		} else if !operands_equal(data, element, right[index]) {
			return false
		}
	}
	return true
}

@(private="package", require_results)
retained_tuple_extent :: proc "contextless" (data: ^Artifact_Data, info: Type_Info, description: target.Description, depth: int) -> (u64, u64, Error) {
	if depth >= MAX_LAYOUT_DEPTH {return 0, 0, .Invalid_Type}
	elements, ok := retained_tuple_range(data, info)
	if !ok {return 0, 0, .Dangling_Reference}
	size, alignment := u64(0), u64(1)
	for element in elements {
		field_size, field_align, error := extent_rec(data, element, description, depth + 1)
		if error != .None {return 0, 0, error}
		size, error = align_up(size, field_align)
		if error != .None {return 0, 0, error}
		if field_size > max(u64) - size {return 0, 0, .Overflow}
		size += field_size
		alignment = max(alignment, field_align)
	}
	rounded, error := align_up(size, alignment)
	return rounded, alignment, error
}
