package semantic

import "../syntax"

@(private="package")
retained_expr_panic :: proc(input: Retained_Check_Input, arguments: syntax.Node_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	argument, argument_error := syntax.first_child(input.tree, arguments)
	if argument_error != .None || argument == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = argument, 0
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return {}, check_error}
	if (operand.mode != .Constant && operand.mode != .Variable && operand.mode != .Value) || operand.type == 0 {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if class_error != .None {return {}, class_error}
	if operand.mode != .Constant || class != .String {
		return retained_assert_invalid_argument(input, report, node, argument, "string")
	}
	if input.panic_policy == .Ignore {
		return {mode = .No_Value, diverges = true, provenance = {input.node, node.span}}, .None
	}
	return retained_expr_uncovered(input, report)
}
