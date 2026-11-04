package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_package_imported :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	nested := input
	nested.node, nested.expected_type = first, 0
	operand, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	#partial switch operand.mode {
	case .Constant, .Value, .Variable, .Context, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	if operand.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if operand.mode != .Constant || class != .String {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		argument, argument_error := syntax.node(input.tree, first)
		if argument_error != .None {return {}, .Invalid_Value}
		finding := diagnostic.Message{
			code = "SEM020", severity = .Error, primary = argument.span,
			message = "Expected a constant string for 'is_package_imported'",
		}
		if error = retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
		return retained_builtin_boolean(input, node, false)
	}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
	value := data.values[int(operand.exact) - 1].value
	if value.kind == .String16 {return retained_builtin_boolean(input, node, false)}
	if value.kind != .String {return {}, retained_uncovered_builtin(input, id, report)}
	inventory := input.package_inventory
	if !inventory.selected_graph_complete || len(inventory.names) == 0 {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	found := false
	for name in inventory.names {
		if name == "" {return {}, retained_uncovered_builtin(input, id, report)}
		if name == value.string_value {found = true}
	}
	return retained_builtin_boolean(input, node, found)
}
