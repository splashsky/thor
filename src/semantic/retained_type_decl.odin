package semantic

import "../syntax"

@(private="package", require_results)
retained_decl_type_shape :: proc(tree: syntax.Tree, expression: syntax.Node_ID) -> (syntax.Node_ID, bool, Error) {
	current := expression
	nominal := false
	for {
		node, error := syntax.node(tree, current)
		if error != .None {return 0, false, .Invalid_Value}
		#partial switch node.kind {
		case .Parenthesized_Expression:
			first, first_error := syntax.first_child(tree, current)
			if first_error != .None || first == 0 {return 0, false, .Invalid_Value}
			next, next_error := syntax.next_sibling(tree, first)
			if next_error != .None || next != 0 {return 0, false, .Invalid_Value}
			current = first
		case .Helper_Type:
			hash, hash_error := syntax.first_child(tree, current)
			if hash_error != .None || hash == 0 {return 0, false, .Invalid_Value}
			hash_node, hash_node_error := syntax.node(tree, hash)
			name, name_error := syntax.next_sibling(tree, hash)
			if hash_node_error != .None || hash_node.kind != .Operator || name_error != .None || name == 0 {
				return 0, false, .Invalid_Value
			}
			name_node, name_node_error := syntax.node(tree, name)
			child, child_error := syntax.next_sibling(tree, name)
			if name_node_error != .None || name_node.kind != .Name || child_error != .None || child == 0 {
				return 0, false, .Invalid_Value
			}
			next, next_error := syntax.next_sibling(tree, child)
			if next_error != .None || next != 0 {return 0, false, .Invalid_Value}
			current = child
		case .Distinct_Type:
			operator, operator_error := syntax.first_child(tree, current)
			if operator_error != .None || operator == 0 {return 0, false, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(tree, operator)
			child, child_error := syntax.next_sibling(tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || child_error != .None || child == 0 {
				return 0, false, .Invalid_Value
			}
			next, next_error := syntax.next_sibling(tree, child)
			if next_error != .None || next != 0 {return 0, false, .Invalid_Value}
			nominal = true
			current = child
		case .Struct_Type, .Union_Type, .Enum_Type, .Procedure_Type, .Bit_Field_Type:
			return current, true, .None
		case:
			return current, nominal, .None
		}
	}
}

@(private="package", require_results)
retained_decl_type_allowed :: proc(artifact: Artifact, base: Type_ID) -> (bool, Error) {
	underlying, error := retained_underlying_type(artifact, base)
	if error != .None {return false, error}
	info, info_error := type_info(artifact, underlying)
	if info_error != .None {return false, info_error}
	if info.kind == .Any || info.kind == .Typeid {return false, .None}
	if info.kind == .Basic {
		if info.basic.untyped != .Invalid || info.basic.typed == .Invalid {return false, .Invalid_Kind}
		return info.basic.typed != .Any && info.basic.typed != .Typeid, .None
	}
	if info.kind == .Invalid || info.kind == .Void || info.kind == .Poly {return false, .Invalid_Kind}
	return true, .None
}
