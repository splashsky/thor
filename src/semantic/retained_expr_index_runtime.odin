package semantic

import "../syntax"
import "../target"

@(private="package")
retained_runtime_bound :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, id: syntax.Node_ID, unbounded := false) -> (u64, bool, Error) {
	nested := input
	nested.node = id
	nested.expected_type = 0
	index, error := check_retained_expression(nested, report)
	if error != .None {return 0, false, error}
	if index.mode == .Invalid {return 0, false, retained_uncovered_node(input, report)}
	index, error = retained_index_convert(input, index)
	if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
		return 0, false, retained_uncovered_node(input, report)
	}
	if error != .None {return 0, false, error}
	if index.mode != .Constant && index.mode != .Value && index.mode != .Variable {
		return 0, false, retained_uncovered_node(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, index.type)
	if class_error == .Invalid_Kind {return 0, false, retained_uncovered_node(input, report)}
	if class_error != .None {return 0, false, class_error}
	if class != .Integer {return 0, false, retained_uncovered_node(input, report)}
	if index.mode != .Constant {return 0, false, .None}
	bound, known, count_error := retained_array_count(input, index)
	if count_error != .None {return 0, false, count_error}
	if !known {
		if unbounded && index.exact != 0 && u64(index.exact) <= u64(len(data.values)) &&
		   data.values[int(index.exact) - 1].value.kind == .Integer {
			return 0, false, .None
		}
		return 0, false, retained_uncovered_node(input, report)
	}
	return bound, true, .None
}

@(private="package")
retained_runtime_index :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base: Retained_Operand, index_id: syntax.Node_ID) -> (Retained_Operand, Error) {
	if (base.mode != .Value && base.mode != .Variable) || base.type == 0 {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	type, type_error := retained_underlying_type(data.artifact, base.type)
	if type_error != .None {return {}, type_error}
	info, info_error := type_info(data.artifact, type)
	if info_error != .None {return {}, info_error}
	indirect := info.kind == .Pointer
	if indirect {
		type, type_error = retained_underlying_type(data.artifact, info.elem_a)
		if type_error != .None {return {}, type_error}
		info, info_error = type_info(data.artifact, type)
		if info_error != .None {return {}, info_error}
	}
	if info.kind == .Map {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, type, &path, 0) {return retained_expr_uncovered(input, report)}
		supported, support_error := retained_map_key_covered(data.artifact, info.elem_a, input.description)
		if support_error != .None {return {}, support_error}
		if !supported {return retained_expr_uncovered(input, report)}
		_, key_error := retained_checked_same_type_value(input, report, index_id, info.elem_a)
		if key_error != .None {return {}, key_error}
		return {mode = .Map_Index, type = info.elem_b, provenance = {input.node, node.span}}, .None
	}
	result_type: Type_ID
	basic_result := target.Basic_Kind.Invalid
	mode := Addressing_Mode.Variable
	fixed := false
	fixed_count := info.count
	writable_indirect := false
	#partial switch info.kind {
	case .Array:
		result_type, fixed = info.elem_a, true
		if base.mode == .Value && !indirect {
			mode = .Value
		} else if base.writable_indirect || indirect && base.symbol == 0 {
			writable_indirect = true
		} else if base.symbol != 0 {
			registered, registered_error := retained_lexical_operand(input.checker, input.scope, base.symbol)
			if registered_error != .None && registered_error != .Unresolved {return {}, registered_error}
			if registered_error == .None && registered.type == base.type &&
			   (registered.mode == .Variable || indirect && registered.mode == .Value) {
				writable_indirect = true
			}
		}
	case .Slice, .Dynamic_Array:
		result_type = info.elem_a
		if base.writable_indirect || base.symbol == 0 {
			writable_indirect = true
		} else {
			registered, registered_error := retained_lexical_operand(input.checker, input.scope, base.symbol)
			if registered_error != .None && registered_error != .Unresolved {return {}, registered_error}
			if registered_error == .None && registered.type == base.type &&
			   (registered.mode == .Value || registered.mode == .Variable) {
				writable_indirect = true
			}
		}
	case .Multi_Pointer:
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, base.type, &path, 0) {return retained_expr_uncovered(input, report)}
		result_type = info.elem_a
		if base.symbol == 0 || base.writable_indirect {
			writable_indirect = true
		} else {
			registered, registered_error := retained_lexical_operand(input.checker, input.scope, base.symbol)
			if registered_error != .None && registered_error != .Unresolved {return {}, registered_error}
			if registered_error == .None && registered.type == base.type &&
			   (registered.mode == .Value || registered.mode == .Variable) {
				writable_indirect = true
			}
		}
	case .Matrix:
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !info.retained_matrix || !retained_type_proven(artifact, type, &path, 0) {
			return retained_expr_uncovered(input, report)
		}
		vector_count := info.rows
		fixed_count = info.cols
		if info.matrix_row_major {vector_count, fixed_count = info.cols, info.rows}
		result_type, type_error = artifact_array(data.artifact, info.elem_a, vector_count)
		if type_error != .None {return {}, type_error}
		fixed = true
		if base.mode == .Value && !indirect {mode = .Value}
	case .Basic:
		#partial switch info.basic.typed {
		case .String: basic_result = .U8
		case .String16: basic_result = .U16
		case: return retained_expr_uncovered(input, report)
		}
		mode = .Value
	case:
		return retained_expr_uncovered(input, report)
	}
	if result_type == 0 && basic_result == .Invalid {return {}, .Invalid_Type}
	bound, known, bound_error := retained_runtime_bound(input, report, index_id,
	                                                      info.kind == .Multi_Pointer || input.checking_policy.no_bounds_check)
	if bound_error != .None {return {}, bound_error}
	if known && fixed && bound >= fixed_count && !input.checking_policy.no_bounds_check {
		return retained_expr_uncovered(input, report)
	}
	if basic_result != .Invalid {
		result_type, type_error = retained_typed_basic(data.artifact, basic_result)
		if type_error != .None {return {}, type_error}
	}
	return {
		mode = mode, type = result_type, provenance = {input.node, node.span},
		writable_indirect = writable_indirect,
	}, .None
}
