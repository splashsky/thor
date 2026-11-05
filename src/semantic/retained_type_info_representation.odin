package semantic

import "../target"

@(private="package")
Retained_Type_Info_Representation :: struct {
	variant: Retained_Runtime_Entity,
	size: u64,
	align: u64,
}

@(private="package", require_results)
retained_type_info_representation :: proc(artifact: Artifact, type: Type_ID, description: target.Description) -> (Retained_Type_Info_Representation, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	canonical, identity_error := type_identity(artifact, type)
	if identity_error != .None {return {}, identity_error}
	if !target.valid_description(description) {return {}, .Invalid_Kind}
	path: [65]Type_ID
	if !retained_type_proven(data, canonical, &path, 0) {return {}, .Uncovered_Construct}
	info := data.types[int(canonical) - 1]
	variant := Retained_Runtime_Entity.Invalid
	#partial switch info.kind {
	case .Distinct:
		variant = .Type_Info_Named
	case .Pointer:
		variant = .Type_Info_Pointer
	case .Multi_Pointer:
		variant = .Type_Info_Multi_Pointer
	case .SOA_Pointer:
		variant = .Type_Info_Soa_Pointer
	case .Array:
		variant = .Type_Info_Array
	case .Enumerated_Array:
		variant = .Type_Info_Enumerated_Array
	case .Slice:
		variant = .Type_Info_Slice
	case .Dynamic_Array:
		variant = .Type_Info_Dynamic_Array
	case .Fixed_Dynamic_Array:
		variant = .Type_Info_Fixed_Capacity_Dynamic_Array
	case .Map:
		variant = .Type_Info_Map
	case .Struct:
		variant = .Type_Info_Struct
	case .Union:
		variant = .Type_Info_Union
	case .Enum:
		variant = .Type_Info_Enum
	case .Tuple:
		variant = .Type_Info_Parameters
	case .Proc:
		variant = .Type_Info_Procedure
	case .Bit_Set:
		variant = .Type_Info_Bit_Set
	case .SIMD:
		variant = .Type_Info_Simd_Vector
	case .Matrix:
		variant = .Type_Info_Matrix
	case .Bit_Field:
		variant = .Type_Info_Bit_Field
	case .Basic, .Boolean, .Integer, .Float, .String, .Any, .CString, .Typeid, .Raw_Pointer:
		basic := retained_legacy_basic(info)
		switch basic {
		case .Bool, .B8, .B16, .B32, .B64:
			variant = .Type_Info_Boolean
		case .I8, .U8, .Byte, .I16, .U16, .I32, .U32, .I64, .U64, .I128, .U128,
		     .Int, .Uint, .Uintptr, .I16le, .U16le, .I32le, .U32le, .I64le, .U64le,
		     .I128le, .U128le, .I16be, .U16be, .I32be, .U32be, .I64be, .U64be, .I128be, .U128be:
			variant = .Type_Info_Integer
		case .Rune:
			variant = .Type_Info_Rune
		case .F16, .F32, .F64, .F16le, .F32le, .F64le, .F16be, .F32be, .F64be:
			variant = .Type_Info_Float
		case .Complex32, .Complex64, .Complex128:
			variant = .Type_Info_Complex
		case .Quaternion64, .Quaternion128, .Quaternion256:
			variant = .Type_Info_Quaternion
		case .Rawptr:
			variant = .Type_Info_Pointer
		case .String, .CString, .String16, .CString16:
			variant = .Type_Info_String
		case .Any:
			variant = .Type_Info_Any
		case .Typeid:
			variant = .Type_Info_Type_Id
		case .Invalid:
			return {}, .Uncovered_Construct
		}
	}
	if variant == .Invalid {return {}, .Uncovered_Construct}
	size, alignment, extent_error := retained_type_extent(artifact, canonical, description)
	if extent_error != .None {return {}, extent_error}
	return {variant, size, alignment}, .None
}
