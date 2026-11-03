package semantic

@(private="package", require_results)
retained_dynamic_array :: proc(artifact: Artifact, elem: Type_ID) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if elem == 0 || u64(elem) > u64(len(data.types)) {return 0, .Invalid_Type}
	return append_type(data, Type_Info{kind = .Dynamic_Array, elem_a = elem})
}

@(private="package", require_results)
retained_fixed_dynamic_array :: proc(artifact: Artifact, elem: Type_ID, capacity: u64) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if elem == 0 || u64(elem) > u64(len(data.types)) {return 0, .Invalid_Type}
	if capacity > u64(max(i64)) {return 0, .Invalid_Value}
	return append_type(data, Type_Info{kind = .Fixed_Dynamic_Array, elem_a = elem, count = capacity})
}
