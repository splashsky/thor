package semantic

import "../syntax"
import "../target"

@(private="package")
retained_runtime_bound :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, id: syntax.Node_ID) -> (u64, bool, Error) {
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
	if !known {return 0, false, retained_uncovered_node(input, report)}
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
	result_type: Type_ID
	basic_result := target.Basic_Kind.Invalid
	mode := Addressing_Mode.Variable
	fixed := false
	#partial switch info.kind {
	case .Array:
		result_type, fixed = info.elem_a, true
		if base.mode == .Value && !indirect {mode = .Value}
	case .Slice, .Dynamic_Array:
		result_type = info.elem_a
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
	bound, known, bound_error := retained_runtime_bound(input, report, index_id)
	if bound_error != .None {return {}, bound_error}
	if known && fixed && bound >= info.count && !input.checking_policy.no_bounds_check {
		return retained_expr_uncovered(input, report)
	}
	if basic_result != .Invalid {
		result_type, type_error = retained_typed_basic(data.artifact, basic_result)
		if type_error != .None {return {}, type_error}
	}
	return {mode = mode, type = result_type, provenance = {input.node, node.span}}, .None
}
