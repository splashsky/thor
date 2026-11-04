package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_abs :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: Retained_Operand) -> (Retained_Operand, Error) {
	#partial switch operand.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class == .Complex || class == .Quaternion {
		if operand.mode == .Constant {return {}, retained_uncovered_builtin(input, id, report)}
		basic, basic_error := retained_underlying_basic(data.artifact, operand.type)
		if basic_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if basic_error != .None {return {}, basic_error}
		helper: Retained_Runtime_Entity
		result_kind := target.Basic_Kind.Invalid
		#partial switch basic.typed {
		case .Complex64: helper, result_kind = .Abs_Complex64, .F32
		case .Complex128: helper, result_kind = .Abs_Complex128, .F64
		case .Quaternion128: helper, result_kind = .Abs_Quaternion128, .F32
		case .Quaternion256: helper, result_kind = .Abs_Quaternion256, .F64
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		if error := retained_builtin_runtime_support(input, id, report, node, helper); error != .None {return {}, error}
		type, type_error := retained_typed_basic(data.artifact, result_kind)
		if type_error != .None {return {}, type_error}
		return Retained_Operand{mode = .Value, type = type, provenance = {input.node, node.span}}, .None
	}
	if class != .Integer && class != .Float {
		basic, basic_error := retained_basic_info(data.artifact, operand.type)
		if basic_error != .None || input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		spelling := retained_basic_spelling(basic)
		if spelling == "" {return {}, retained_uncovered_builtin(input, id, report)}
		buffer: [192]u8
		at := copy(buffer[:], "Expected a numeric type to 'abs', got '")
		if len(spelling) > len(buffer) - at - 1 {return {}, retained_uncovered_builtin(input, id, report)}
		at += copy(buffer[at:], spelling)
		at += copy(buffer[at:], "'")
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = node.span, message = string(buffer[:at])}
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {
			return {}, diagnostic_error
		}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	result := Retained_Operand{mode = .Value, type = operand.type, provenance = {input.node, node.span}}
	if operand.mode != .Constant {return result, .None}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
	value := data.values[int(operand.exact) - 1].value
	if value.kind != .Integer && value.kind != .Rational && value.kind != .Float {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	negative := false
	if value.kind == .Float {
		negative = transmute(u64)value.components[0].float >> 63 != 0
	} else {
		zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
		error: Error
		negative, error = exact_compare(.Less, value, zero, input.scratch)
		if error != .None {return {}, error}
	}
	buffer: []u8
	defer if buffer != nil {delete(buffer, input.scratch)}
	if negative {
		capacity := 64
		for {
			buffer = make([]u8, capacity, input.scratch)
			if buffer == nil {return {}, .Allocation_Failed}
			folded, error := exact_unary(.Negate, value, {}, buffer, input.scratch)
			if error == .Too_Small {
				delete(buffer, input.scratch)
				buffer = nil
				if capacity > max(int) / 2 {return {}, .Too_Large}
				capacity *= 2
				continue
			}
			if error != .None {return {}, error}
			value = folded
			break
		}
	}
	basic, basic_error := retained_underlying_basic(data.artifact, operand.type)
	if basic_error != .None {return {}, basic_error}
	if basic.untyped != .Invalid {
		result.exact, basic_error = retained_store_exact(data, 0, value)
	} else {
		destination, destination_error := retained_exact_destination(input.description, basic.typed)
		if destination_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if destination_error != .None {return {}, destination_error}
		result.exact, basic_error = retained_convert_exact(input, value, destination, true)
		if basic_error == .Overflow || basic_error == .Truncates || basic_error == .Invalid_Value {
			return {}, retained_uncovered_builtin(input, id, report)
		}
	}
	if basic_error != .None {return {}, basic_error}
	result.mode = .Constant
	return result, .None
}
