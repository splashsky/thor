package semantic

import "../target"

@(private="package")
Retained_Value_Class :: enum {
	Bool,
	Integer,
	Float,
	Complex,
	Quaternion,
	String,
	Pointer,
}

@(private="package", require_results)
retained_default_type :: proc(artifact: Artifact, type: Type_ID) -> (Type_ID, Error) {
	basic, error := retained_basic_info(artifact, type)
	if error == .Invalid_Kind {return type, .None}
	if error != .None {return 0, error}
	kind: target.Basic_Kind
	switch basic.untyped {
	case .Invalid, .Nil, .Uninit: return type, .None
	case .Bool:       kind = .Bool
	case .Integer:    kind = .Int
	case .Float:      kind = .F64
	case .Complex:    kind = .Complex128
	case .Quaternion: kind = .Quaternion256
	case .String:     kind = .String
	case .Rune:       kind = .Rune
	}
	return retained_typed_basic(artifact, kind)
}

@(private="package", require_results)
retained_underlying_type :: proc(artifact: Artifact, type: Type_ID) -> (Type_ID, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	current := type
	for _ in 0..=len(data.types) {
		canonical, identity_error := type_identity(artifact, current)
		if identity_error != .None {return 0, identity_error}
		info, info_error := type_info(artifact, canonical)
		if info_error != .None {return 0, info_error}
		if info.kind != .Distinct {return canonical, .None}
		if info.elem_a == 0 {return 0, .Invalid_Type}
		current = info.elem_a
	}
	return 0, .Dangling_Reference
}

@(private="package", require_results)
retained_underlying_basic :: proc(artifact: Artifact, type: Type_ID) -> (Retained_Basic, Error) {
	underlying, error := retained_underlying_type(artifact, type)
	if error != .None {return {}, error}
	return retained_basic_info(artifact, underlying)
}

@(private="package", require_results)
retained_value_class :: proc(artifact: Artifact, type: Type_ID) -> (Retained_Value_Class, Error) {
	basic, error := retained_underlying_basic(artifact, type)
	if error != .None {return {}, error}
	#partial switch basic.untyped {
	case .Bool:       return .Bool, .None
	case .Integer, .Rune: return .Integer, .None
	case .Float:      return .Float, .None
	case .Complex:    return .Complex, .None
	case .Quaternion: return .Quaternion, .None
	case .String:     return .String, .None
	case .Nil, .Uninit: return {}, .Invalid_Kind
	}
	#partial switch basic.typed {
	case .Bool, .B8, .B16, .B32, .B64: return .Bool, .None
	case .I8, .U8, .Byte, .I16, .U16, .I32, .U32, .I64, .U64, .I128, .U128, .Rune, .Int, .Uint, .Uintptr,
	     .I16le, .U16le, .I32le, .U32le, .I64le, .U64le, .I128le, .U128le,
	     .I16be, .U16be, .I32be, .U32be, .I64be, .U64be, .I128be, .U128be:
		return .Integer, .None
	case .F16, .F32, .F64, .F16le, .F32le, .F64le, .F16be, .F32be, .F64be:
		return .Float, .None
	case .Complex32, .Complex64, .Complex128: return .Complex, .None
	case .Quaternion64, .Quaternion128, .Quaternion256: return .Quaternion, .None
	case .String, .CString, .String16, .CString16: return .String, .None
	case .Rawptr: return .Pointer, .None
	}
	return {}, .Invalid_Kind
}

@(private="package", require_results)
retained_unary_allowed :: proc(artifact: Artifact, type: Type_ID, op: Exact_Unary) -> (bool, Error) {
	class, error := retained_value_class(artifact, type)
	if error != .None {return false, error}
	switch op {
	case .Plus, .Negate:
		return class == .Integer || class == .Float || class == .Complex || class == .Quaternion, .None
	case .Complement:
		return class == .Integer || class == .Bool, .None
	case .Not:
		return class == .Bool, .None
	}
	return false, .Invalid_Kind
}

