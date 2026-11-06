package semantic

import "../syntax"

@(private="package")
retained_bit_set_binary :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, left_id, right_id: syntax.Node_ID, operator: syntax.Token, op: Exact_Binary, is_comparison: bool, comparison: Exact_Comparison, left, right: Retained_Operand) -> (Retained_Operand, bool, Error) {
	if left.type == 0 || right.type == 0 {return {}, false, .None}
	data := (^Retained_Checker_Data)(input.checker)
	left_base, left_error := retained_underlying_type(data.artifact, left.type)
	right_base, right_error := retained_underlying_type(data.artifact, right.type)
	if left_error != .None {return {}, true, left_error}
	if right_error != .None {return {}, true, right_error}
	left_info, left_info_error := type_info(data.artifact, left_base)
	right_info, right_info_error := type_info(data.artifact, right_base)
	if left_info_error != .None {return {}, true, left_info_error}
	if right_info_error != .None {return {}, true, right_info_error}
	if left_info.kind != .Bit_Set || right_info.kind != .Bit_Set {return {}, false, .None}
	equal, equal_error := types_equal(data.artifact, left.type, right.type)
	if equal_error != .None {return {}, true, equal_error}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, true, artifact_error}
	path: [65]Type_ID
	if !equal || !retained_type_proven(artifact, left.type, &path, 0) ||
	   !retained_type_proven(artifact, right.type, &path, 0) ||
	   (left.mode != .Constant && left.mode != .Value && left.mode != .Variable) ||
	   (right.mode != .Constant && right.mode != .Value && right.mode != .Variable) {
		result, error := retained_expr_uncovered(input, report)
		return result, true, error
	}
	mapped := op
	if !is_comparison {
		#partial switch op {
		case .Add: mapped = .Or
		case .Sub: mapped = .And_Not
		case .And, .Or, .Xor, .And_Not:
		case .Mul, .Div:
			span := operator.span
			span.end = span.start
			message := "Operator '*' is not allowed with bit sets" if op == .Mul else
			           "Operator '/' is not allowed with bit sets"
			result, error := retained_binary_error(input, report, node, span, message)
			return result, true, error
		case:
			result, error := retained_expr_uncovered(input, report)
			return result, true, error
		}
	}
	result_type := left.type
	if is_comparison {
		type_error: Error
		result_type, type_error = retained_untyped_basic(data.artifact, .Bool)
		if type_error != .None {return {}, true, type_error}
	}
	if left.mode != .Constant || right.mode != .Constant {
		for operand, index in ([2]Retained_Operand{left, right}) {
			if operand.mode != .Value {continue}
			expression := left_id if index == 0 else right_id
			nonconstant, proof_error := retained_operand_nonconstant(input, operand, expression)
			if proof_error != .None {return {}, true, proof_error}
			if !nonconstant {
				result, error := retained_expr_uncovered(input, report)
				return result, true, error
			}
		}
		result, error := retained_binary_runtime_value(input, node, left_id, right_id, left, right, result_type)
		return result, true, error
	}
	if left.exact == 0 || right.exact == 0 || u64(left.exact) > u64(len(data.values)) ||
	   u64(right.exact) > u64(len(data.values)) {return {}, true, .Invalid_Value}
	left_value := data.values[int(left.exact) - 1].value
	right_value := data.values[int(right.exact) - 1].value
	if left_value.kind != .Integer || right_value.kind != .Integer {
		result, error := retained_expr_uncovered(input, report)
		return result, true, error
	}
	if is_comparison && (comparison == .Equal || comparison == .Not_Equal) {
		answer, compare_error := exact_compare(comparison, left_value, right_value, input.scratch)
		if compare_error != .None {return {}, true, compare_error}
		exact, store_error := retained_store_exact(data, 0, exact_bool(answer))
		if store_error != .None {return {}, true, store_error}
		return {mode = .Constant, type = result_type, exact = exact, provenance = {input.node, node.span}}, true, .None
	}
	if is_comparison {mapped = .And}
	capacity := 16
	for {
		output := make([]u8, capacity, input.scratch)
		if output == nil {return {}, true, .Allocation_Failed}
		folded, fold_error := exact_binary(mapped, left_value, right_value, {}, output, input.scratch)
		if fold_error == .Too_Small {
			delete(output, input.scratch)
			if capacity > max(int) / 2 {return {}, true, .Too_Large}
			capacity *= 2
			continue
		}
		if fold_error != .None {delete(output, input.scratch); return {}, true, fold_error}
		if is_comparison {
			subset := left_value if comparison == .Less || comparison == .Less_Equal else right_value
			answer, compare_error := exact_compare(.Equal, folded, subset, input.scratch)
			if compare_error == .None && (comparison == .Less || comparison == .Greater) && answer {
				answer, compare_error = exact_compare(.Not_Equal, left_value, right_value, input.scratch)
			}
			delete(output, input.scratch)
			if compare_error != .None {return {}, true, compare_error}
			exact, store_error := retained_store_exact(data, 0, exact_bool(answer))
			if store_error != .None {return {}, true, store_error}
			return {mode = .Constant, type = result_type, exact = exact, provenance = {input.node, node.span}}, true, .None
		}
		exact, store_error := retained_store_exact(data, 0, folded)
		delete(output, input.scratch)
		if store_error != .None {return {}, true, store_error}
		return {mode = .Constant, type = result_type, exact = exact, provenance = {input.node, node.span}}, true, .None
	}
}
