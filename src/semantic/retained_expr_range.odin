package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
Retained_Checked_Range :: struct {
	lower, upper: Retained_Operand,
	half_open: bool,
}

@(private="package", require_results)
retained_check_range :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, is_for_loop, require_constants: bool) -> (Retained_Checked_Range, Error) {
	_ = is_for_loop
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	if node.kind != .Range_Expression {return {}, .Invalid_Value}
	left, left_error := syntax.first_child(input.tree, input.node)
	if left_error != .None || left == 0 {return {}, .Invalid_Value}
	operator_id, operator_error := syntax.next_sibling(input.tree, left)
	if operator_error != .None || operator_id == 0 {return {}, .Invalid_Value}
	right, right_error := syntax.next_sibling(input.tree, operator_id)
	if right_error != .None || right == 0 {return {}, .Invalid_Value}
	after, after_error := syntax.next_sibling(input.tree, right)
	operator_node, operator_node_error := syntax.node(input.tree, operator_id)
	if after_error != .None || after != 0 || operator_node_error != .None ||
	   operator_node.kind != .Operator || u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	operator, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || operator.span != operator_node.span {return {}, .Invalid_Value}
	if operator.kind != .Range_Half && operator.kind != .Range_Full {
		return {}, retained_uncovered_node(input, report)
	}
	left_input := input
	left_input.node = left
	lower, lower_error := check_retained_expression(left_input, report)
	if lower_error != .None {return {}, lower_error}
	if lower.mode != .Value && lower.mode != .Variable && lower.mode != .Constant {
		return {}, retained_uncovered_node(input, report)
	}
	if lower.type == 0 {return {}, .Invalid_Type}
	data := (^Retained_Checker_Data)(input.checker)
	lower_tuple, lower_tuple_error := retained_operand_is_tuple(data.artifact, lower)
	if lower_tuple_error != .None {return {}, lower_tuple_error}
	if lower_tuple {return {}, retained_uncovered_node(input, report)}
	right_input := input
	right_input.node = right
	upper, upper_error := check_retained_expression(right_input, report)
	if upper_error != .None {return {}, upper_error}
	if upper.mode != .Value && upper.mode != .Variable && upper.mode != .Constant {
		return {}, retained_uncovered_node(input, report)
	}
	if upper.type == 0 {return {}, .Invalid_Type}
	upper_tuple, upper_tuple_error := retained_operand_is_tuple(data.artifact, upper)
	if upper_tuple_error != .None {return {}, upper_tuple_error}
	if upper_tuple {return {}, retained_uncovered_node(input, report)}
	lower_basic, lower_basic_error := retained_basic_info(data.artifact, lower.type)
	upper_basic, upper_basic_error := retained_basic_info(data.artifact, upper.type)
	if lower_basic_error != .None && lower_basic_error != .Invalid_Kind {return {}, lower_basic_error}
	if upper_basic_error != .None && upper_basic_error != .Invalid_Kind {return {}, upper_basic_error}
	lower_untyped := lower_basic_error == .None && lower_basic.untyped != .Invalid
	upper_untyped := upper_basic_error == .None && upper_basic.untyped != .Invalid
	if lower_untyped && lower.mode != .Constant || upper_untyped && upper.mode != .Constant {
		return {}, retained_uncovered_node(input, report)
	}
	if lower_untyped && upper_untyped {
		equal, equal_error := types_equal(data.artifact, lower.type, upper.type)
		if equal_error != .None {return {}, equal_error}
		promoted := lower.type
		if !equal {
			lower_rank := retained_numeric_rank(lower_basic.untyped)
			upper_rank := retained_numeric_rank(upper_basic.untyped)
			if lower_rank == 0 || upper_rank == 0 {return {}, retained_uncovered_node(input, report)}
			if upper_rank > lower_rank {promoted = upper.type}
		}
		destination, default_error := retained_default_type(data.artifact, promoted)
		if default_error != .None {return {}, default_error}
		lower, error = retained_convert_to_typed(input, lower, destination)
		if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
			return {}, retained_uncovered_node(input, report)
		}
		if error != .None {return {}, error}
		upper, error = retained_convert_to_typed(input, upper, destination)
		if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
			return {}, retained_uncovered_node(input, report)
		}
		if error != .None {return {}, error}
	} else if lower_untyped {
		lower, error = retained_convert_to_typed(input, lower, upper.type)
		if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
			return {}, retained_uncovered_node(input, report)
		}
		if error != .None {return {}, error}
	} else if upper_untyped {
		upper, error = retained_convert_to_typed(input, upper, lower.type)
		if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
			return {}, retained_uncovered_node(input, report)
		}
		if error != .None {return {}, error}
	}
	equal, equal_error := types_equal(data.artifact, lower.type, upper.type)
	if equal_error != .None {return {}, equal_error}
	if !equal {return {}, retained_uncovered_node(input, report)}
	is_enum, enum_error := retained_complete_enum_operand(data.artifact, lower)
	if enum_error != .None {return {}, enum_error}
	if !is_enum {
		class, class_error := retained_value_class(data.artifact, lower.type)
		if class_error == .Invalid_Kind {return {}, retained_uncovered_node(input, report)}
		if class_error != .None {return {}, class_error}
		if class != .Integer && class != .Float {
			return {}, retained_uncovered_node(input, report)
		}
	}
	if require_constants && (lower.mode != .Constant || upper.mode != .Constant) {
		if input.diagnostics == nil {return {}, retained_uncovered_node(input, report)}
		point := operator_node.span
		point.end = point.start
		record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = point,
			message = "Interval expressions must be constant",
		})
		if record_error != .None {return {}, record_error}
		return {}, .None
	}
	if lower.mode == .Constant && upper.mode == .Constant {
		if lower.exact == 0 || upper.exact == 0 ||
		   u64(lower.exact) > u64(len(data.values)) || u64(upper.exact) > u64(len(data.values)) {
			return {}, .Invalid_Constant
		}
		comparison := Exact_Comparison.Less_Equal
		if operator.kind == .Range_Half {comparison = .Less}
		valid, compare_error := exact_compare(comparison, data.values[int(lower.exact) - 1].value,
		                                     data.values[int(upper.exact) - 1].value, input.scratch)
		if compare_error == .Invalid_Kind {return {}, retained_uncovered_node(input, report)}
		if compare_error != .None {return {}, compare_error}
		if !valid {
			if input.diagnostics == nil {return {}, retained_uncovered_node(input, report)}
			point := operator_node.span
			point.end = point.start
			record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = point,
				message = "Invalid interval range",
			})
			if record_error != .None {return {}, record_error}
			return {}, .None
		}
	}
	return {lower, upper, operator.kind == .Range_Half}, .None
}

@(private="package")
retained_expr_range :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {return retained_expr_uncovered(input, report)}
