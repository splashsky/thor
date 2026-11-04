package semantic

import "../syntax"

@(private="package", require_results)
retained_generic_pattern_render :: proc(input: Retained_Check_Input, id: syntax.Node_ID, out: ^[dynamic]u8, report: ^Uncovered_Report, depth: int) -> Error {
	if depth >= 64 {return .Uncovered_Construct}
	inner, node, shape_error := retained_builtin_unparen(input.tree, id)
	if shape_error != .None {return shape_error}
	#partial switch node.kind {
	case .Polymorphic_Type:
		name, _, name_error := retained_generic_syntax_name(input, inner, true)
		if name_error != .None {return name_error}
		if error := retained_typeid_append(out, "$"); error != .None {return error}
		if error := retained_typeid_append(out, name); error != .None {return error}
		marker, _ := syntax.first_child(input.tree, inner)
		name_id, _ := syntax.next_sibling(input.tree, marker)
		slash, slash_error := syntax.next_sibling(input.tree, name_id)
		if slash_error != .None {return .Invalid_Value}
		if slash != 0 {
			specialization, specialization_error := syntax.next_sibling(input.tree, slash)
			if specialization_error != .None || specialization == 0 {return .Invalid_Value}
			if error := retained_typeid_append(out, "/"); error != .None {return error}
			return retained_generic_pattern_render(input, specialization, out, report, depth + 1)
		}
		return .None
	case .Call_Expression:
		callee, callee_error := syntax.first_child(input.tree, inner)
		if callee_error != .None || callee == 0 {return .Invalid_Value}
		args, args_error := syntax.next_sibling(input.tree, callee)
		if args_error != .None || args == 0 {return .Invalid_Value}
		callee_input := input
		callee_input.node, callee_input.expected_type, callee_input.diagnostics = callee, 0, nil
		operand, operand_error := check_retained_expression(callee_input, report)
		if operand_error != .None {return operand_error}
		if operand.mode != .Generic_Record || operand.generic_record_owner == 0 {return .Uncovered_Construct}
		data, data_error := artifact_data((^Retained_Checker_Data)(input.checker).artifact)
		if data_error != .None {return data_error}
		if u64(operand.generic_record_owner) > u64(len(data.symbols)) {return .Invalid_Symbol}
		name := member_name(data, data.symbols[int(operand.generic_record_owner) - 1])
		if name == "" || name == "_" {return .Uncovered_Construct}
		if error := retained_typeid_append(out, name); error != .None {return error}
		if error := retained_typeid_append(out, "("); error != .None {return error}
		part, part_error := syntax.first_child(input.tree, args)
		if part_error != .None {return .Invalid_Value}
		first := true
		for part != 0 {
			if !first {
				if error := retained_typeid_append(out, ", "); error != .None {return error}
			}
			if error := retained_generic_pattern_render(input, part, out, report, depth + 1); error != .None {return error}
			first = false
			part, part_error = syntax.next_sibling(input.tree, part)
			if part_error != .None {return .Invalid_Value}
		}
		return retained_typeid_append(out, ")")
	case .Slice_Type, .Array_Type:
		parameters, parameters_error := syntax.first_child(input.tree, inner)
		if parameters_error != .None || parameters == 0 {return .Invalid_Value}
		element, element_error := syntax.next_sibling(input.tree, parameters)
		if element_error != .None || element == 0 {return .Invalid_Value}
		if error := retained_typeid_append(out, "["); error != .None {return error}
		dimension, dimension_error := syntax.first_child(input.tree, parameters)
		if dimension_error != .None {return .Invalid_Value}
		if dimension != 0 {
			if error := retained_generic_pattern_render(input, dimension, out, report, depth + 1); error != .None {return error}
		}
		if error := retained_typeid_append(out, "]"); error != .None {return error}
		return retained_generic_pattern_render(input, element, out, report, depth + 1)
	case .Pointer_Type:
		operator, operator_error := syntax.first_child(input.tree, inner)
		if operator_error != .None || operator == 0 {return .Invalid_Value}
		element, element_error := syntax.next_sibling(input.tree, operator)
		if element_error != .None || element == 0 {return .Invalid_Value}
		if error := retained_typeid_append(out, "^"); error != .None {return error}
		return retained_generic_pattern_render(input, element, out, report, depth + 1)
	}
	expression := input
	expression.node, expression.expected_type, expression.diagnostics = inner, 0, nil
	value, value_error := check_retained_expression(expression, report)
	if value_error != .None {return value_error}
	data := (^Retained_Checker_Data)(input.checker)
	if value.mode == .Type {
		text, ok := render_deref_type(data.artifact, value.type, input.description, input.scratch)
		if !ok {return .Uncovered_Construct}
		return retained_typeid_append(out, text)
	}
	if value.mode == .Constant && value.exact != 0 {
		buffer: [512]u8
		text, error := retained_exact_format(input.checker, value.exact, 256, buffer[:], input.scratch)
		if error == .Too_Small {return .Uncovered_Construct}
		if error != .None {return error}
		return retained_typeid_append(out, text)
	}
	return .Uncovered_Construct
}
