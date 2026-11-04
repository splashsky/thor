package semantic

import "../syntax"

@(private="package")
retained_builtin_simd_shift :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = first, 0
	prechecked, first_error := check_retained_expression(nested, report)
	if first_error != .None {return {}, first_error}
	if prechecked.mode == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	x, x_error := check_retained_expression(nested, report)
	if x_error != .None {return {}, x_error}
	if x.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	#partial switch x.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	nested.node = second
	y, y_error := check_retained_expression(nested, report)
	if y_error != .None {return {}, y_error}
	if y.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	#partial switch y.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	x_vector, x_vector_error := type_info(data.artifact, x.type)
	if x_vector_error != .None {return {}, x_vector_error}
	y_vector, y_vector_error := type_info(data.artifact, y.type)
	if y_vector_error != .None {return {}, y_vector_error}
	if x_vector.kind != .SIMD || y_vector.kind != .SIMD || x_vector.count != y_vector.count {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	class, class_error := retained_value_class(data.artifact, x_vector.elem_a)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class != .Integer {return {}, retained_uncovered_builtin(input, id, report)}
	count, count_error := retained_underlying_basic(data.artifact, y_vector.elem_a)
	if count_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if count_error != .None {return {}, count_error}
	#partial switch count.typed {
	case .U8, .Byte, .U16, .U32, .U64, .Uint, .Uintptr:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	return Retained_Operand{mode = .Value, type = x.type, provenance = {input.node, node.span}}, .None
}
