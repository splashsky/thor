package semantic

import "../target"

@(private="package")
Retained_Untyped_Kind :: enum {
	Invalid,
	Bool,
	Integer,
	Float,
	Complex,
	Quaternion,
	String,
	Rune,
	Nil,
	Uninit,
}

@(private="package")
Retained_Basic :: struct {
	typed: target.Basic_Kind,
	untyped: Retained_Untyped_Kind,
}

@(private="package", require_results)
retained_typed_basic :: proc(artifact: Artifact, kind: target.Basic_Kind) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if kind <= .Invalid || kind > .F64be {return 0, .Invalid_Kind}
	canonical := target.Basic_Kind.U8 if kind == .Byte else kind
	return append_type(data, Type_Info{kind = .Basic, basic = {typed = canonical}})
}

@(private="package", require_results)
retained_untyped_basic :: proc(artifact: Artifact, kind: Retained_Untyped_Kind) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if kind <= .Invalid || kind > .Uninit {return 0, .Invalid_Kind}
	return append_type(data, Type_Info{kind = .Basic, basic = {untyped = kind}})
}

@(private="package", require_results)
retained_basic_info :: proc(artifact: Artifact, id: Type_ID) -> (Retained_Basic, Error) {
	canonical, error := type_identity(artifact, id)
	if error != .None {return {}, error}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {return {}, info_error}
	if info.kind != .Basic {return {}, .Invalid_Kind}
	return info.basic, .None
}

@(private="package", require_results)
retained_legacy_basic :: proc "contextless" (info: Type_Info) -> target.Basic_Kind {
	#partial switch info.kind {
	case .Basic:
		return info.basic.typed if info.basic.untyped == .Invalid else .Invalid
	case .Boolean:
		switch info.bits {
		case 0: return .Bool
		case 8: return .B8
		case 16: return .B16
		case 32: return .B32
		case 64: return .B64
		case: return .Invalid
		}
	case .Integer:
		if info.bits == UINTPTR_BITS && !info.signed {return .Uintptr}
		switch info.bits {
		case 0: return .Int if info.signed else .Uint
		case 8: return .I8 if info.signed else .U8
		case 16: return .I16 if info.signed else .U16
		case 32: return .I32 if info.signed else .U32
		case 64: return .I64 if info.signed else .U64
		case 128: return .I128 if info.signed else .U128
		case: return .Invalid
		}
	case .Float:
		switch info.bits {
		case 16: return .F16
		case 32: return .F32
		case 64: return .F64
		case: return .Invalid
		}
	case .String: return .String
	case .CString: return .CString
	case .Raw_Pointer: return .Rawptr
	case .Any: return .Any
	case .Typeid: return .Typeid
	}
	return .Invalid
}
