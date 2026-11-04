package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_expression_contains_call :: proc(tree: syntax.Tree, root: syntax.Node_ID) -> (bool, Error) {
	current := root
	for {
		node, node_error := syntax.node(tree, current)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Call_Expression {return true, .None}
		child, child_error := syntax.first_child(tree, current)
		if child_error != .None {return false, .Invalid_Value}
		if child != 0 {
			current = child
			continue
		}
		for current != root {
			next, next_error := syntax.next_sibling(tree, current)
			if next_error != .None {return false, .Invalid_Value}
			if next != 0 {
				current = next
				break
			}
			parent, parent_error := syntax.node(tree, current)
			if parent_error != .None || parent.parent == 0 {return false, .Invalid_Value}
			current = parent.parent
		}
		if current == root {return false, .None}
	}
}

@(private="package")
retained_conditional_condition_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, condition: syntax.Node_ID, message: string) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	node, error := syntax.node(input.tree, condition)
	if error != .None {return .Invalid_Value}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = node.span, message = message,
	})
}

@(private="package")
retained_expr_conditional :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	children: [5]syntax.Node_ID
	first, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None || first == 0 {return {}, .Invalid_Value}
	children[0] = first
	for i in 1..<len(children) {
		child, sibling_error := syntax.next_sibling(input.tree, children[i - 1])
		if sibling_error != .None || child == 0 {return {}, .Invalid_Value}
		children[i] = child
	}
	next, next_error := syntax.next_sibling(input.tree, children[4])
	if next_error != .None || next != 0 {return {}, .Invalid_Value}
	operator_node, operator_error := syntax.node(input.tree, children[1])
	separator_node, separator_error := syntax.node(input.tree, children[3])
	if operator_error != .None || separator_error != .None ||
	   operator_node.kind != .Operator || separator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 ||
	   u64(separator_node.tokens.end) != u64(separator_node.tokens.start) + 1 {return {}, .Invalid_Value}
	operator, token_error := syntax.token(input.tree, operator_node.tokens.start)
	separator, separator_token_error := syntax.token(input.tree, separator_node.tokens.start)
	if token_error != .None || separator_token_error != .None ||
	   operator.span != operator_node.span || separator.span != separator_node.span {return {}, .Invalid_Value}
	condition, chosen := children[2], children[0]
	is_when := false
	#partial switch operator.kind {
	case .Kw_If:
		if separator.kind != .Kw_Else {return {}, .Invalid_Value}
	case .Kw_When:
		if separator.kind != .Kw_Else {return {}, .Invalid_Value}
		is_when = true
	case .Question:
		if separator.kind != .Colon {return {}, .Invalid_Value}
		condition, chosen = children[0], children[2]
	case:
		return retained_expr_uncovered(input, report)
	}
	condition_input := input
	condition_input.node, condition_input.expected_type = condition, 0
	cond, cond_error := check_retained_expression(condition_input, report)
	if cond_error != .None {return {}, cond_error}
	if cond.mode == .Type || cond.mode == .No_Value || cond.mode == .Builtin || cond.mode == .Procedure_Group || cond.mode == .Generic_Record {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	boolean := false
	if cond.mode != .Invalid {
		class, class_error := retained_value_class(data.artifact, cond.type)
		if class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
		if class_error != .None {return {}, class_error}
		boolean = class == .Bool
	}
	if is_when {
		if cond.mode != .Constant || !boolean {
			diagnostic_error := retained_conditional_condition_error(input, report, condition, "Expected a constant boolean condition in ternary when expression")
			if diagnostic_error != .None {return {}, diagnostic_error}
			return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
		}
		if cond.exact == 0 || u64(cond.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
		value := data.values[int(cond.exact) - 1].value
		if value.kind != .Bool {return {}, .Invalid_Value}
		if !value.boolean {chosen = children[4]}
		branch := input
		branch.node = chosen
		operand, branch_error := check_retained_expression(branch, report)
		if branch_error != .None {return {}, branch_error}
		operand.optional_exit_statement = false
		if operand.mode == .No_Value {return retained_expr_uncovered(input, report)}
		is_tuple, tuple_error := retained_operand_is_tuple(data.artifact, operand)
		if tuple_error != .None {return {}, tuple_error}
		if is_tuple {return retained_expr_uncovered(input, report)}
		operand.provenance = {input.node, node.span}
		return operand, .None
	}
	if cond.mode != .Invalid && !boolean {
		diagnostic_error := retained_conditional_condition_error(input, report, condition, "Non-boolean condition in ternary if expression")
		if diagnostic_error != .None {return {}, diagnostic_error}
	}
	left_implicit, left_implicit_error := retained_is_implicit_selector(input.tree, chosen)
	if left_implicit_error != .None {return {}, left_implicit_error}
	right_implicit, right_implicit_error := retained_is_implicit_selector(input.tree, children[4])
	if right_implicit_error != .None {return {}, right_implicit_error}
	if left_implicit || right_implicit {
		left_call, left_call_error := retained_expression_contains_call(input.tree, chosen)
		right_call, right_call_error := retained_expression_contains_call(input.tree, children[4])
		if left_call_error != .None {return {}, left_call_error}
		if right_call_error != .None {return {}, right_call_error}
		if left_call || right_call {return retained_expr_uncovered(input, report)}
	}
	left, right: Retained_Operand
	if input.expected_type == 0 && (left_implicit || right_implicit) {
		if left_implicit && right_implicit {return retained_expr_uncovered(input, report)}
		other_input := input
		other_input.node = children[4] if left_implicit else chosen
		other, other_error := check_retained_expression(other_input, report)
		if other_error != .None {return {}, other_error}
		is_enum, enum_error := retained_complete_enum_operand(data.artifact, other)
		if enum_error != .None {return {}, enum_error}
		if !is_enum {return retained_expr_uncovered(input, report)}
		implicit_input := input
		implicit_input.node = chosen if left_implicit else children[4]
		implicit_input.expected_type = other.type
		implicit, implicit_error := check_retained_expression(implicit_input, report)
		if implicit_error != .None {return {}, implicit_error}
		if left_implicit {left, right = implicit, other} else {left, right = other, implicit}
	} else {
		left_input := input
		left_input.node = chosen
		left, error = check_retained_expression(left_input, report)
		if error != .None {return {}, error}
		right_input := input
		right_input.node = children[4]
		right, error = check_retained_expression(right_input, report)
		if error != .None {return {}, error}
	}
	left_tuple, left_tuple_error := retained_operand_is_tuple(data.artifact, left)
	right_tuple, right_tuple_error := retained_operand_is_tuple(data.artifact, right)
	if left_tuple_error != .None {return {}, left_tuple_error}
	if right_tuple_error != .None {return {}, right_tuple_error}
	if left_tuple || right_tuple {return retained_expr_uncovered(input, report)}
	if left.mode == .Invalid || right.mode == .Invalid {
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if left.mode == .Type || left.mode == .No_Value || left.mode == .Builtin || left.mode == .Procedure_Group || left.mode == .Generic_Record ||
	   right.mode == .Type || right.mode == .No_Value || right.mode == .Builtin || right.mode == .Procedure_Group || right.mode == .Generic_Record {
		return retained_expr_uncovered(input, report)
	}
	left_basic, left_basic_error := retained_basic_info(data.artifact, left.type)
	right_basic, right_basic_error := retained_basic_info(data.artifact, right.type)
	if left_basic_error != .None && left_basic_error != .Invalid_Kind {return {}, left_basic_error}
	if right_basic_error != .None && right_basic_error != .Invalid_Kind {return {}, right_basic_error}
	left_untyped := left_basic_error == .None && left_basic.untyped != .Invalid
	right_untyped := right_basic_error == .None && right_basic.untyped != .Invalid
	result_type := left.type
	if left_untyped && right_untyped {
		left_rank, right_rank := retained_numeric_rank(left_basic.untyped), retained_numeric_rank(right_basic.untyped)
		if left_rank != 0 && right_rank != 0 {
			if right_rank > left_rank {result_type = right.type}
		} else if left_basic.untyped != right_basic.untyped {
			return retained_expr_uncovered(input, report)
		}
	} else if left_untyped != right_untyped {
		if left_untyped {
			left, error = retained_convert_to_typed(input, left, right.type)
			result_type = right.type
		} else {
			right, error = retained_convert_to_typed(input, right, left.type)
		}
		if error == .Invalid_Value || error == .Invalid_Kind || error == .Overflow || error == .Truncates {
			return retained_expr_uncovered(input, report)
		}
		if error != .None {return {}, error}
	} else {
		equal, equal_error := types_equal(data.artifact, left.type, right.type)
		if equal_error != .None {return {}, equal_error}
		if !equal {return retained_expr_uncovered(input, report)}
	}
	if input.expected_type != 0 {
		hint, hint_error := retained_underlying_basic(data.artifact, input.expected_type)
		if hint_error == .Invalid_Kind {
			is_enum, enum_error := retained_complete_enum_operand(data.artifact, left)
			if enum_error != .None {return {}, enum_error}
			equal, equal_error := types_equal(data.artifact, left.type, input.expected_type)
			if equal_error != .None {return {}, equal_error}
			if !is_enum || !equal {return retained_expr_uncovered(input, report)}
			left_call, left_call_error := retained_expression_contains_call(input.tree, chosen)
			right_call, right_call_error := retained_expression_contains_call(input.tree, children[4])
			if left_call_error != .None {return {}, left_call_error}
			if right_call_error != .None {return {}, right_call_error}
			if left_call || right_call {return retained_expr_uncovered(input, report)}
			return Retained_Operand{mode = .Value, type = input.expected_type, provenance = {input.node, node.span}}, .None
		}
		if hint_error != .None {return {}, hint_error}
		if hint.untyped != .Invalid {return retained_expr_uncovered(input, report)}
		if hint.typed != .Any {
			left_equal, left_equal_error := types_equal(data.artifact, left.type, input.expected_type)
			right_equal, right_equal_error := types_equal(data.artifact, right.type, input.expected_type)
			if left_equal_error != .None {return {}, left_equal_error}
			if right_equal_error != .None {return {}, right_equal_error}
			if !left_equal || !right_equal {
				if !left_untyped || !right_untyped || left.mode != .Constant || right.mode != .Constant {
					return retained_expr_uncovered(input, report)
				}
				left, error = retained_convert_to_typed(input, left, input.expected_type)
				if error == .Invalid_Value || error == .Invalid_Kind || error == .Overflow || error == .Truncates {
					return retained_expr_uncovered(input, report)
				}
				if error != .None {return {}, error}
				right, error = retained_convert_to_typed(input, right, input.expected_type)
				if error == .Invalid_Value || error == .Invalid_Kind || error == .Overflow || error == .Truncates {
					return retained_expr_uncovered(input, report)
				}
				if error != .None {return {}, error}
			}
			result_type = input.expected_type
		}
	}
	return Retained_Operand{mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
}
