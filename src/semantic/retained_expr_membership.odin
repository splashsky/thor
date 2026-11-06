package semantic

import "../syntax"

@(private="package")
retained_membership :: proc(
	input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node,
	left_id, right_id: syntax.Node_ID, invert: bool,
) -> (Retained_Operand, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	diagnostic_start := 0
	if input.diagnostics != nil {diagnostic_start = input.diagnostics.message_count}
	nested := input
	nested.node, nested.expected_type = right_id, 0
	right, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	if right.type == 0 {return retained_expr_uncovered(input, report)}
	base, base_error := retained_underlying_type(checker.artifact, right.type)
	if base_error != .None {return {}, base_error}
	set, set_error := type_info(checker.artifact, base)
	if set_error != .None {return {}, set_error}
	if set.kind == .Pointer {
		base, base_error = retained_underlying_type(checker.artifact, set.elem_a)
		if base_error != .None {return {}, base_error}
		set, set_error = type_info(checker.artifact, base)
		if set_error != .None {return {}, set_error}
	}
	if set.kind == .Map {
		if (right.mode != .Value && right.mode != .Variable && right.mode != .Context) ||
		   set.elem_a == 0 || set.elem_b == 0 {return retained_expr_uncovered(input, report)}
		artifact, artifact_error := artifact_data(checker.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, right.type, &path, 0) {return retained_expr_uncovered(input, report)}
		supported, support_error := retained_map_key_covered(checker.artifact, set.elem_a, input.description)
		if support_error != .None {return {}, support_error}
		if !supported {return retained_expr_uncovered(input, report)}
		nested.node, nested.expected_type = left_id, set.elem_a
		left, left_error := check_retained_expression(nested, report)
		if left_error != .None {return {}, left_error}
		if left.type == 0 || !retained_call_diagnostics_clean(input, diagnostic_start) {
			return retained_expr_uncovered(input, report)
		}
		context_name := "map 'not_in'" if invert else "map 'in'"
		left, error = retained_check_assignment(nested, left, set.elem_a, context_name, false, report)
		if error != .None {return {}, error}
		if !input.options.bedrock {
			helpers := [2]Retained_Runtime_Entity{.Map_Desired_Position, .Map_Probe_Distance}
			if input.dynamic_map_calls {
				if helper_error := retained_expression_runtime_helpers(input, report, {Retained_Runtime_Entity.Dynamic_Map_Get}, false); helper_error != .None {
					return {}, helper_error
				}
			} else if helper_error := retained_expression_runtime_helpers(input, report, helpers[:], false); helper_error != .None {
				return {}, helper_error
			}
		}
		if left.mode == .Invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
		if left.mode != .Constant && left.mode != .Value && left.mode != .Variable && left.mode != .Context {
			return retained_expr_uncovered(input, report)
		}
		result_type, type_error := retained_untyped_basic(checker.artifact, .Bool)
		if type_error != .None {return {}, type_error}
		return {mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
	}
	if set.kind != .Bit_Set || !set.retained_bit_set || set.elem_a == 0 {
		return retained_expr_uncovered(input, report)
	}
	nested.node, nested.expected_type = left_id, set.elem_a
	left, left_error := check_retained_expression(nested, report)
	if left_error != .None {return {}, left_error}
	if left.type == 0 || !retained_call_diagnostics_clean(input, diagnostic_start) {
		return retained_expr_uncovered(input, report)
	}
	context_name := "bit_set 'not_in'" if invert else "bit_set 'in'"
	left, error = retained_check_assignment(nested, left, set.elem_a, context_name, false, report)
	if error != .None {return {}, error}
	if left.mode == .Invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if right.mode != .Constant || left.mode != .Constant {
		if (right.mode != .Constant && right.mode != .Value && right.mode != .Variable && right.mode != .Context) ||
		   (left.mode != .Constant && left.mode != .Value && left.mode != .Variable && left.mode != .Context) {
			return retained_expr_uncovered(input, report)
		}
		result_type, type_error := retained_untyped_basic(checker.artifact, .Bool)
		if type_error != .None {return {}, type_error}
		return {mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
	}
	if set.retained_bit_set_range {return retained_expr_uncovered(input, report)}
	is_enum, enum_error := retained_complete_enum_operand(checker.artifact, {mode = .Constant, type = set.elem_a})
	if enum_error != .None {return {}, enum_error}
	if !is_enum {return retained_expr_uncovered(input, report)}
	if left.exact == 0 || u64(left.exact) > u64(len(checker.values)) ||
	   right.exact == 0 || u64(right.exact) > u64(len(checker.values)) {return {}, .Invalid_Constant}
	element := checker.values[int(left.exact) - 1].value
	mask := checker.values[int(right.exact) - 1].value
	if element.kind != .Integer || element.components[0].kind != .Integer ||
	   mask.kind != .Integer || mask.components[0].kind != .Integer ||
	   !valid_canonical_int(mask.components[0].text) || mask.components[0].text[0] == '-' {
		return retained_expr_uncovered(input, report)
	}
	enum_base, enum_base_error := retained_underlying_type(checker.artifact, set.elem_a)
	if enum_base_error != .None {return {}, enum_base_error}
	enum_info, enum_info_error := type_info(checker.artifact, enum_base)
	if enum_info_error != .None {return {}, enum_info_error}
	if enum_info.enum_min == 0 {return retained_expr_uncovered(input, report)}
	lower: i64
	if set.elem_b == 0 {
		minimum, minimum_error := constant_text(checker.artifact, enum_info.enum_min)
		if minimum_error != .None {return {}, minimum_error}
		low, low_error := const_to_integer(minimum, true, 64, input.description, input.scratch)
		if low_error != .None {return {}, low_error}
		lower = i64(low)
	}
	raw, raw_error := const_to_integer(element.components[0].text, true, 64, input.description, input.scratch)
	if raw_error == .Overflow || raw_error == .Invalid_Value || raw_error == .Truncates {
		return retained_expr_uncovered(input, report)
	}
	if raw_error != .None {return {}, raw_error}
	ordinal := i64(raw)
	if ordinal < lower {return retained_expr_uncovered(input, report)}
	index: u64
	if lower >= 0 {
		index = u64(ordinal) - u64(lower)
	} else if ordinal < 0 {
		index = u64(-(lower + 1)) - u64(-(ordinal + 1))
	} else {
		negative := u64(-(lower + 1)) + 1
		if u64(ordinal) > max(u64) - negative {return retained_expr_uncovered(input, report)}
		index = u64(ordinal) + negative
	}
	if index >= set.count {return retained_expr_uncovered(input, report)}
	present := false
	mask_text := mask.components[0].text
	if index / 4 < u64(len(mask_text)) {
		if index > u64(max(int)) {return retained_expr_uncovered(input, report)}
		shift: [32]u8
		shift_text := render_u64(index, shift[:])
		buffer := make([]u8, len(mask_text), input.scratch)
		if buffer == nil {return {}, .Allocation_Failed}
		defer delete(buffer, input.scratch)
		shifted, shift_error := const_shr(mask_text, shift_text, buffer, input.scratch)
		if shift_error != .None {return {}, shift_error}
		bit: [2]u8
		bit_text, bit_error := const_bit_and(shifted, "1", bit[:], input.scratch)
		if bit_error != .None {return {}, bit_error}
		present = bit_text == "1"
	}
	result_type, type_error := retained_untyped_basic(checker.artifact, .Bool)
	if type_error != .None {return {}, type_error}
	exact, exact_error := retained_store_exact(checker, 0, exact_bool(present != invert))
	if exact_error != .None {return {}, exact_error}
	return {mode = .Constant, type = result_type, exact = exact, provenance = {input.node, node.span}}, .None
}
