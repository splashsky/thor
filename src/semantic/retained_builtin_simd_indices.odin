package semantic

import "../syntax"

@(private="package")
retained_builtin_simd_indices :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	type, type_error := retained_builtin_type_argument(input, id, report, first)
	if type_error != .None {return {}, type_error}
	data := (^Retained_Checker_Data)(input.checker)
	vector, vector_error := type_info(data.artifact, type)
	if vector_error != .None {return {}, vector_error}
	if vector.kind != .SIMD {return {}, retained_uncovered_builtin(input, id, report)}
	class, class_error := retained_value_class(data.artifact, vector.elem_a)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class != .Integer && class != .Float {return {}, retained_uncovered_builtin(input, id, report)}
	return Retained_Operand{mode = .Value, type = type, provenance = {input.node, node.span}}, .None
}
