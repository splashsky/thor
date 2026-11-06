package semantic

import "../target"

@(private="package")
Retained_Tuple :: struct {
	owner: Type_ID,
	start: u32,
}

@(private="package")
Retained_Tuple_Element :: struct {
	type: Type_ID,
	name_off: u32,
	name_len: u32,
}

@(require_results)
artifact_tuple :: proc(artifact: Artifact, elements: []Tuple_Element) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	name_bytes: u64
	for element in elements {
		if element.type == 0 || u64(element.type) > u64(len(data.types)) {return 0, .Invalid_Type}
		if u64(len(element.name)) > u64(max(u32)) - name_bytes {return 0, .Too_Large}
		name_bytes += u64(len(element.name))
	}
	if u64(len(data.tuple_elements)) + u64(len(elements)) > u64(max(u32)) ||
	   len(elements) > max(int) - len(data.tuple_elements) ||
	   u64(len(data.pool)) + name_bytes > u64(max(u32)) ||
	   name_bytes > u64(max(int) - len(data.pool)) ||
	   len(data.tuples) == max(int) || u64(len(data.types)) >= u64(max(u32)) {return 0, .Too_Large}
	names: []u8
	if name_bytes > 0 {
		allocated, allocation_error := make([]u8, int(name_bytes), data.allocator)
		if allocation_error != nil {return 0, .Allocation_Failed}
		names = allocated
	}
	defer delete(names, data.allocator)
	position := 0
	for element in elements {
		copy(names[position:position + len(element.name)], element.name)
		position += len(element.name)
	}
	if reserve(&data.tuple_elements, len(data.tuple_elements) + len(elements)) != nil ||
	   reserve(&data.tuples, len(data.tuples) + 1) != nil ||
	   reserve(&data.pool, len(data.pool) + int(name_bytes)) != nil ||
	   !retained_reserve(&data.types, len(data.types) + 1) {return 0, .Allocation_Failed}
	id, type_error := append_type(data, Type_Info{kind = .Tuple, count = u64(len(elements))})
	if type_error != .None {return 0, type_error}
	append(&data.tuples, Retained_Tuple{owner = id, start = u32(len(data.tuple_elements))})
	position = 0
	for element in elements {
		name_len := len(element.name)
		offset := u32(len(data.pool))
		append(&data.pool, ..names[position:position + name_len])
		append(&data.tuple_elements, Retained_Tuple_Element{element.type, offset, u32(name_len)})
		position += name_len
	}
	return id, .None
}

@(private="package", require_results)
retained_tuple_range :: proc "contextless" (data: ^Artifact_Data, id: Type_ID) -> ([]Retained_Tuple_Element, bool) {
	if id == 0 || u64(id) > u64(len(data.types)) {return nil, false}
	info := data.types[int(id) - 1]
	if info.kind != .Tuple {return nil, false}
	for tuple in data.tuples {
		if tuple.owner != id {continue}
		if u64(tuple.start) + info.count > u64(len(data.tuple_elements)) {return nil, false}
		start := int(tuple.start)
		return data.tuple_elements[start:start + int(info.count)], true
	}
	return nil, false
}

@(require_results)
tuple_count :: proc(artifact: Artifact, type: Type_ID) -> (int, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	if type == 0 || u64(type) > u64(len(data.types)) {return 0, .Invalid_Type}
	if data.types[int(type) - 1].kind != .Tuple {return 0, .Invalid_Kind}
	elements, ok := retained_tuple_range(data, type)
	if !ok {return 0, .Dangling_Reference}
	return len(elements), .None
}

@(private="package", require_results)
retained_tuple_element_record :: proc(data: ^Artifact_Data, type: Type_ID, index: int) -> (Retained_Tuple_Element, Error) {
	if type == 0 || u64(type) > u64(len(data.types)) {return {}, .Invalid_Type}
	if data.types[int(type) - 1].kind != .Tuple {return {}, .Invalid_Kind}
	elements, ok := retained_tuple_range(data, type)
	if !ok {return {}, .Dangling_Reference}
	if index < 0 || index >= len(elements) {return {}, .Invalid_Value}
	return elements[index], .None
}

@(require_results)
tuple_element :: proc(artifact: Artifact, type: Type_ID, index: int) -> (Type_ID, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	element, element_error := retained_tuple_element_record(data, type, index)
	if element_error != .None {return 0, element_error}
	return element.type, .None
}

@(require_results)
tuple_element_name :: proc(artifact: Artifact, type: Type_ID, index: int, output: []u8) -> (int, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	element, element_error := retained_tuple_element_record(data, type, index)
	if element_error != .None {return 0, element_error}
	if u64(element.name_off) + u64(element.name_len) > u64(len(data.pool)) {return 0, .Dangling_Reference}
	length := int(element.name_len)
	if len(output) < length {return length, .Too_Small}
	copy(output, data.pool[int(element.name_off):int(element.name_off) + length])
	return length, .None
}

@(private="package", require_results)
retained_tuple_equal :: proc "contextless" (data: ^Artifact_Data, a, b: Type_ID, shape: bool) -> bool {
	left, left_ok := retained_tuple_range(data, a)
	right, right_ok := retained_tuple_range(data, b)
	if !left_ok || !right_ok || len(left) != len(right) {return false}
	for element, index in left {
		if shape {
			if !shape_equal(data, element.type, right[index].type) {return false}
		} else if !operands_equal(data, element.type, right[index].type) {
			return false
		}
	}
	return true
}

@(private="package", require_results)
retained_tuple_extent :: proc "contextless" (data: ^Artifact_Data, id: Type_ID, description: target.Description, depth: int) -> (u64, u64, Error) {
	if depth >= MAX_LAYOUT_DEPTH {return 0, 0, .Invalid_Type}
	elements, ok := retained_tuple_range(data, id)
	if !ok {return 0, 0, .Dangling_Reference}
	size, alignment := u64(0), u64(1)
	for element in elements {
		field_size, field_align, error := extent_rec(data, element.type, description, depth + 1)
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
