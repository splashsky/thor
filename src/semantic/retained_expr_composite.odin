package semantic

import "../diagnostic"
import "../syntax"

@(private="package", require_results)
retained_composite_type_supported :: proc(artifact: Artifact, type: Type_ID) -> (bool, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {return false, data_error}
	path: [65]Type_ID
	if !retained_type_proven(data, type, &path, 0) {return false, .None}
	current := type
	for _ in 0..=len(data.types) {
		base, base_error := retained_underlying_type(artifact, current)
		if base_error != .None {return false, base_error}
		info, info_error := type_info(artifact, base)
		if info_error != .None {return false, info_error}
		if info.kind != .Array {return info.kind != .Tuple && info.kind != .Void, .None}
		if info.count == 0 || info.elem_a == 0 {return false, .None}
		current = info.elem_a
	}
	return false, .Dangling_Reference
}

@(private="package", require_results)
retained_checked_same_type_value :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, element: syntax.Node_ID, type: Type_ID, set_element := false) -> (Retained_Operand, Error) {
	element_input := input
	element_input.node, element_input.expected_type = element, type
	data := (^Retained_Checker_Data)(input.checker)
	if set_element {
		base, base_error := retained_underlying_type(data.artifact, type)
		if base_error != .None {return {}, base_error}
		element_input.expected_type = base
	}
	value, error := check_retained_expression(element_input, report)
	if error != .None {return {}, error}
	if set_element && value.mode == .Invalid {return value, .None}
	if set_element {
		return retained_membership_assign_key(element_input, report, value, type, "a bit_set literal")
	}
	if value.type == 0 || value.mode != .Value && value.mode != .Variable && value.mode != .Constant {
		return retained_expr_uncovered(input, report)
	}
	is_tuple, tuple_error := retained_operand_is_tuple(data.artifact, value)
	if tuple_error != .None {return {}, tuple_error}
	if is_tuple {return retained_expr_uncovered(input, report)}
	basic, basic_error := retained_basic_info(data.artifact, value.type)
	if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
	if basic_error == .None && basic.untyped != .Invalid {
		if basic.untyped == .Nil {
			return retained_check_assignment(element_input, value, type, "structure literal", false, report)
		}
		value, error = retained_convert_to_typed(input, value, type)
		if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
			return retained_expr_uncovered(input, report)
		}
		if error != .None {return {}, error}
	}
	equal, equal_error := types_equal(data.artifact, value.type, type)
	if equal_error != .None {return {}, equal_error}
	if !equal {
		if value.mode != .Value && value.mode != .Variable {return retained_expr_uncovered(input, report)}
		relation, relation_error := retained_type_assignment_relation(data.artifact, value.type, type)
		if relation_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
		if relation_error != .None {return {}, relation_error}
		if relation.kind == .Not_Assignable {return retained_expr_uncovered(input, report)}
		value.mode, value.type, value.exact, value.symbol, value.builtin = .Value, type, 0, 0, 0
	}
	return value, .None
}

@(private="package", require_results)
retained_set_constant_index :: proc(input: Retained_Check_Input, set: Type_Info, value: Retained_Operand) -> (u64, bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	if value.exact == 0 || u64(value.exact) > u64(len(checker.values)) {return 0, false, .None}
	exact := checker.values[int(value.exact) - 1].value
	if exact.kind != .Integer || exact.components[0].kind != .Integer ||
	   !valid_canonical_int(exact.components[0].text) {return 0, false, .None}
	lower, upper := set.retained_bit_set_lower, set.retained_bit_set_upper
	if !set.retained_bit_set_range {
		enum_base, enum_error := retained_underlying_type(checker.artifact, set.elem_a)
		if enum_error != .None {return 0, false, enum_error}
		info, info_error := type_info(checker.artifact, enum_base)
		if info_error != .None {return 0, false, info_error}
		if info.kind != .Enum || info.enum_min == 0 || info.enum_max == 0 {return 0, false, .None}
		lower_text := "0"
		if set.elem_b == 0 {
			lower_text, enum_error = constant_text(checker.artifact, info.enum_min)
			if enum_error != .None {return 0, false, enum_error}
		}
		upper_text, text_error := constant_text(checker.artifact, info.enum_max)
		if text_error != .None {return 0, false, text_error}
		lower_bits, lower_error := const_to_integer(lower_text, true, 64, input.description, input.scratch)
		upper_bits, upper_error := const_to_integer(upper_text, true, 64, input.description, input.scratch)
		if lower_error == .Overflow || upper_error == .Overflow {return 0, false, .None}
		if lower_error != .None {return 0, false, lower_error}
		if upper_error != .None {return 0, false, upper_error}
		lower, upper = i64(lower_bits), i64(upper_bits)
	}
	raw, raw_error := const_to_integer(exact.components[0].text, true, 64, input.description, input.scratch)
	if raw_error == .Overflow || raw_error == .Invalid_Value || raw_error == .Truncates {return 0, false, .None}
	if raw_error != .None {return 0, false, raw_error}
	ordinal := i64(raw)
	if ordinal < lower || ordinal > upper {return 0, false, .None}
	index: u64
	if lower >= 0 {
		index = u64(ordinal) - u64(lower)
	} else if ordinal < 0 {
		index = u64(-(lower + 1)) - u64(-(ordinal + 1))
	} else {
		negative := u64(-(lower + 1)) + 1
		if u64(ordinal) > max(u64) - negative {return 0, false, .None}
		index = u64(ordinal) + negative
	}
	return index, index < set.count, .None
}

