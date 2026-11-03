package semantic

import "../syntax"

@(private="package")
retained_runtime_slice :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base: Retained_Operand, lower, upper: syntax.Node_ID) -> (Retained_Operand, Error) {
	if (base.mode != .Value && base.mode != .Variable) || base.type == 0 {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	type, type_error := retained_underlying_type(data.artifact, base.type)
	if type_error != .None {return {}, type_error}
	info, info_error := type_info(data.artifact, type)
	if info_error != .None {return {}, info_error}
	result_type := base.type
	indirect := info.kind == .Pointer
	if indirect {
		result_type = info.elem_a
		type, type_error = retained_underlying_type(data.artifact, result_type)
		if type_error != .None {return {}, type_error}
		info, info_error = type_info(data.artifact, type)
		if info_error != .None {return {}, info_error}
	}
	fixed := false
	slice_elem: Type_ID
	#partial switch info.kind {
	case .Array:
		if base.mode != .Variable && !indirect {return retained_expr_uncovered(input, report)}
		if info.elem_a == 0 {return {}, .Invalid_Type}
		slice_elem = info.elem_a
		fixed = true
	case .Slice:
	case .Dynamic_Array:
		if info.elem_a == 0 {return {}, .Invalid_Type}
		slice_elem = info.elem_a
	case .Basic:
		if info.basic.typed != .String && info.basic.typed != .String16 {
			return retained_expr_uncovered(input, report)
		}
	case:
		return retained_expr_uncovered(input, report)
	}
	bounds := [2]u64{0, info.count}
	known := [2]bool{true, fixed}
	for id, i in ([2]syntax.Node_ID{lower, upper}) {
		if id == 0 {continue}
		bound, is_known, bound_error := retained_runtime_bound(input, report, id)
		if bound_error != .None {return {}, bound_error}
		if is_known && fixed && bound > info.count {return retained_expr_uncovered(input, report)}
		bounds[i], known[i] = bound, is_known
	}
	if known[0] && known[1] && bounds[0] > bounds[1] {
		return retained_expr_uncovered(input, report)
	}
	if slice_elem != 0 {
		result_type, type_error = artifact_slice(data.artifact, slice_elem)
		if type_error != .None {return {}, type_error}
	}
	return {mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
}
