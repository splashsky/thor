package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_type_of :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node, argument: syntax.Node, operand: Retained_Operand) -> (Retained_Operand, Error) {
	#partial switch operand.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	basic, basic_error := retained_underlying_basic(data.artifact, operand.type)
	if basic_error == .Invalid_Kind {
		if !retained_builtin_type_of_concrete(data.artifact, operand.type, 0) {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		return Retained_Operand{mode = .Type, type = operand.type, provenance = {input.node, node.span}}, .None
	}
	if basic_error != .None {return {}, basic_error}
	if basic.untyped != .Invalid {
		domain := retained_basic_spelling(basic)
		if domain == "" || input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		buffer: [128]u8
		at := copy(buffer[:], "'type_of' of ")
		if len(domain) > len(buffer) - at - len(" cannot be determined") {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		at += copy(buffer[at:], domain)
		at += copy(buffer[at:], " cannot be determined")
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = argument.span, message = string(buffer[:at])}
		if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	return Retained_Operand{mode = .Type, type = operand.type, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_builtin_type_of_concrete :: proc(artifact: Artifact, type: Type_ID, depth: int) -> bool {
	if depth > 64 {return false}
	info, error := type_info(artifact, type)
	if error != .None {return false}
	#partial switch info.kind {
	case .Basic:
		return info.basic.untyped == .Invalid
	case .Alias, .Distinct, .Pointer, .Multi_Pointer, .Slice, .Array,
	     .Dynamic_Array, .Fixed_Dynamic_Array, .Matrix, .SIMD:
		return retained_builtin_type_of_concrete(artifact, info.elem_a, depth + 1)
	case .Map:
		return retained_builtin_type_of_concrete(artifact, info.elem_a, depth + 1) &&
		       retained_builtin_type_of_concrete(artifact, info.elem_b, depth + 1)
	case .Struct:
		if !info.retained_struct || info.retained_soa {return false}
		data, data_error := artifact_data(artifact)
		if data_error != .None {return false}
		for field in data.symbols {
			if field.scope != info.members {continue}
			if field.kind != .Variable || !retained_builtin_type_of_concrete(artifact, field.type, depth + 1) {
				return false
			}
		}
		return true
	case: return false
	}
}
