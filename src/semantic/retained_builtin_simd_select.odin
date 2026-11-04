package semantic

import "../syntax"

@(private="package")
retained_builtin_simd_select :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	second, second_error := syntax.next_sibling(input.tree, first)
	third, third_error := syntax.next_sibling(input.tree, second)
	if second_error != .None || third_error != .None || second == 0 || third == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = first, 0
	prechecked, first_error := check_retained_expression(nested, report)
	if first_error != .None {return {}, first_error}
	if prechecked.mode == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	condition, condition_error := check_retained_expression(nested, report)
	if condition_error != .None {return {}, condition_error}
	#partial switch condition.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	if condition.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	mask, mask_error := type_info(data.artifact, condition.type)
	if mask_error != .None {return {}, mask_error}
	if mask.kind != .SIMD {return {}, retained_uncovered_builtin(input, id, report)}
	class, class_error := retained_value_class(data.artifact, mask.elem_a)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class != .Bool && class != .Integer {return {}, retained_uncovered_builtin(input, id, report)}
	nested.node, nested.expected_type = second, input.expected_type
	x, x_error := check_retained_expression(nested, report)
	if x_error != .None {return {}, x_error}
	#partial switch x.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	if x.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	nested.node, nested.expected_type = third, x.type
	y, y_error := check_retained_expression(nested, report)
	if y_error != .None {return {}, y_error}
	#partial switch y.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	if y.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	vector, vector_error := type_info(data.artifact, x.type)
	if vector_error != .None {return {}, vector_error}
	if vector.kind != .SIMD || mask.count != vector.count {return {}, retained_uncovered_builtin(input, id, report)}
	same, same_error := types_equal(data.artifact, x.type, y.type)
	if same_error != .None {return {}, same_error}
	if !same {return {}, retained_uncovered_builtin(input, id, report)}
	return Retained_Operand{mode = .Value, type = x.type, provenance = {input.node, node.span}}, .None
}
