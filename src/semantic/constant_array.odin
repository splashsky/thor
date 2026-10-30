package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"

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
	fill:  Constant_ID,
}

@(private="package", require_results)
array_constant_base :: proc "contextless" (artifact: Artifact, id: Type_ID) -> (Type_ID, bool) {
	current := id
	for {
		canonical, err := type_identity(artifact, current)
		if err != .None { return 0, false }
		info, info_error := type_info(artifact, canonical)
		if info_error != .None { return 0, false }
		if info.kind != .Distinct { return canonical, true }
		current = info.elem_a
	}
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

// Records a fixed array whose every element is the same typed constant.
@(require_results)
artifact_constant_array_fill :: proc(artifact: Artifact, type: Type_ID, value: Constant_ID) -> (Constant_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None { return 0, data_error }
	base, base_ok := array_constant_base(artifact, type)
	if !base_ok { return 0, .Invalid_Type }
	info, info_error := type_info(artifact, base)
	if info_error != .None { return 0, info_error }
	if info.kind != .Array { return 0, .Invalid_Kind }
	if value == 0 || u64(value) > u64(len(data.constants)) { return 0, .Invalid_Constant }
	value_type := data.constants[int(value)-1].type
	if value_type == 0 { return 0, .Invalid_Type }
	equal, equal_error := types_equal(artifact, value_type, info.elem_a)
	if equal_error != .None { return 0, equal_error }
	if !equal { return 0, .Invalid_Type }
	id, create_error := artifact_constant_array(artifact, type, nil)
	if create_error != .None { return 0, create_error }
	data.array_constants[len(data.array_constants)-1].fill = value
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
		if record.fill != 0 { return record.fill, true, .None }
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
			if record.fill != 0 {
				if u64(record.fill) >= u64(id) || record.count != 0 { return .Dangling_Reference }
				value_type := data.constants[int(record.fill)-1].type
				equal, err := types_equal(artifact, value_type, info.elem_a)
				if err != .None || !equal { return .Dangling_Reference }
			}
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

// Checks a nil array element and retains a typed constant where permitted.
@(require_results)
check_composite_nil :: proc(artifact: Artifact, goal: Type_ID, span: source.Span, spelling, goal_spelling: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (Operand, int, Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	accepts, constant, err := composite_nil_kind(artifact, goal)
	if err != .None { return {}, 0, err }
	if !accepts {
		rendered := assign_goal_spelling(artifact, goal, goal_spelling, description, scratch)
		message, ok := compose_convert(&state, spelling, rendered, "untyped nil")
		if !ok { state.exhausted = true; return {}, drained(&state) }
		append_message(&state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Convert the value to a compatible element type."})
		return {}, drained(&state)
	}
	answer := Operand{type = goal, known_nil = true}
	if constant {
		data, data_error := artifact_writable(artifact)
		if data_error != .None { return {}, 0, data_error }
		if u64(len(data.constants)) >= u64(max(u32)) { return {}, 0, .Too_Large }
		if reserve(&data.constants, len(data.constants) + 1) != nil { return {}, 0, .Allocation_Failed }
		append(&data.constants, Constant{type = goal, kind = .Nil})
		answer.constant = Constant_ID(len(data.constants))
	}
	return answer, drained(&state)
}

@(private="package", require_results)
composite_nil_kind :: proc "contextless" (artifact: Artifact, goal: Type_ID) -> (accepts, constant: bool, error: Error) {
	current := goal
	for {
		canonical, err := type_identity(artifact, current)
		if err != .None { return false, false, err }
		info, info_error := type_info(artifact, canonical)
		if info_error != .None { return false, false, info_error }
		if info.kind == .Distinct { current = info.elem_a; continue }
		#partial switch info.kind {
		case .Pointer, .Multi_Pointer, .Proc, .Map, .Slice, .Enum, .Bit_Set:
			return true, true, .None
		case .Union:
			data, data_error := artifact_data(artifact)
			if data_error != .None { return false, false, data_error }
			policy, found := find_policy(data, canonical)
			if !found { return false, false, .Unresolved }
			if policy.nil_policy == .No_Nil { return false, false, .None }
			return true, true, .None
		case .Any, .CString, .Typeid, .Raw_Pointer:
			return true, false, .None
		}
		return false, false, .None
	}
}

// Preserves a nil element through a valid array-element conversion.
@(require_results)
convert_nil_array_element :: proc(artifact: Artifact, id: Constant_ID, goal: Type_ID, description: target.Description, scratch: mem.Allocator) -> (Constant_ID, bool, Error) {
	info, err := constant_info(artifact, id)
	if err != .None { return 0, false, err }
	if info.kind != .Nil || info.type == 0 { return 0, false, .Invalid_Kind }
	equal, equal_error := types_equal(artifact, info.type, goal)
	if equal_error != .None { return 0, false, equal_error }
	if equal { return id, true, .None }
	goal_id, goal_error := type_identity(artifact, goal)
	if goal_error != .None { return 0, false, goal_error }
	goal_info, goal_info_error := type_info(artifact, goal_id)
	if goal_info_error != .None { return 0, false, goal_info_error }
	if goal_info.kind != .Raw_Pointer { return 0, false, .None }
	side, side_error := classify(artifact, Operand{type = info.type, constant = id, known_nil = true}, description)
	if side_error != .None { return 0, false, side_error }
	data, data_error := artifact_writable(artifact)
	if data_error != .None { return 0, false, data_error }
	conversion, conversion_error := convert_argument(artifact, data, goal, side, description, scratch)
	if conversion_error != .None { return 0, false, conversion_error }
	if conversion.kind != .Fits { return 0, false, .None }
	if u64(len(data.constants)) >= u64(max(u32)) { return 0, false, .Too_Large }
	if reserve(&data.constants, len(data.constants) + 1) != nil { return 0, false, .Allocation_Failed }
	append(&data.constants, Constant{type = goal, kind = .Nil})
	return Constant_ID(len(data.constants)), true, .None
}
