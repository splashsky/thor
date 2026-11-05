package semantic

import "../syntax"

@(private="package", require_results)
retained_generic_result_dependency :: proc(input: Retained_Check_Input, id: syntax.Node_ID, header: ^Retained_Generic_Header, depth := 0) -> (bool, Error) {
	if id == 0 {return false, .None}
	if depth >= 64 {return false, .Uncovered_Construct}
	node, error := syntax.node(input.tree, id)
	if error != .None {return false, .Invalid_Value}
	#partial switch node.kind {
	case .Identifier_Expression:
		name, name_error := retained_generic_syntax_identifier(input, id)
		if name_error != .None {return false, name_error}
		for binding in header.names {
			if binding.name == name {return binding.polymorphic_type, .None}
		}
		return false, .None
	case .Parenthesized_Expression, .Type_Region, .Selector_Expression, .Index_Expression,
	     .Dereference_Expression, .Composite_Expression:
		child, child_error := syntax.first_child(input.tree, id)
		if child_error != .None || child == 0 {return false, .Invalid_Value}
		if node.kind == .Composite_Expression {
			child_node, node_error := syntax.node(input.tree, child)
			if node_error != .None {return false, .Invalid_Value}
			if child_node.kind == .Element_List {return false, .None}
		}
		return retained_generic_result_dependency(input, child, header, depth + 1)
	case .Unary_Expression:
		operator, operator_error := syntax.first_child(input.tree, id)
		if operator_error != .None || operator == 0 {return false, .Invalid_Value}
		child, child_error := syntax.next_sibling(input.tree, operator)
		if child_error != .None {return false, .Invalid_Value}
		return retained_generic_result_dependency(input, child, header, depth + 1)
	case .Call_Expression:
		callee, callee_error := syntax.first_child(input.tree, id)
		if callee_error != .None || callee == 0 {return false, .Invalid_Value}
		arguments, arguments_error := syntax.next_sibling(input.tree, callee)
		if arguments_error != .None || arguments == 0 {return false, .Invalid_Value}
		arguments_node, node_error := syntax.node(input.tree, arguments)
		after, after_error := syntax.next_sibling(input.tree, arguments)
		if node_error != .None || arguments_node.kind != .Argument_List || after_error != .None || after != 0 {
			return false, .Invalid_Value
		}
		current, child_error := syntax.first_child(input.tree, arguments)
		if child_error != .None {return false, .Invalid_Value}
		for current != 0 {
			dependent, dependency_error := retained_generic_result_dependency(input, current, header, depth + 1)
			if dependency_error != .None || dependent {return dependent, dependency_error}
			current, child_error = syntax.next_sibling(input.tree, current)
			if child_error != .None {return false, .Invalid_Value}
		}
		return retained_generic_result_dependency(input, callee, header, depth + 1)
	case .Pointer_Type, .Slice_Type, .Dynamic_Array_Type:
		element, element_error := retained_generic_prefix_type_element(input.tree, id, node.kind)
		if element_error != .None {return false, element_error}
		return retained_generic_result_dependency(input, element, header, depth + 1)
	case .Array_Type, .Fixed_Dynamic_Array_Type:
		count, element, parts_error := retained_generic_array_parts(input.tree, id, node.kind)
		if parts_error != .None {return false, parts_error}
		dependent, dependency_error := retained_generic_result_dependency(input, element, header, depth + 1)
		if dependency_error != .None || dependent {return dependent, dependency_error}
		return retained_generic_result_dependency(input, count, header, depth + 1)
	case .Map_Type:
		key, value, parts_error := retained_generic_map_parts(input.tree, id)
		if parts_error != .None {return false, parts_error}
		dependent, dependency_error := retained_generic_result_dependency(input, key, header, depth + 1)
		if dependency_error != .None || dependent {return dependent, dependency_error}
		return retained_generic_result_dependency(input, value, header, depth + 1)
	case .Type_Directive:
		hash, hash_error := syntax.first_child(input.tree, id)
		name, name_error := syntax.next_sibling(input.tree, hash)
		value, value_error := syntax.next_sibling(input.tree, name)
		if hash_error != .None || name_error != .None || value_error != .None ||
		   hash == 0 || name == 0 || value == 0 {return false, .Invalid_Value}
		return retained_generic_result_dependency(input, value, header, depth + 1)
	}
	return false, .None
}
