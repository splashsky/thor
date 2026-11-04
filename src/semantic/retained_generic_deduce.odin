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
	if data.types[int(pattern) - 1].kind != .Poly {return false, .Uncovered_Construct}
	index := -1
	for variable, i in variables {
		if variable == pattern {index = i; break}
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
	if inferred[index] == 0 {inferred[index] = actual}
	return true, .None
}
