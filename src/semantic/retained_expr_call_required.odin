package semantic

import "../syntax"

@(private="package")
retained_required_call_consumed :: proc(input: Retained_Check_Input) -> (bool, Error) {
	current := input.node
	for {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return false, .Invalid_Value}
		if node.parent == 0 {return false, .None}
		parent, parent_error := syntax.node(input.tree, node.parent)
		if parent_error != .None {return false, .Invalid_Value}
		if parent.kind == .Call_Policy_Expression {
			hash, hash_error := syntax.first_child(input.tree, node.parent)
			if hash_error != .None || hash == 0 {return false, .Invalid_Value}
			name, name_error := syntax.next_sibling(input.tree, hash)
			if name_error != .None || name == 0 {return false, .Invalid_Value}
			child, child_error := syntax.next_sibling(input.tree, name)
			if child_error != .None || child != current {return false, .Invalid_Value}
			after, after_error := syntax.next_sibling(input.tree, child)
			if after_error != .None || after != 0 {return false, .Invalid_Value}
			current = node.parent
			continue
		}
		if parent.kind == .Parenthesized_Expression {
			only, only_error := syntax.first_child(input.tree, node.parent)
			if only_error != .None || only != current {return false, .Invalid_Value}
			after, after_error := syntax.next_sibling(input.tree, only)
			if after_error != .None || after != 0 {return false, .Invalid_Value}
			current = node.parent
			continue
		}
		if parent.kind == .Named_Argument {
			_, value, named_error := retained_named_call_argument(input, node.parent)
			if named_error == .Uncovered_Construct {return false, .None}
			if named_error != .None {return false, named_error}
			if value != current {return false, .None}
			current = node.parent
			continue
		}
		if parent.kind == .Condition && parent.parent != 0 {
			condition, condition_error := syntax.first_child(input.tree, node.parent)
			if condition_error != .None || condition != current {return false, .Invalid_Value}
			after, after_error := syntax.next_sibling(input.tree, condition)
			if after_error != .None || after != 0 {return false, .Invalid_Value}
			owner, owner_error := syntax.node(input.tree, parent.parent)
			if owner_error != .None {return false, .Invalid_Value}
			return owner.kind == .If_Statement || owner.kind == .For_Statement, .None
		}
		if parent.kind == .Or_Return_Expression || parent.kind == .Or_Branch_Expression {
			operand, operand_error := syntax.first_child(input.tree, node.parent)
			if operand_error != .None || operand == 0 {return false, .Invalid_Value}
			return operand == current, .None
		}
		if parent.kind == .Cast_Expression {
			operator, operator_error := syntax.first_child(input.tree, node.parent)
			if operator_error != .None || operator == 0 {return false, .Invalid_Value}
			type_argument, type_error := syntax.next_sibling(input.tree, operator)
			if type_error != .None || type_argument == 0 {return false, .Invalid_Value}
			value, value_error := syntax.next_sibling(input.tree, type_argument)
			if value_error != .None || value == 0 {return false, .Invalid_Value}
			after, after_error := syntax.next_sibling(input.tree, value)
			if after_error != .None || after != 0 {return false, .Invalid_Value}
			return value == current, .None
		}
		if parent.kind == .Subscript && parent.parent != 0 {
			index, index_error := syntax.node(input.tree, parent.parent)
			if index_error != .None {return false, .Invalid_Value}
			if index.kind == .Index_Expression || index.kind == .Slice_Expression {return true, .None}
		}
		if parent.kind == .Selector_Expression || parent.kind == .Index_Expression || parent.kind == .Slice_Expression {
			base, base_error := syntax.first_child(input.tree, node.parent)
			if base_error != .None {return false, .Invalid_Value}
			return base == current, .None
		}
		if parent.kind == .Conditional_Expression {
			children: [5]syntax.Node_ID
			child, child_error := syntax.first_child(input.tree, node.parent)
			if child_error != .None {return false, .Invalid_Value}
			for i in 0..<len(children) {
				if child == 0 {return false, .Invalid_Value}
				children[i] = child
				child, child_error = syntax.next_sibling(input.tree, child)
				if child_error != .None {return false, .Invalid_Value}
			}
			if child != 0 {return false, .Invalid_Value}
			return children[0] == current || children[2] == current || children[4] == current, .None
		}
		if parent.kind == .Unary_Expression || parent.kind == .Binary_Expression || parent.kind == .Or_Else_Expression {
			first, first_error := syntax.first_child(input.tree, node.parent)
			if first_error != .None || first == 0 {return false, .Invalid_Value}
			second, second_error := syntax.next_sibling(input.tree, first)
			if second_error != .None || second == 0 {return false, .Invalid_Value}
			if parent.kind == .Unary_Expression {
				after, after_error := syntax.next_sibling(input.tree, second)
				if after_error != .None || after != 0 {return false, .Invalid_Value}
				return second == current, .None
			}
			third, third_error := syntax.next_sibling(input.tree, second)
			if third_error != .None || third == 0 {return false, .Invalid_Value}
			after, after_error := syntax.next_sibling(input.tree, third)
			if after_error != .None || after != 0 {return false, .Invalid_Value}
			return first == current || third == current, .None
		}
		if parent.kind == .Argument_List {
			if parent.parent == 0 {return false, .None}
			call, call_error := syntax.node(input.tree, parent.parent)
			if call_error != .None {return false, .Invalid_Value}
			if call.kind != .Call_Expression {return false, .None}
			callee, callee_error := syntax.first_child(input.tree, parent.parent)
			if callee_error != .None || callee == 0 {return false, .Invalid_Value}
			args, args_error := syntax.next_sibling(input.tree, callee)
			if args_error != .None {return false, .Invalid_Value}
			return args == node.parent, .None
		}
		if parent.kind != .Expression_List || parent.parent == 0 {return false, .None}
		owner, owner_error := syntax.node(input.tree, parent.parent)
		if owner_error != .None {return false, .Invalid_Value}
		#partial switch owner.kind {
		case .Return_Statement:
			return true, .None
		case .Assignment_Statement:
			left, left_error := syntax.first_child(input.tree, parent.parent)
			if left_error != .None || left == 0 {return false, .Invalid_Value}
			operator, operator_error := syntax.next_sibling(input.tree, left)
			if operator_error != .None || operator == 0 {return false, .Invalid_Value}
			right, right_error := syntax.next_sibling(input.tree, operator)
			if right_error != .None {return false, .Invalid_Value}
			return right == node.parent, .None
		case .Local_Declaration:
			after, after_error := syntax.next_sibling(input.tree, node.parent)
			if after_error != .None {return false, .Invalid_Value}
			return after == 0, .None
		}
		return false, .None
	}
}
