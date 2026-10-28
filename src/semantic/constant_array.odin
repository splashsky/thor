package semantic

// One explicitly initialized array element. Its index is zero-based and the
// value identifies an already-recorded constant in the same artifact.
Array_Constant_Element :: struct {
	index: u64,
	value: Constant_ID,
}

@(private="package")
Array_Constant_Record :: struct {
	owner: Constant_ID,
	start: u32,
	count: u32,
}

@(private="package", require_results)
array_constant_base :: proc "contextless" (artifact: Artifact, id: Type_ID) -> (Type_ID, bool) {
	current := id
	for _ in 0..=64 {
		canonical, err := type_identity(artifact, current)
		if err != .None { return 0, false }
		info, info_error := type_info(artifact, canonical)
		if info_error != .None { return 0, false }
		if info.kind != .Distinct { return canonical, true }
		current = info.elem_a
	}
	return 0, false
}

// Copies explicit elements into the artifact; absent indices stay absent.
@(require_results)
artifact_constant_array :: proc(artifact: Artifact, type: Type_ID, elements: []Array_Constant_Element) -> (Constant_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None { return 0, data_error }
	base, base_ok := array_constant_base(artifact, type)
	if !base_ok { return 0, .Invalid_Type }
	info, info_error := type_info(artifact, base)
	if info_error != .None { return 0, info_error }
	if info.kind != .Array { return 0, .Invalid_Kind }
	for element, i in elements {
		if element.index >= info.count { return 0, .Invalid_Value }
		if element.value == 0 || u64(element.value) > u64(len(data.constants)) { return 0, .Invalid_Constant }
		value_type := data.constants[int(element.value)-1].type
		if value_type == 0 { return 0, .Invalid_Type }
		equal, equal_error := types_equal(artifact, value_type, info.elem_a)
		if equal_error != .None { return 0, equal_error }
		if !equal { return 0, .Invalid_Type }
		for prior in elements[:i] { if prior.index == element.index { return 0, .Invalid_Value } }
	}
	if u64(len(data.constants)) >= u64(max(u32)) || u64(len(data.array_elements)) + u64(len(elements)) > u64(max(u32)) || u64(len(data.array_constants)) >= u64(max(u32)) { return 0, .Too_Large }
	if reserve(&data.constants, len(data.constants)+1) != nil || reserve(&data.array_constants, len(data.array_constants)+1) != nil || reserve(&data.array_elements, len(data.array_elements)+len(elements)) != nil { return 0, .Allocation_Failed }
	id := Constant_ID(len(data.constants)+1)
	start := u32(len(data.array_elements))
	for element in elements { append(&data.array_elements, element) }
	append(&data.array_constants, Array_Constant_Record{owner = id, start = start, count = u32(len(elements))})
	append(&data.constants, Constant{type = type, kind = .Array})
	return id, .None
}

// Returns an explicitly initialized element, or found=false for an absent one.
@(require_results)
array_constant_element :: proc(artifact: Artifact, id: Constant_ID, index: u64) -> (Constant_ID, bool, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None { return 0, false, data_error }
	if id == 0 || u64(id) > u64(len(data.constants)) { return 0, false, .Invalid_Constant }
	constant := data.constants[int(id)-1]
	if constant.kind != .Array { return 0, false, .Invalid_Kind }
	base, base_ok := array_constant_base(artifact, constant.type)
	if !base_ok { return 0, false, .Invalid_Type }
	info, info_error := type_info(artifact, base)
	if info_error != .None { return 0, false, info_error }
	if info.kind != .Array || index >= info.count { return 0, false, .Invalid_Value }
	for record in data.array_constants {
		if record.owner != id { continue }
		if u64(record.start)+u64(record.count) > u64(len(data.array_elements)) { return 0, false, .Dangling_Reference }
		for element in data.array_elements[record.start:record.start+record.count] {
			if element.index == index { return element.value, true, .None }
		}
		return 0, false, .None
	}
	return 0, false, .Dangling_Reference
}

@(private="package")
validate_array_constants :: proc "contextless" (data: ^Artifact_Data) -> Error {
	artifact := Artifact(data)
	for constant, i in data.constants {
		if constant.kind != .Array { continue }
		id := Constant_ID(i+1)
		base, base_ok := array_constant_base(artifact, constant.type)
		if !base_ok { return .Dangling_Reference }
		info, info_error := type_info(artifact, base)
		if info_error != .None || info.kind != .Array { return .Dangling_Reference }
		matches := 0
		for record in data.array_constants {
			if record.owner != id { continue }
			matches += 1
			if u64(record.start)+u64(record.count) > u64(len(data.array_elements)) { return .Dangling_Reference }
			elements := data.array_elements[record.start:record.start+record.count]
			for element, j in elements {
				if element.index >= info.count || element.value == 0 || u64(element.value) >= u64(id) { return .Dangling_Reference }
				value_type := data.constants[int(element.value)-1].type
				equal, err := types_equal(artifact, value_type, info.elem_a)
				if err != .None || !equal { return .Dangling_Reference }
				for prior in elements[:j] { if prior.index == element.index { return .Dangling_Reference } }
			}
		}
		if matches != 1 { return .Dangling_Reference }
	}
	end: u64
	previous: Constant_ID
	for record in data.array_constants {
		if record.owner == 0 || u64(record.owner) > u64(len(data.constants)) || data.constants[int(record.owner)-1].kind != .Array { return .Dangling_Reference }
		if record.owner <= previous || u64(record.start) != end { return .Dangling_Reference }
		end += u64(record.count)
		if end > u64(len(data.array_elements)) { return .Dangling_Reference }
		previous = record.owner
	}
	if end != u64(len(data.array_elements)) { return .Dangling_Reference }
	return .None
}
