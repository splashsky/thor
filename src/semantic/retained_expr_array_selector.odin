package semantic

import "../syntax"

@(private="package")
retained_array_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base: Retained_Operand, array: Type_Info, indirect: bool, member: string) -> (Retained_Operand, Error) {
	if array.count == 0 || array.count > 4 || array.elem_a == 0 {
		return retained_expr_uncovered(input, report)
	}
	index, found := retained_array_member_index(member)
	if !found || u64(index) >= array.count {return retained_expr_uncovered(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	data, error := artifact_data(checker.artifact)
	if error != .None {return {}, error}
	path: [65]Type_ID
	if !retained_type_proven(data, array.elem_a, &path, 0) {return retained_expr_uncovered(input, report)}
	mode := base.mode
	if indirect {mode = .Variable}
	return {mode = mode, type = array.elem_a, provenance = {input.node, node.span}}, .None
}
