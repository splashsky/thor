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
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, operand.type, &path, 0) {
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
