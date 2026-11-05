package semantic

import "../target"

@(private="package")
Retained_Pointer_Subtype_ID :: distinct u32

@(private="package")
Retained_Pointer_Subtype :: struct {
	source, destination: Type_ID,
	layout: target.Layout,
	offset: u64,
	count: int,
	load_pointer: bool,
	path: [64]Symbol_ID,
}

@(private="package")
Retained_Pointer_Subtype_Info :: struct {
	source, destination: Type_ID,
	offset: u64,
	count: int,
	load_pointer: bool,
}

@(private="package")
Retained_Subtype_Frame :: struct {
	type: Type_ID,
	index: int,
	offset: u64,
}

@(private="package", require_results)
retained_find_pointer_subtype :: proc(artifact: Artifact, source, destination: Type_ID, description: target.Description) -> (Retained_Pointer_Subtype, bool, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, false, error}
	_, source_error := type_identity(artifact, source)
	if source_error != .None {return {}, false, source_error}
	_, destination_error := type_identity(artifact, destination)
	if destination_error != .None {return {}, false, destination_error}
	if data.retained_layout_bound && data.retained_layout != description.layout {return {}, false, .Invalid_Kind}
	path: [65]Type_ID
	if !retained_type_proven(data, source, &path, 0) ||
	   !retained_type_proven(data, destination, &path, 0) {return {}, false, .Uncovered_Construct}
	source_base, source_base_error := retained_underlying_type(artifact, source)
	if source_base_error != .None {return {}, false, source_base_error}
	destination_base, destination_base_error := retained_underlying_type(artifact, destination)
	if destination_base_error != .None {return {}, false, destination_base_error}
	from, to := data.types[int(source_base) - 1], data.types[int(destination_base) - 1]
	if from.kind != .Pointer || to.kind != .Pointer {return {}, false, .Uncovered_Construct}
	_, _, pointer_extent_error := retained_type_extent(artifact, source, description)
	if pointer_extent_error != .None {return {}, false, pointer_extent_error}
	root, root_error := retained_underlying_type(artifact, from.elem_a)
	if root_error != .None {return {}, false, root_error}
	goal, goal_error := retained_underlying_type(artifact, to.elem_a)
	if goal_error != .None {return {}, false, goal_error}
	if data.types[int(root) - 1].kind != .Struct || data.types[int(goal) - 1].kind != .Struct {
		return {}, false, .Uncovered_Construct
	}
	if data.types[int(root) - 1].retained_soa || data.types[int(goal) - 1].retained_soa {
		return {}, false, .Uncovered_Construct
	}
	same, same_error := types_equal(artifact, source, destination)
	if same_error != .None || same {return {}, false, same_error}
	result := Retained_Pointer_Subtype{source = source, destination = destination, layout = description.layout}
	frames: [64]Retained_Subtype_Frame
	frames[0] = {type = root}
	depth := 1
	for depth > 0 {
		frame := &frames[depth - 1]
		info := data.types[int(frame.type) - 1]
		for frame.index < len(data.symbols) && data.symbols[frame.index].scope != info.members {frame.index += 1}
		if frame.index == len(data.symbols) {
			depth -= 1
			continue
		}
		symbol_id := Symbol_ID(frame.index + 1)
		symbol := data.symbols[frame.index]
		frame.index += 1
		scope := retained_field_using_target(data, info.members, symbol_id)
		if scope == 0 && !retained_field_subtype(data, symbol_id) {continue}
		if symbol.kind != .Variable {return {}, false, .Uncovered_Construct}
		field_base, field_error := retained_underlying_type(artifact, symbol.type)
		if field_error != .None {return {}, false, field_error}
		field := data.types[int(field_base) - 1]
		load_pointer := field.kind == .Pointer
		if field.kind == .SOA_Pointer {return {}, false, .Uncovered_Construct}
		if load_pointer {
			equal, equal_error := types_equal(artifact, symbol.type, destination)
			if equal_error != .None {return {}, false, equal_error}
			if !equal {return {}, false, .Uncovered_Construct}
			pointee, pointee_error := retained_underlying_type(artifact, field.elem_a)
			if pointee_error != .None {return {}, false, pointee_error}
			pointed := data.types[int(pointee) - 1]
			if pointed.kind != .Struct || pointed.retained_soa || scope != 0 && pointed.members != scope {
				return {}, false, .Uncovered_Construct
			}
		} else {
			if field.kind != .Struct {continue}
			if field.retained_soa || scope != 0 && field.members != scope {return {}, false, .Uncovered_Construct}
		}
		at, offset_error := retained_field_offset(artifact, frame.type, symbol_id, description)
		if offset_error != .None {return {}, false, offset_error}
		offset, addition_error := retained_layout_add(frame.offset, at)
		if addition_error != .None {return {}, false, addition_error}
		result.path[depth - 1] = symbol_id
		if load_pointer {
			result.count = depth
			result.offset = offset
			result.load_pointer = true
			return result, true, .None
		}
		equal, equal_error := types_equal(artifact, symbol.type, to.elem_a)
		if equal_error != .None {return {}, false, equal_error}
		if equal {
			result.count = depth
			result.offset = offset
			return result, true, .None
		}
		for active in frames[:depth] {
			if data.types[int(active.type) - 1].members == field.members {return {}, false, .Uncovered_Construct}
		}
		if depth == len(frames) {return {}, false, .Uncovered_Construct}
		frames[depth] = {type = field_base, offset = offset}
		depth += 1
	}
	return {}, false, .None
}

