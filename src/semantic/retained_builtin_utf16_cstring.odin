package semantic

import "../syntax"
import "../target"

@(private="package")
retained_builtin_constant_utf16_cstring :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	nested := input
	nested.node, nested.expected_type = first, 0
	operand, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	data := (^Retained_Checker_Data)(input.checker)
	if operand.mode != .Constant || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if data.values[int(operand.exact) - 1].value.kind != .String {return {}, retained_uncovered_builtin(input, id, report)}
	result_type: Type_ID
	if input.expected_type != 0 {
		basic, basic_error := retained_underlying_basic(data.artifact, input.expected_type)
		if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
		if basic_error == .None && basic.typed == target.Basic_Kind.CString16 {result_type = input.expected_type}
	}
	if result_type == 0 {
		element, element_error := retained_typed_basic(data.artifact, .U16)
		if element_error != .None {return {}, element_error}
		result_type, error = artifact_multi_pointer(data.artifact, element)
		if error != .None {return {}, error}
	}
	return Retained_Operand{
		mode = .Value, type = result_type, provenance = {input.node, node.span}, utf16_cstring_source = operand.exact,
	}, .None
}

@(require_results)
retained_utf16_cstring_source :: proc(checker: Retained_Checker, operand: Retained_Operand, output: []u8) -> (int, Error) {
	if checker == nil {return 0, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	id := operand.utf16_cstring_source
	if operand.mode != .Value || id == 0 || u64(id) > u64(len(data.values)) {return 0, .Invalid_Constant}
	value := data.values[int(id) - 1].value
	if value.kind != .String {return 0, .Invalid_Constant}
	if len(output) < len(value.string_value) {return 0, .Too_Small}
	copy(output, value.string_value)
	return len(value.string_value), .None
}
