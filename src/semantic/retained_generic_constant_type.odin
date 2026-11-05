package semantic

import "../target"

@(private="package", require_results)
retained_generic_constant_type :: proc(artifact: Artifact, type: Type_ID) -> (bool, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	path: [65]Type_ID
	if !retained_type_proven(data, type, &path, 0) {return false, .None}
	current := type
	for _ in 0..=len(data.types) {
		base, base_error := retained_underlying_type(artifact, current)
		if base_error != .None {return false, base_error}
		info := data.types[int(base) - 1]
		#partial switch info.kind {
		case .Enum, .Array, .Enumerated_Array, .SIMD, .Matrix:
			if info.elem_a == 0 {return false, .Invalid_Type}
			current = info.elem_a
		case .Bit_Set, .Proc:
			return true, .None
		case:
			if retained_legacy_basic(info) == target.Basic_Kind.Typeid {return true, .None}
			_, class_error := retained_value_class(artifact, base)
			if class_error == .Invalid_Kind {return false, .None}
			return class_error == .None, class_error
		}
	}
	return false, .Dangling_Reference
}
