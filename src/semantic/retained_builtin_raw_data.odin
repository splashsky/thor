package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_raw_data :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: Retained_Operand) -> (Retained_Operand, Error) {
	#partial switch operand.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	underlying, error := retained_underlying_type(data.artifact, operand.type)
	if error != .None {return {}, error}
	info, info_error := type_info(data.artifact, underlying)
	if info_error != .None {return {}, info_error}
	element: Type_ID
	#partial switch info.kind {
	case .Slice, .Dynamic_Array:
		element = info.elem_a
	case .Pointer, .Multi_Pointer:
		pointee, pointee_error := retained_underlying_type(data.artifact, info.elem_a)
		if pointee_error != .None {return {}, pointee_error}
		pointee_info, pointee_info_error := type_info(data.artifact, pointee)
		if pointee_info_error != .None {return {}, pointee_info_error}
		#partial switch pointee_info.kind {
		case .Array, .Enumerated_Array, .SIMD, .Fixed_Dynamic_Array, .Matrix:
			element = pointee_info.elem_a
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
	case .Basic, .String:
		basic := retained_legacy_basic(info)
		if basic == .String {
			element, error = retained_typed_basic(data.artifact, .U8)
		} else if basic == .String16 {
			element, error = retained_typed_basic(data.artifact, .U16)
		}
		if error != .None {return {}, error}
	case:
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if element != 0 {
		result_type, result_error := artifact_multi_pointer(data.artifact, element)
		if result_error != .None {return {}, result_error}
		return Retained_Operand{mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
	}
	basic, basic_error := retained_basic_info(data.artifact, operand.type)
	if basic_error != .None || input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	domain := retained_basic_spelling(basic)
	if domain == "" {return {}, retained_uncovered_builtin(input, id, report)}
	buffer: [256]u8
	at := copy(buffer[:], "'raw_data' expects a string, slice, dynamic array, or pointer to array type, got ")
	if len(domain) > len(buffer) - at {return {}, retained_uncovered_builtin(input, id, report)}
	at += copy(buffer[at:], domain)
	finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = node.span, message = string(buffer[:at])}
	if error = retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}
