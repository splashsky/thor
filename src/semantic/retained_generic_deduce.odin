package semantic

import "core:mem"

@(require_results)
retained_deduce_polymorphic_argument :: proc(artifact: Artifact, pattern, argument: Type_ID, variables: []Type_ID, inferred: []Type_ID, scratch: mem.Allocator) -> (bool, Error) {
	if scratch.procedure == nil {return false, .Invalid_Allocator}
	data, data_error := artifact_writable(artifact)
	if data_error != .None {return false, data_error}
	if len(variables) != len(inferred) {return false, .Invalid_Value}
	if pattern == 0 || u64(pattern) > u64(len(data.types)) ||
	   argument == 0 || u64(argument) > u64(len(data.types)) {return false, .Invalid_Type}
	for variable, index in variables {
		if variable == 0 || u64(variable) > u64(len(data.types)) || data.types[int(variable) - 1].kind != .Poly {
			return false, .Invalid_Type
		}
		for earlier in variables[:index] {
			if earlier == variable {return false, .Invalid_Value}
		}
		if inferred[index] != 0 {
			path: [65]Type_ID
			if !retained_type_proven(data, inferred[index], &path, 0) {return false, .Uncovered_Construct}
		}
	}
	work: []Type_ID
	fresh: []bool
	if len(variables) > 0 {
		work = make([]Type_ID, len(variables), scratch)
		if work == nil {return false, .Allocation_Failed}
		defer delete(work, scratch)
		fresh = make([]bool, len(variables), scratch)
		if fresh == nil {return false, .Allocation_Failed}
		defer delete(fresh, scratch)
		copy(work, inferred)
	}
	matched, match_error := retained_generic_deduce_type(artifact, data, pattern, argument, variables, work, fresh, 0)
	if match_error == .None && matched {copy(inferred, work)}
	return matched, match_error
}

@(private="package", require_results)
retained_generic_deduce_type :: proc(artifact: Artifact, data: ^Artifact_Data, pattern, argument: Type_ID, variables: []Type_ID, inferred: []Type_ID, fresh: []bool, depth: int) -> (bool, Error) {
	if depth >= 64 {return false, .Uncovered_Construct}
	pattern_id, pattern_error := type_identity(artifact, pattern)
	if pattern_error != .None {return false, pattern_error}
	info := data.types[int(pattern_id) - 1]
	#partial switch info.kind {
	case .Basic:
		path: [65]Type_ID
		if !retained_type_proven(data, pattern_id, &path, 0) ||
		   !retained_type_proven(data, argument, &path, 0) {return false, .Uncovered_Construct}
		return types_equal(artifact, pattern_id, argument)
	case .Pointer, .Multi_Pointer, .Slice, .Dynamic_Array, .Map, .Array:
		path: [65]Type_ID
		if !retained_type_proven(data, argument, &path, 0) {return false, .Uncovered_Construct}
		argument_id, argument_error := type_identity(artifact, argument)
		if argument_error != .None {return false, argument_error}
		actual := data.types[int(argument_id) - 1]
		if info.kind == .Map {
			if actual.kind != .Map {return false, .None}
			matched, match_error := retained_generic_deduce_type(artifact, data, info.elem_a, actual.elem_a, variables, inferred, fresh, depth + 1)
			if !matched || match_error != .None {return matched, match_error}
			return retained_generic_deduce_type(artifact, data, info.elem_b, actual.elem_b, variables, inferred, fresh, depth + 1)
		} else if info.kind == .Array {
			if !retained_array_count_proven(info.count) {return false, .Uncovered_Construct}
			if actual.kind == .Enumerated_Array {return false, .None}
			if actual.kind != .Array {return false, .Uncovered_Construct}
			if info.count != actual.count {return false, .None}
		} else if info.kind == .Slice || info.kind == .Dynamic_Array {
			if actual.kind != info.kind {return false, .None}
		} else if actual.kind != .Pointer && actual.kind != .Multi_Pointer {
			return false, .None
		}
		return retained_generic_deduce_type(artifact, data, info.elem_a, actual.elem_a, variables, inferred, fresh, depth + 1)
	case .Poly:
	case:
		return false, .Uncovered_Construct
	}
	index := -1
	for variable, i in variables {
		if variable == pattern_id {index = i; break}
	}
	if index < 0 {return false, .Uncovered_Construct}
	basic, basic_error := retained_basic_info(artifact, argument)
	if basic_error != .None && basic_error != .Invalid_Kind {return false, basic_error}
	if basic_error == .None && (basic.untyped == .Nil || basic.untyped == .Uninit) {
		return false, .Uncovered_Construct
	}
	actual, actual_error := retained_default_type(artifact, argument)
	if actual_error != .None {return false, actual_error}
	path: [65]Type_ID
	if !retained_type_proven(data, actual, &path, 0) {return false, .Uncovered_Construct}
	if inferred[index] == 0 {
		inferred[index], fresh[index] = actual, true
	} else if fresh[index] {
		return types_equal(artifact, inferred[index], actual)
	}
	return true, .None
}
