package semantic

import "../diagnostic"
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
	if input.panic_policy == .Report {
		outside, outside_error := retained_proven_outside_procedure(input, node)
		if outside_error != .None {return {}, outside_error}
		if !outside || input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
		value := data.values[int(operand.exact) - 1].value
		if value.kind != .String || len(value.string_value) > int(max(i32)) {
			return retained_expr_uncovered(input, report)
		}
		length := len(value.string_value)
		for byte, i in value.string_value {
			if byte == 0 {length = i; break}
			if byte == '\r' || byte == '\n' {return retained_expr_uncovered(input, report)}
		}
		prefix := "Compile time panic: "
		if length > max(int) - len(prefix) {return {}, .Too_Large}
		text := make([]u8, len(prefix) + length, input.scratch)
		if text == nil {return {}, .Allocation_Failed}
		defer delete(text, input.scratch)
		at := copy(text, prefix)
		at += copy(text[at:], value.string_value[:length])
		finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = node.span, message = string(text[:at])}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
		return {mode = .No_Value, diverges = true, provenance = {input.node, node.span}}, .None
	}
	return retained_expr_uncovered(input, report)
}