@(private="package", require_results)
retained_binary_allowed :: proc(artifact: Artifact, type: Type_ID, op: Exact_Binary) -> (bool, Error) {
	class, error := retained_value_class(artifact, type)
	if error != .None {return false, error}
	numeric := class == .Integer || class == .Float || class == .Complex || class == .Quaternion
	switch op {
	case .Add: return numeric || class == .String, .None
	case .Sub, .Mul, .Div: return numeric, .None
	case .Rem, .Modulo, .Shl, .Shr: return class == .Integer, .None
	case .And, .Or, .Xor: return class == .Integer || class == .Bool, .None
	case .And_Not: return class == .Integer, .None
	case .Logical_And, .Logical_Or: return class == .Bool, .None
	}
	return false, .Invalid_Kind
}

@(private="package", require_results)
retained_comparison_allowed :: proc(artifact: Artifact, type: Type_ID, op: Exact_Comparison) -> (bool, Error) {
	class, error := retained_value_class(artifact, type)
	if error != .None {return false, error}
	switch op {
	case .Equal, .Not_Equal:
		return true, .None
	case .Less, .Less_Equal, .Greater, .Greater_Equal:
		return class == .Integer || class == .Float || class == .String || class == .Pointer, .None
	}
	return false, .Invalid_Kind
}

@(private="package", require_results)
retained_exact_destination :: proc(description: target.Description, kind: target.Basic_Kind) -> (Exact_Type, Error) {
	if !target.valid_description(description) {return {}, .Invalid_Value}
	destination := Exact_Type{size_bytes = target.basic_layout(description, kind).size}
	if description.byte_order == .Big {destination.endian = .Big}
	#partial switch kind {
	case .Bool, .B8, .B16, .B32, .B64:
		destination.kind = .Bool
	case .I8, .I16, .I32, .I64, .I128, .Int,
	     .I16le, .I32le, .I64le, .I128le, .I16be, .I32be, .I64be, .I128be:
		destination.kind, destination.signed = .Int, true
	case .Rune:
		destination.kind, destination.signed = .Rune, true
	case .U8, .Byte, .U16, .U32, .U64, .U128, .Uint, .Uintptr,
	     .U16le, .U32le, .U64le, .U128le, .U16be, .U32be, .U64be, .U128be:
		destination.kind = .Uint
	case .F16, .F32, .F64, .F16le, .F32le, .F64le, .F16be, .F32be, .F64be:
		destination.kind = .Float
	case .Complex32, .Complex64, .Complex128:
		destination.kind = .Complex
	case .Quaternion64, .Quaternion128, .Quaternion256:
		destination.kind = .Quaternion
	case .String, .CString:
		destination.kind = .String
	case:
		return {}, .Invalid_Kind
	}
	#partial switch kind {
	case .I16le, .I32le, .I64le, .I128le, .U16le, .U32le, .U64le, .U128le, .F16le, .F32le, .F64le:
		destination.endian = .Little
	case .I16be, .I32be, .I64be, .I128be, .U16be, .U32be, .U64be, .U128be, .F16be, .F32be, .F64be:
		destination.endian = .Big
	}
	return destination, .None
}

