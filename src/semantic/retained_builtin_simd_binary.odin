package semantic

import "../syntax"
import "../target"

@(private="package")
retained_builtin_simd_binary :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID, mask: bool) -> (Retained_Operand, Error) {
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
	nested.node, nested.expected_type = second, x.type
	y, y_error := check_retained_expression(nested, report)
	if y_error != .None {return {}, y_error}
	if y.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	#partial switch y.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	vector, vector_error := type_info(data.artifact, x.type)
	if vector_error != .None {return {}, vector_error}
	if vector.kind != .SIMD {return {}, retained_uncovered_builtin(input, id, report)}
	same, same_error := types_equal(data.artifact, x.type, y.type)
	if same_error != .None {return {}, same_error}
	if !same {return {}, retained_uncovered_builtin(input, id, report)}
	class, class_error := retained_value_class(data.artifact, vector.elem_a)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if mask && class == .Bool &&
	   id != Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Ne) &&
	   id != Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Eq) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if class != .Bool && class != .Integer && (!mask || class != .Float) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if !mask {
		return Retained_Operand{mode = .Value, type = x.type, provenance = {input.node, node.span}}, .None
	}
	if !target.valid_description(input.description) {return {}, .Invalid_Value}
	size, _, size_error := retained_type_extent(data.artifact, vector.elem_a, input.description)
	if size_error == .Invalid_Kind || size_error == .Unresolved {return {}, retained_uncovered_builtin(input, id, report)}
	if size_error != .None {return {}, size_error}
	kind: target.Basic_Kind
	switch size {
	case 1: kind = .U8
	case 2: kind = .U16
	case 4: kind = .U32
	case 8: kind = .U64
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	element, element_error := retained_typed_basic(data.artifact, kind)
	if element_error != .None {return {}, element_error}
	result, result_error := retained_simd_type(data.artifact, element, vector.count)
	if result_error == .Invalid_Kind || result_error == .Invalid_Value {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if result_error != .None {return {}, result_error}
	return Retained_Operand{mode = .Value, type = result, provenance = {input.node, node.span}}, .None
}