@(private="package")
retained_expr_composite :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	first, first_error := syntax.first_child(input.tree, input.node)
	if first_error != .None || first == 0 {return {}, .Invalid_Value}
	first_node, first_node_error := syntax.node(input.tree, first)
	if first_node_error != .None {return {}, .Invalid_Value}
	type := input.expected_type
	list := first
	if first_node.kind != .Element_List {
		list_id, list_error := syntax.next_sibling(input.tree, first)
		if list_error != .None || list_id == 0 {return {}, .Invalid_Value}
		list = list_id
	}
	list_node, list_node_error := syntax.node(input.tree, list)
	after, after_error := syntax.next_sibling(input.tree, list)
	if list_node_error != .None || list_node.kind != .Element_List || after_error != .None || after != 0 {
		return {}, .Invalid_Value
	}
	inferred := syntax.Node_ID(0)
	count: u64
	if first_node.kind != .Element_List {
		if first_node.kind == .Array_Type {
			parameters, parameters_error := syntax.first_child(input.tree, first)
			if parameters_error != .None || parameters == 0 {return {}, .Invalid_Value}
			marker, marker_error := syntax.first_child(input.tree, parameters)
			if marker_error != .None || marker == 0 {return {}, .Invalid_Value}
			marker_node, node_error := syntax.node(input.tree, marker)
			if node_error != .None {return {}, .Invalid_Value}
			if marker_node.kind == .Operator && marker_node.tokens.end == marker_node.tokens.start + 1 {
				token, token_error := syntax.token(input.tree, marker_node.tokens.start)
				if token_error != .None {return {}, .Invalid_Value}
				if token.kind == .Question {
					inferred = first
					element, element_error := syntax.first_child(input.tree, list)
					if element_error != .None {return {}, .Invalid_Value}
					for current := element; current != 0; {
						element_node, element_node_error := syntax.node(input.tree, current)
						if element_node_error != .None {return {}, .Invalid_Value}
						if element_node.kind == .Element_Value || count == max(u64) {
							return retained_expr_uncovered(input, report)
						}
						count += 1
						current, element_error = syntax.next_sibling(input.tree, current)
						if element_error != .None {return {}, .Invalid_Value}
					}
				}
			}
		}
		type_input := input
		type_input.node = first
		type, error = retained_resolve_type(type_input, report, inferred, count)
		if error != .None {return {}, error}
	}
	if type == 0 {return retained_expr_uncovered(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	base, base_error := retained_underlying_type(data.artifact, type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	is_set := info.kind == .Bit_Set && info.retained_bit_set
	if info.kind == .Union && info.retained_union {
		element, element_error := syntax.first_child(input.tree, list)
		if element_error != .None {return {}, .Invalid_Value}
		if element != 0 {return retained_expr_uncovered(input, report)}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, type, &path, 0) {return retained_expr_uncovered(input, report)}
		exact, store_error := retained_store_exact(data, 0, Exact_Value{kind = .Compound})
		if store_error != .None {return {}, store_error}
		return {mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
	}
	if info.kind == .Struct {
		return retained_struct_composite(input, report, node, list, type, base, info)
	}
	is_array := info.kind == .Array
	is_vector := info.kind == .SIMD
	if !is_array && !is_vector && info.kind != .Slice && !is_set || is_array && info.count == 0 {
		return retained_expr_uncovered(input, report)
	}
	if is_set {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, type, &path, 0) {return retained_expr_uncovered(input, report)}
	}
	supported, support_error := retained_composite_type_supported(data.artifact, info.elem_a)
	if support_error != .None {return {}, support_error}
	if !supported {return retained_expr_uncovered(input, report)}
	element, element_error := syntax.first_child(input.tree, list)
	if element_error != .None {return {}, .Invalid_Value}
	if element != 0 {
		element_node, node_error := syntax.node(input.tree, element)
		if node_error != .None {return {}, .Invalid_Value}
		if element_node.kind == .Element_Value && is_array {
			return retained_keyed_array_composite(input, report, node, element, type, info)
		}
	}
	if inferred == 0 {
		for current := element; current != 0; {
			element_node, node_error := syntax.node(input.tree, current)
			if node_error != .None {return {}, .Invalid_Value}
			if element_node.kind == .Element_Value || count == max(u64) {return retained_expr_uncovered(input, report)}
			count += 1
			current, element_error = syntax.next_sibling(input.tree, current)
			if element_error != .None {return {}, .Invalid_Value}
		}
	}
	short := is_array && count > 0 && count < info.count
	if is_array && count != info.count && (!short || input.diagnostics == nil ||
	   count > u64(max(int)) || info.count > u64(max(i64))) {
		return retained_expr_uncovered(input, report)
	}
	if is_vector && count > info.count {return retained_expr_uncovered(input, report)}
	has_runtime, invalid := false, false
	elements := make([dynamic]Exact_ID, 0, 0, input.scratch)
	defer delete(elements)
	mask_storage, bit_storage, combined_storage: [256]u8
	mask := "0"
	mask_known := true
	for current := element; current != 0; {
		if is_set {
			element_node, node_error := syntax.node(input.tree, current)
			if node_error != .None {return {}, .Invalid_Value}
			if element_node.kind == .Binary_Expression {
				left, left_error := syntax.first_child(input.tree, current)
				if left_error != .None || left == 0 {return {}, .Invalid_Value}
				operator, operator_error := syntax.next_sibling(input.tree, left)
				if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
				operator_node, operator_node_error := syntax.node(input.tree, operator)
				if operator_node_error != .None || operator_node.kind != .Operator ||
				   operator_node.tokens.end != operator_node.tokens.start + 1 {return {}, .Invalid_Value}
				token, token_error := syntax.token(input.tree, operator_node.tokens.start)
				if token_error != .None || token.span != operator_node.span {return {}, .Invalid_Value}
				if token.kind == .Or {
					uncovered := input
					uncovered.node = current
					return {}, retained_uncovered_node(uncovered, report)
				}
			}
		}
		value, value_error := retained_checked_same_type_value(input, report, current, info.elem_a, is_set)
		if value_error != .None {return {}, value_error}
		if value.mode == .Invalid {
			invalid = true
			current, element_error = syntax.next_sibling(input.tree, current)
			if element_error != .None {return {}, .Invalid_Value}
			continue
		}
		if is_set && value.mode == .Constant {
			index, in_range, range_error := retained_set_constant_index(input, info, value)
			if range_error != .None {return {}, range_error}
			if !in_range {return retained_expr_uncovered(input, report)}
			if index > u64(max(int)) {mask_known = false}
			if mask_known {
				digits: [32]u8
				bit, bit_error := const_shl("1", render_u64(index, digits[:]), bit_storage[:], input.scratch)
				if bit_error == .Too_Small {
					mask_known = false
				} else if bit_error != .None {
					return {}, bit_error
				} else {
					combined, combine_error := const_bit_or(mask, bit, combined_storage[:], input.scratch)
					if combine_error == .Too_Small {
						mask_known = false
					} else if combine_error != .None {
						return {}, combine_error
					} else {
						copy(mask_storage[:], combined)
						mask = string(mask_storage[:len(combined)])
					}
				}
			}
		}
		if value.mode != .Constant {has_runtime = true}
		if (is_array || is_vector || info.kind == .Slice) && value.mode == .Constant {
			if value.exact == 0 || u64(value.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
			if reserve(&elements, len(elements) + 1) != nil {return {}, .Allocation_Failed}
			append(&elements, value.exact)
		}
		current, element_error = syntax.next_sibling(input.tree, current)
		if element_error != .None {return {}, .Invalid_Value}
	}
	if invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if short {
		messages: [1]diagnostic.Message
		text: [128]u8
		found, finding_error := check_array_few(info.count, int(count), node.span, messages[:], nil, text[:])
		if finding_error != .None {return {}, finding_error}
		if found != 1 {return {}, .Invalid_Value}
		messages[0].help = ""
		if record_error := retained_record_diagnostic(input.diagnostics, messages[0]); record_error != .None {
			return {}, record_error
		}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if !has_runtime {
		if is_array || is_vector || info.kind == .Slice {
			if info.kind == .Slice {
				element_type, element_type_error := retained_underlying_type(data.artifact, info.elem_a)
				if element_type_error != .None {return {}, element_type_error}
				element_info, element_info_error := type_info(data.artifact, element_type)
				if element_info_error != .None {return {}, element_info_error}
				if element_info.kind == .Union || element_info.kind == .Struct && element_info.retained_struct_raw_union {
					return retained_expr_uncovered(input, report)
				}
				if retained_legacy_basic(element_info) == .Any {
					return {mode = .Value, type = type, provenance = {input.node, node.span}}, .None
				}
			}
			exact, exact_error := retained_store_exact(data, 0, Exact_Value{kind = .Compound}, elements[:])
			if exact_error != .None {return {}, exact_error}
			return {mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
		}
		if !is_set || !mask_known {return retained_expr_uncovered(input, report)}
		exact, exact_error := retained_store_exact(data, 0, Exact_Value{
			kind = .Integer, components = {{kind = .Integer, text = mask}, {}, {}, {}},
		})
		if exact_error != .None {return {}, exact_error}
		return {mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
	}
	return {mode = .Value, type = type, provenance = {input.node, node.span}}, .None
}
