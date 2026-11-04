package semantic

import "../syntax"

@(private="package")
retained_builtin_sqrt :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	nested := input
	nested.node, nested.expected_type = first, 0
	prechecked, first_error := check_retained_expression(nested, report)
	if first_error != .None {return {}, first_error}
	if prechecked.mode == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	value, value_error := check_retained_expression(nested, report)
	if value_error != .None {return {}, value_error}
	#partial switch value.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	if value.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	info, info_error := type_info(data.artifact, value.type)
	if info_error != .None {return {}, info_error}
	element := value.type
	if info.kind == .SIMD {element = info.elem_a}
	class, class_error := retained_value_class(data.artifact, element)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class != .Float || info.kind != .SIMD && value.mode == .Constant {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	basic, basic_error := retained_underlying_basic(data.artifact, element)
	if basic_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if basic_error != .None {return {}, basic_error}
	#partial switch basic.typed {
	case .F16le, .F32le, .F64le:
		if input.description.byte_order != .Little {return {}, retained_uncovered_builtin(input, id, report)}
	case .F16be, .F32be, .F64be:
		if input.description.byte_order != .Big {return {}, retained_uncovered_builtin(input, id, report)}
	}
	result_type, result_error := retained_default_type(data.artifact, value.type)
	if result_error != .None {return {}, result_error}
	return Retained_Operand{mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
}
