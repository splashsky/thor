package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_component :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: Retained_Operand) -> (Retained_Operand, Error) {
	#partial switch operand.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	basic, error := retained_underlying_basic(data.artifact, operand.type)
	if error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if error != .None {return {}, error}
	quaternion_only := id == Builtin_ID(Builtin_Kind.Jmag) || id == Builtin_ID(Builtin_Kind.Kmag)
	result_kind: target.Basic_Kind
	untyped := false
	valid := false
	if basic.untyped != .Invalid {
		#partial switch basic.untyped {
		case .Integer, .Rune, .Float, .Complex, .Quaternion:
			if operand.mode != .Constant {return {}, retained_uncovered_builtin(input, id, report)}
			untyped = true
			valid = true
		}
	} else {
		#partial switch basic.typed {
		case .Complex32:
			valid = !quaternion_only
			result_kind = .F16
		case .Complex64:
			valid = !quaternion_only
			result_kind = .F32
		case .Complex128:
			valid = !quaternion_only
			result_kind = .F64
		case .Quaternion64:
			valid = true
			result_kind = .F16
		case .Quaternion128:
			valid = true
			result_kind = .F32
		case .Quaternion256:
			valid = true
			result_kind = .F64
		}
	}
	if !valid {
		original, original_error := retained_basic_info(data.artifact, operand.type)
		if original_error != .None || input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		spelling := retained_basic_spelling(original)
		if spelling == "" {return {}, retained_uncovered_builtin(input, id, report)}
		buffer: [192]u8
		at := copy(buffer[:], "Argument has type '")
		if len(spelling) > len(buffer) - at - len("', expected a complex or quaternion type") {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		at += copy(buffer[at:], spelling)
		suffix := "', expected a quaternion type" if quaternion_only else "', expected a complex or quaternion type"
		at += copy(buffer[at:], suffix)
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = node.span, message = string(buffer[:at])}
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {
			return {}, diagnostic_error
		}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	result_type: Type_ID
	if untyped {
		result_type, error = retained_untyped_basic(data.artifact, .Float)
	} else {
		result_type, error = retained_typed_basic(data.artifact, result_kind)
	}
	if error != .None {return {}, error}
	result := Retained_Operand{mode = .Value, type = result_type, provenance = {input.node, node.span}}
	if operand.mode != .Constant {return result, .None}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
	parts, parts_error := exact_components(data.values[int(operand.exact) - 1].value)
	if parts_error != .None {return {}, retained_uncovered_builtin(input, id, report)}
	index := 0
	if id == Builtin_ID(Builtin_Kind.Imag) {index = 1}
	if id == Builtin_ID(Builtin_Kind.Jmag) {index = 2}
	if id == Builtin_ID(Builtin_Kind.Kmag) {index = 3}
	part := parts[index]
	if part.kind == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	result.exact, error = retained_store_exact(data, 0, {kind = part.kind, components = {part, {}, {}, {}}})
	if error != .None {return {}, error}
	result.mode = .Constant
	return result, .None
}
