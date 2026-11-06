package semantic

import "../diagnostic"
import "../syntax"
import "core:mem"

@(private="package")
retained_membership_assign_key :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, operand: Retained_Operand, destination: Type_ID, context_name: string) -> (Retained_Operand, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	is_enum, enum_error := retained_complete_enum_operand(checker.artifact, {mode = .Value, type = destination})
	if enum_error != .None {return {}, enum_error}
	if is_enum && (operand.mode == .Constant || operand.mode == .Value || operand.mode == .Variable) {
		source_enum, source_error := retained_complete_enum_operand(checker.artifact, operand)
		if source_error != .None {return {}, source_error}
		mismatch, suggestion := false, false
		if source_enum {
			equal, equal_error := types_equal(checker.artifact, operand.type, destination)
			if equal_error != .None {return {}, equal_error}
			if !equal {
				mismatch = true
				from_base, from_error := retained_underlying_type(checker.artifact, operand.type)
				to_base, to_error := retained_underlying_type(checker.artifact, destination)
				if from_error != .None {return {}, from_error}
				if to_error != .None {return {}, to_error}
				suggestion, equal_error = types_equal(checker.artifact, from_base, to_base)
				if equal_error != .None {return {}, equal_error}
			}
		} else if operand.mode == .Value || operand.mode == .Variable {
			basic, basic_error := retained_underlying_basic(checker.artifact, operand.type)
			if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
			class, class_error := retained_value_class(checker.artifact, operand.type)
			if class_error != .None && class_error != .Invalid_Kind {return {}, class_error}
			mismatch = basic_error == .None && class_error == .None && basic.typed != .Invalid && class == .Integer
		}
		if mismatch {
			if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
			expression, node_error := syntax.node(input.tree, operand.provenance.id)
			if node_error != .None || expression.span != operand.provenance.span ||
			   expression.span.end < expression.span.start ||
			   expression.span.end - expression.span.start > u64((max(int) - 64) / 4) {
				return {}, .Invalid_Value
			}
			arena: mem.Dynamic_Arena
			mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
			defer mem.dynamic_arena_destroy(&arena)
			scratch := mem.dynamic_arena_allocator(&arena)
			buffer := make([]u8, int(expression.span.end - expression.span.start) * 4 + 64, scratch)
			if buffer == nil {return {}, .Allocation_Failed}
			spelling, spelling_error := retained_expression_diagnostic_text(input, operand.provenance.id, buffer)
			if spelling_error == .Invalid_Kind || spelling_error == .Too_Small {return retained_expr_uncovered(input, report)}
			if spelling_error != .None {return {}, spelling_error}
			from, from_ok := render_deref_type(checker.artifact, operand.type, input.description, scratch)
			to, to_ok := render_deref_type(checker.artifact, destination, input.description, scratch)
			if !from_ok || !to_ok || from == to {return retained_expr_uncovered(input, report)}
			message, allocation_error := make([dynamic]u8, 0, 64, scratch)
			if allocation_error != nil {return {}, .Allocation_Failed}
			for part in ([?]string{"Cannot assign value '", spelling, "' of type '", from, "' to '", to, "' in ", context_name}) {
				if append_error := retained_typeid_append(&message, part); append_error != .None {return {}, append_error}
			}
			notes: [1]string
			note_count := 0
			if suggestion {
				prefix := "\tSuggestion: The expression may be directly casted to type "
				if len(to) > max(int) - len(prefix) {return {}, .Too_Large}
				note := make([]u8, len(prefix) + len(to), scratch)
				if note == nil {return {}, .Allocation_Failed}
				copy(note, prefix)
				copy(note[len(prefix):], to)
				notes[0], note_count = string(note), 1
			}
			if record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM_NAMED_ASSIGNMENT", severity = .Error, primary = expression.span, message = string(message[:]),
				notes = notes[:note_count],
			}); record_error != .None {return {}, record_error}
			return {mode = .Invalid, provenance = operand.provenance}, .None
		}
	}
	return retained_check_assignment(input, operand, destination, context_name, false, report)
}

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
		left, error = retained_membership_assign_key(nested, report, left, set.elem_a, context_name)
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
	inner, inner_node, inner_error := retained_builtin_unparen(input.tree, left_id)
	if inner_error != .None {return {}, inner_error}
	nested.node = inner
	left.provenance = {inner, inner_node.span}
	context_name := "bit_set 'not_in'" if invert else "bit_set 'in'"
	left, error = retained_membership_assign_key(nested, report, left, set.elem_a, context_name)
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