@(private="package", require_results)
retained_convert_to_typed :: proc(input: Retained_Check_Input, operand: Retained_Operand, destination: Type_ID) -> (Retained_Operand, Error) {
	if input.checker == nil {return {}, .Invalid_Value}
	if input.scratch.procedure == nil {return {}, .Invalid_Allocator}
	if operand.mode == .Invalid || operand.mode == .No_Value || operand.mode == .Type ||
	   operand.mode == .Builtin || operand.mode == .Procedure_Group ||
	   operand.type == 0 || destination == 0 {return {}, .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	_, destination_error := type_info(data.artifact, destination)
	if destination_error != .None {return {}, destination_error}
	source, source_error := retained_basic_info(data.artifact, operand.type)
	if source_error == .Invalid_Kind {return operand, .None}
	if source_error != .None {return {}, source_error}
	if source.untyped == .Invalid {return operand, .None}
	target_basic, target_error := retained_underlying_basic(data.artifact, destination)
	if target_error != .None {return {}, target_error}
	if target_basic.typed == .Invalid {return {}, .Invalid_Kind}
	exact_type, exact_type_error := retained_exact_destination(input.description, target_basic.typed)
	if exact_type_error != .None {return {}, exact_type_error}
	#partial switch source.untyped {
	case .Bool:
		if exact_type.kind != .Bool {return {}, .Invalid_Value}
	case .String:
		if exact_type.kind != .String {return {}, .Invalid_Value}
	case .Integer, .Rune, .Float:
		if exact_type.kind == .Bool || exact_type.kind == .String {return {}, .Invalid_Value}
	case .Complex:
		if operand.mode == .Constant {
			if exact_type.kind == .Int || exact_type.kind == .Uint || exact_type.kind == .Rune {return {}, .Truncates}
			if exact_type.kind != .Complex && exact_type.kind != .Quaternion {return {}, .Invalid_Value}
		} else if exact_type.kind == .Bool || exact_type.kind == .String {return {}, .Invalid_Value}
	case .Quaternion:
		if operand.mode == .Constant {
			if exact_type.kind == .Int || exact_type.kind == .Uint || exact_type.kind == .Rune {return {}, .Truncates}
			if exact_type.kind != .Quaternion {return {}, .Invalid_Value}
		} else if exact_type.kind == .Bool || exact_type.kind == .String {return {}, .Invalid_Value}
	case:
		return {}, .Invalid_Kind
	}
	result := operand
	result.type = destination
	if operand.mode != .Constant {return result, .None}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
	value := data.values[int(operand.exact) - 1].value
	output: [64]u8
	converted, convert_error := exact_convert(value, exact_type, output[:], input.scratch)
	if convert_error != .None {return {}, convert_error}
	id, store_error := retained_store_exact(data, 0, converted)
	if store_error != .None {return {}, store_error}
	result.exact = id
	return result, .None
}

@(private="package", require_results)
retained_nilable :: proc(artifact: Artifact, type: Type_ID) -> (bool, Error) {
	underlying, error := retained_underlying_type(artifact, type)
	if error != .None {return false, error}
	info, info_error := type_info(artifact, underlying)
	if info_error != .None {return false, info_error}
	#partial switch info.kind {
	case .Basic:
		#partial switch info.basic.typed {
		case .Rawptr, .Any, .CString, .CString16, .Typeid: return true, .None
		case: return false, .None
		}
	case .Pointer, .Multi_Pointer, .Slice, .Map, .Proc, .Enum, .Bit_Set, .Raw_Pointer, .Any, .CString, .Typeid:
		return true, .None
	case .Boolean, .Integer, .Float, .String, .Array, .Matrix:
		return false, .None
	}
	return false, .Invalid_Kind
}

