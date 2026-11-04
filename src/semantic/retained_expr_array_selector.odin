package semantic

import "../syntax"

@(private="package")
retained_array_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base: Retained_Operand, array_type: Type_ID, array: Type_Info, indirect: bool, member: string) -> (Retained_Operand, Error) {
	if array.count == 0 || array.elem_a == 0 {
		return retained_expr_uncovered(input, report)
	}
	checker := (^Retained_Checker_Data)(input.checker)
	data, error := artifact_data(checker.artifact)
	if error != .None {return {}, error}
	path: [65]Type_ID
	if !retained_type_proven(data, base.type, &path, 0) {return retained_expr_uncovered(input, report)}
	if len(member) == 1 {
		if array.count > 4 {return retained_expr_uncovered(input, report)}
		index, found := retained_array_member_index(member)
		if !found || u64(index) >= array.count {return retained_expr_uncovered(input, report)}
		mode := base.mode
		if indirect {mode = .Variable}
		return {mode = mode, type = array.elem_a, provenance = {input.node, node.span}}, .None
	}
	if len(member) < 2 || len(member) > 4 || base.mode == .Context {
		return retained_expr_uncovered(input, report)
	}
	coordinates := member[0] == 'x' || member[0] == 'y' || member[0] == 'z' || member[0] == 'w'
	for i in 0..<len(member) {
		character := member[i]
		is_coordinate := character == 'x' || character == 'y' || character == 'z' || character == 'w'
		is_colour := character == 'r' || character == 'g' || character == 'b' || character == 'a'
		if !is_coordinate && !is_colour || is_coordinate != coordinates {
			return retained_expr_uncovered(input, report)
		}
		index, found := retained_array_member_index(member[i:i + 1])
		if !found || u64(index) >= array.count {return retained_expr_uncovered(input, report)}
	}
	result_type: Type_ID
	if input.expected_type != 0 {
		hint, hint_error := retained_underlying_type(checker.artifact, input.expected_type)
		if hint_error != .None {return {}, hint_error}
		hint_info, hint_info_error := type_info(checker.artifact, hint)
		if hint_info_error != .None {return {}, hint_info_error}
		if hint_info.kind == .Array && hint_info.count == u64(len(member)) {
			same, same_error := types_equal(checker.artifact, array.elem_a, hint_info.elem_a)
			if same_error != .None {return {}, same_error}
			if same {
				if !retained_type_proven(data, input.expected_type, &path, 0) {
					return retained_expr_uncovered(input, report)
				}
				result_type = input.expected_type
			}
		}
	}
	if result_type == 0 {
		if array.count == u64(len(member)) {
			result_type = array_type
		} else {
			result_type, error = artifact_array(checker.artifact, array.elem_a, u64(len(member)))
			if error != .None {return {}, error}
		}
	}
	mode := Addressing_Mode.Swizzle_Value
	if indirect || base.mode == .Variable {mode = .Swizzle_Variable}
	return {mode = mode, type = result_type, provenance = {input.node, node.span}}, .None
}
