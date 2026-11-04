package semantic

import "../diagnostic"
import "../syntax"

@(private="package", require_results)
retained_composite_type_supported :: proc(artifact: Artifact, type: Type_ID) -> (bool, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {return false, data_error}
	current := type
	for _ in 0..=len(data.types) {
		basic, basic_error := retained_underlying_basic(artifact, current)
		if basic_error == .None {
			if basic.untyped != .Invalid || basic.typed == .Any {return false, .None}
			class, class_error := retained_value_class(artifact, current)
			if class_error == .Invalid_Kind {return false, .None}
			if class_error != .None {return false, class_error}
			return class == .Bool || class == .Integer || class == .Float || class == .Complex ||
			       class == .Quaternion || class == .String, .None
		}
		if basic_error != .Invalid_Kind {return false, basic_error}
		base, base_error := retained_underlying_type(artifact, current)
		if base_error != .None {return false, base_error}
		info, info_error := type_info(artifact, base)
		if info_error != .None {return false, info_error}
		if info.kind == .Enum || info.kind == .Struct {
			path: [65]Type_ID
			return retained_type_proven(data, current, &path, 0), .None
		}
		if info.kind != .Array || info.count == 0 || info.elem_a == 0 {return false, .None}
		current = info.elem_a
	}
	return false, .Dangling_Reference
}

@(private="package", require_results)
retained_checked_same_type_value :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, element: syntax.Node_ID, type: Type_ID) -> (Retained_Operand, Error) {
	element_input := input
	element_input.node, element_input.expected_type = element, type
	value, error := check_retained_expression(element_input, report)
	if error != .None {return {}, error}
	if value.type == 0 || value.mode != .Value && value.mode != .Variable && value.mode != .Constant {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	is_tuple, tuple_error := retained_operand_is_tuple(data.artifact, value)
	if tuple_error != .None {return {}, tuple_error}
	if is_tuple {return retained_expr_uncovered(input, report)}
	basic, basic_error := retained_basic_info(data.artifact, value.type)
	if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
	if basic_error == .None && basic.untyped != .Invalid {
		value, error = retained_convert_to_typed(input, value, type)
		if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
			return retained_expr_uncovered(input, report)
		}
		if error != .None {return {}, error}
	}
	equal, equal_error := types_equal(data.artifact, value.type, type)
	if equal_error != .None {return {}, equal_error}
	if !equal {return retained_expr_uncovered(input, report)}
	return value, .None
}

@(private="package", require_results)
retained_enum_set_constant_in_range :: proc(input: Retained_Check_Input, set: Type_Info, value: Retained_Operand) -> (bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	if value.exact == 0 || u64(value.exact) > u64(len(checker.values)) {return false, .None}
	exact := checker.values[int(value.exact) - 1].value
	if exact.kind != .Integer || exact.components[0].kind != .Integer ||
	   !valid_canonical_int(exact.components[0].text) {return false, .None}
	enum_base, enum_error := retained_underlying_type(checker.artifact, set.elem_a)
	if enum_error != .None {return false, enum_error}
	info, info_error := type_info(checker.artifact, enum_base)
	if info_error != .None {return false, info_error}
	if info.kind != .Enum || info.enum_min == 0 || info.enum_max == 0 {return false, .None}
	lower := "0"
	if set.elem_b == 0 {
		lower, enum_error = constant_text(checker.artifact, info.enum_min)
		if enum_error != .None {return false, enum_error}
	}
	upper, upper_error := constant_text(checker.artifact, info.enum_max)
	if upper_error != .None {return false, upper_error}
	low_cmp, low_error := const_cmp(exact.components[0].text, lower, input.scratch)
	if low_error != .None {return false, low_error}
	high_cmp, high_error := const_cmp(exact.components[0].text, upper, input.scratch)
	if high_error != .None {return false, high_error}
	return low_cmp >= 0 && high_cmp <= 0, .None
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
		if input.retention_owner != 0 {return retained_expr_uncovered(input, report)}
		list_id, list_error := syntax.next_sibling(input.tree, first)
		if list_error != .None || list_id == 0 {return {}, .Invalid_Value}
		list = list_id
		type_input := input
		type_input.node = first
		type, error = retained_resolve_type(type_input, report)
		if error != .None {return {}, error}
	}
	list_node, list_node_error := syntax.node(input.tree, list)
	after, after_error := syntax.next_sibling(input.tree, list)
	if list_node_error != .None || list_node.kind != .Element_List || after_error != .None || after != 0 {
		return {}, .Invalid_Value
	}
	if type == 0 {return retained_expr_uncovered(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	base, base_error := retained_underlying_type(data.artifact, type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	if info.kind == .Struct {
		return retained_struct_composite(input, report, node, list, type, base, info)
	}
	is_array := info.kind == .Array
	is_enum_set := info.kind == .Bit_Set && info.retained_bit_set && !info.retained_bit_set_range
	if !is_array && info.kind != .Slice && !is_enum_set || is_array && info.count == 0 {
		return retained_expr_uncovered(input, report)
	}
	if is_enum_set {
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
	count: u64
	for current := element; current != 0; {
		element_node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return {}, .Invalid_Value}
		if element_node.kind == .Element_Value || count == max(u64) {return retained_expr_uncovered(input, report)}
		count += 1
		current, element_error = syntax.next_sibling(input.tree, current)
		if element_error != .None {return {}, .Invalid_Value}
	}
	short := is_array && count > 0 && count < info.count
	if is_array && count != info.count && (!short || input.diagnostics == nil ||
	   count > u64(max(int)) || info.count > u64(max(i64))) {
		return retained_expr_uncovered(input, report)
	}
	has_runtime := false
	for current := element; current != 0; {
		value, value_error := retained_checked_same_type_value(input, report, current, info.elem_a)
		if value_error != .None {return {}, value_error}
		if is_enum_set && value.mode == .Constant {
			in_range, range_error := retained_enum_set_constant_in_range(input, info, value)
			if range_error != .None {return {}, range_error}
			if !in_range {return retained_expr_uncovered(input, report)}
		}
		if value.mode != .Constant {has_runtime = true}
		current, element_error = syntax.next_sibling(input.tree, current)
		if element_error != .None {return {}, .Invalid_Value}
	}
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
	if !has_runtime {return retained_expr_uncovered(input, report)}
	return {mode = .Value, type = type, provenance = {input.node, node.span}}, .None
}