@(private="package", require_results)
retained_is_assignable_to :: proc(input: Retained_Check_Input, operand: Retained_Operand, destination: Type_ID, allow_array_programming: bool) -> (bool, Error) {
	if input.checker == nil {return false, .Invalid_Value}
	if input.scratch.procedure == nil {return false, .Invalid_Allocator}
	data := (^Retained_Checker_Data)(input.checker)
	artifact := data.artifact
	_, destination_error := type_info(artifact, destination)
	if destination_error != .None {return false, destination_error}
	if operand.mode == .Invalid || operand.mode == .Builtin || operand.mode == .No_Value {return false, .None}
	if operand.mode == .Type || operand.mode == .Procedure_Group {return false, .Invalid_Kind}
	same, same_error := types_equal(artifact, operand.type, destination)
	if same_error != .None {return false, same_error}
	if same {return true, .None}
	source_basic, source_error := retained_basic_info(artifact, operand.type)
	if source_error != .None && source_error != .Invalid_Kind {return false, source_error}
	if source_error == .None {
		#partial switch source_basic.untyped {
		case .Uninit: return true, .None
		case .Nil: return retained_nilable(artifact, destination)
		case:
		}
	}
	source_base, source_base_error := retained_underlying_type(artifact, operand.type)
	if source_base_error != .None {return false, source_base_error}
	source_info, source_info_error := type_info(artifact, source_base)
	if source_info_error != .None {return false, source_info_error}
	if source_info.kind == .Poly {return false, .Invalid_Kind}
	target_base, target_base_error := retained_underlying_type(artifact, destination)
	if target_base_error != .None {return false, target_base_error}
	target_info, target_info_error := type_info(artifact, target_base)
	if target_info_error != .None {return false, target_info_error}
	if target_info.kind == .Any || target_info.kind == .Basic && target_info.basic.typed == .Any {
		if operand.mode == .Context {return false, .Invalid_Kind}
		return true, .None
	}
	if target_info.kind == .Array && allow_array_programming {
		return retained_is_assignable_to(input, operand, target_info.elem_a, allow_array_programming)
	}
	if target_info.kind == .Matrix {
		if target_info.rows != target_info.cols {return false, .None}
		return retained_is_assignable_to(input, operand, target_info.elem_a, allow_array_programming)
	}
	if source_error == .None && source_basic.untyped != .Invalid {
		if target_info.kind != .Basic {return false, .Invalid_Kind}
		exact_type, exact_type_error := retained_exact_destination(input.description, target_info.basic.typed)
		if exact_type_error != .None {return false, exact_type_error}
		if operand.mode == .Constant {
			if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return false, .Invalid_Value}
			output: [64]u8
			_, exact_error := exact_convert(data.values[int(operand.exact) - 1].value, exact_type, output[:], input.scratch)
			if exact_error == .Invalid_Value || exact_error == .Overflow || exact_error == .Truncates {
				return false, .None
			}
			if exact_error != .None {return false, exact_error}
			return true, .None
		}
		#partial switch source_basic.untyped {
		case .Bool: return exact_type.kind == .Bool, .None
		case .Integer, .Rune: return exact_type.kind == .Int || exact_type.kind == .Uint || exact_type.kind == .Rune, .None
		case .Float: return exact_type.kind == .Float, .None
		case .Complex: return exact_type.kind == .Complex || exact_type.kind == .Quaternion, .None
		case .Quaternion: return exact_type.kind == .Quaternion, .None
		case .String: return exact_type.kind == .String, .None
		}
		return false, .Invalid_Kind
	}
	if (source_info.kind == .Pointer || source_info.kind == .Multi_Pointer) &&
	   (target_info.kind == .Pointer || target_info.kind == .Multi_Pointer) {
		if source_info.kind != target_info.kind {
			equal, equal_error := types_equal(artifact, source_info.elem_a, target_info.elem_a)
			if equal_error != .None || equal {return equal, equal_error}
		}
		return false, .Invalid_Kind
	}
	if source_info.kind == .Pointer || source_info.kind == .Multi_Pointer {
		canonical, canonical_error := type_identity(artifact, destination)
		if canonical_error != .None {return false, canonical_error}
		canonical_info, canonical_info_error := type_info(artifact, canonical)
		if canonical_info_error != .None {return false, canonical_info_error}
		if canonical_info.kind == .Raw_Pointer ||
		   canonical_info.kind == .Basic && canonical_info.basic.typed == .Rawptr {return true, .None}
		return false, .Invalid_Kind
	}
	if source_info.kind == .Basic && target_info.kind == .Basic {
		#partial switch target_info.basic.typed {
		case .Complex32, .Quaternion64: return source_info.basic.typed == .F16, .None
		case .Complex64, .Quaternion128: return source_info.basic.typed == .F32, .None
		case .Complex128, .Quaternion256: return source_info.basic.typed == .F64, .None
		}
		return false, .None
	}
	return false, .Invalid_Kind
}

@(private="package", require_results)
retained_integer_zero_policy :: proc(options: Check_Options) -> (Exact_Zero_Policy, Error) {
	switch options.integer_division_by_zero {
	case .Unspecified, .Trap: return .Trap, .None
	case .Zero: return .Zero, .None
	case .Self: return .Self, .None
	case .All_Bits: return .All_Bits, .None
	}
	return .Trap, .Invalid_Kind
}