@(private="package", require_results)
retained_record_pointer_subtype :: proc(artifact: Artifact, source, destination: Type_ID, description: target.Description) -> (Retained_Pointer_Subtype_ID, bool, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, false, error}
	record, found, find_error := retained_find_pointer_subtype(artifact, source, destination, description)
	if find_error != .None || !found {return 0, found, find_error}
	if u64(len(data.pointer_subtypes)) >= u64(max(u32)) {return 0, false, .Too_Large}
	if data.pointer_subtypes == nil {
		items, allocation_error := make([dynamic]Retained_Pointer_Subtype, 0, 4, data.allocator)
		if allocation_error != nil || cap(items) < 4 {delete(items); return 0, false, .Allocation_Failed}
		data.pointer_subtypes = items
	}
	if reserve(&data.pointer_subtypes, len(data.pointer_subtypes) + 1) != nil {return 0, false, .Allocation_Failed}
	append(&data.pointer_subtypes, record)
	return Retained_Pointer_Subtype_ID(len(data.pointer_subtypes)), true, .None
}

@(private="package", require_results)
retained_pointer_subtype_info :: proc(artifact: Artifact, id: Retained_Pointer_Subtype_ID, description: target.Description) -> (Retained_Pointer_Subtype_Info, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	if id == 0 || u64(id) > u64(len(data.pointer_subtypes)) {return {}, .Invalid_Value}
	record := data.pointer_subtypes[int(id) - 1]
	if record.layout != description.layout {return {}, .Invalid_Kind}
	current, found, find_error := retained_find_pointer_subtype(artifact, record.source, record.destination, description)
	if find_error != .None {return {}, find_error}
	if !found || current.count != record.count || current.offset != record.offset ||
	   current.load_pointer != record.load_pointer {return {}, .Uncovered_Construct}
	for i in 0..<record.count {
		if current.path[i] != record.path[i] {return {}, .Uncovered_Construct}
	}
	return {record.source, record.destination, record.offset, record.count, record.load_pointer}, .None
}

@(private="package", require_results)
retained_pointer_subtype_step :: proc(artifact: Artifact, id: Retained_Pointer_Subtype_ID, index: int, description: target.Description) -> (Symbol_ID, Error) {
	info, error := retained_pointer_subtype_info(artifact, id, description)
	if error != .None {return 0, error}
	if index < 0 || index >= info.count {return 0, .Invalid_Value}
	data := (^Artifact_Data)(artifact)
	return data.pointer_subtypes[int(id) - 1].path[index], .None
}
