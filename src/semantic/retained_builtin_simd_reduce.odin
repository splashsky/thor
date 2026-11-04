package semantic

import "../syntax"

@(private="package")
retained_builtin_simd_reduce :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	nested := input
	nested.node, nested.expected_type = first, 0
	prechecked, first_error := check_retained_expression(nested, report)
	if first_error != .None {return {}, first_error}
	if prechecked.mode == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	value, value_error := check_retained_expression(nested, report)
	if value_error != .None {return {}, value_error}
	if value.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	#partial switch value.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	vector, vector_error := type_info(data.artifact, value.type)
	if vector_error != .None {return {}, vector_error}
	if vector.kind != .SIMD {return {}, retained_uncovered_builtin(input, id, report)}
	class, class_error := retained_value_class(data.artifact, vector.elem_a)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Or) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_And) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Xor) {
		if class != .Bool && class != .Integer {return {}, retained_uncovered_builtin(input, id, report)}
	} else if class != .Integer && class != .Float {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	return Retained_Operand{mode = .Value, type = vector.elem_a, provenance = {input.node, node.span}}, .None
}
