package semantic

import "../syntax"

@(private="package")
retained_expr_composite :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	first, first_error := syntax.first_child(input.tree, input.node)
	if first_error != .None || first == 0 {return {}, .Invalid_Value}
	first_node, first_node_error := syntax.node(input.tree, first)
	if first_node_error != .None {return {}, .Invalid_Value}
	type := input.expected_type
	list := first
	if first_node.kind != .Element_List {
		if input.retention_owner != 0 {return retained_expr_uncovered(input, report)}
		list_id, list_error := syntax.next_sibling(input.tree, first)
		if list_error != .None || list_id == 0 {return {}, .Invalid_Value}
		list = list_id
		type_input := input
		type_input.node = first
		type, error = retained_resolve_type(type_input, report)
		if error != .None {return {}, error}
	}
	list_node, list_node_error := syntax.node(input.tree, list)
	after, after_error := syntax.next_sibling(input.tree, list)
	if list_node_error != .None || list_node.kind != .Element_List || after_error != .None || after != 0 {
		return {}, .Invalid_Value
	}
	if type == 0 {return retained_expr_uncovered(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	base, base_error := retained_underlying_type(data.artifact, type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	if info.kind != .Array || info.count == 0 {return retained_expr_uncovered(input, report)}
	element_basic, basic_element_error := retained_underlying_basic(data.artifact, info.elem_a)
	if basic_element_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if basic_element_error != .None {return {}, basic_element_error}
	if element_basic.untyped != .Invalid || element_basic.typed == .Any {
		return retained_expr_uncovered(input, report)
	}
	class, class_error := retained_value_class(data.artifact, info.elem_a)
	if class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if class_error != .None {return {}, class_error}
	if class != .Bool && class != .Integer && class != .Float && class != .Complex &&
	   class != .Quaternion && class != .String {return retained_expr_uncovered(input, report)}
	element, element_error := syntax.first_child(input.tree, list)
	if element_error != .None {return {}, .Invalid_Value}
	count: u64
	for current := element; current != 0; {
		element_node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return {}, .Invalid_Value}
		if element_node.kind == .Element_Value || count == max(u64) {return retained_expr_uncovered(input, report)}
		count += 1
		current, element_error = syntax.next_sibling(input.tree, current)
		if element_error != .None {return {}, .Invalid_Value}
	}
	if count != info.count {return retained_expr_uncovered(input, report)}
	has_runtime := false
	for current := element; current != 0; {
		element_input := input
		element_input.node, element_input.expected_type = current, info.elem_a
		value, value_error := check_retained_expression(element_input, report)
		if value_error != .None {return {}, value_error}
		if value.type == 0 || value.mode != .Value && value.mode != .Variable && value.mode != .Constant {
			return retained_expr_uncovered(input, report)
		}
		is_tuple, tuple_error := retained_operand_is_tuple(data.artifact, value)
		if tuple_error != .None {return {}, tuple_error}
		if is_tuple {return retained_expr_uncovered(input, report)}
		basic, basic_error := retained_basic_info(data.artifact, value.type)
		if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
		if basic_error == .None && basic.untyped != .Invalid {
			value, value_error = retained_convert_to_typed(input, value, info.elem_a)
			if value_error == .Invalid_Kind || value_error == .Invalid_Value || value_error == .Overflow || value_error == .Truncates {
				return retained_expr_uncovered(input, report)
			}
			if value_error != .None {return {}, value_error}
		}
		equal, equal_error := types_equal(data.artifact, value.type, info.elem_a)
		if equal_error != .None {return {}, equal_error}
		if !equal {return retained_expr_uncovered(input, report)}
		if value.mode != .Constant {has_runtime = true}
		current, element_error = syntax.next_sibling(input.tree, current)
		if element_error != .None {return {}, .Invalid_Value}
	}
	if !has_runtime {return retained_expr_uncovered(input, report)}
	return {mode = .Value, type = type, provenance = {input.node, node.span}}, .None
}
