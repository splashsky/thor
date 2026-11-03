package semantic

import "../target"

@(private="package", require_results)
retained_simd_type :: proc(artifact: Artifact, element: Type_ID, count: u64) -> (Type_ID, Error) {
	if count == 0 || count > 64 || count & (count - 1) != 0 {return 0, .Invalid_Value}
	underlying, error := retained_underlying_type(artifact, element)
	if error != .None {return 0, error}
	info, info_error := type_info(artifact, underlying)
	if info_error != .None {return 0, info_error}
	kind := retained_legacy_basic(info)
	if !(kind >= target.Basic_Kind.Bool && kind <= .B64 ||
	     kind >= .I8 && kind <= .U64 ||
	     kind >= .Rune && kind <= .F64 ||
	     kind == .Rawptr) {
		return 0, .Invalid_Kind
	}
	data, data_error := artifact_writable(artifact)
	if data_error != .None {return 0, data_error}
	return append_type(data, Type_Info{kind = .SIMD, elem_a = element, count = count})
}
