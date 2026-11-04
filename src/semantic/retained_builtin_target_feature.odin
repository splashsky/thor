package semantic

import "../syntax"
import "../target"

@(private="package")
retained_builtin_target_feature :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	if !input.default_target_features {return {}, retained_uncovered_builtin(input, id, report)}
	nested := input
	nested.node, nested.expected_type = first, 0
	operand, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	if operand.mode != .Constant || operand.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	base, base_error := retained_underlying_type(data.artifact, operand.type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	if !(info.kind == .Basic && info.basic.untyped == .String || retained_legacy_basic(info) == .String) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
	value := data.values[int(operand.exact) - 1].value
	if value.kind != .String {return {}, retained_uncovered_builtin(input, id, report)}
	valid, _ := target.target_feature_valid_globally(value.string_value)
	if !valid {return {}, retained_uncovered_builtin(input, id, report)}
	if !target.valid_description(input.description) {return {}, .Invalid_Value}
	return retained_builtin_boolean(input, node, target.target_feature_enabled(input.description, value.string_value))
}
