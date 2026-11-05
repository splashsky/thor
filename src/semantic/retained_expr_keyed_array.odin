package semantic

import "../syntax"

@(private="package", require_results)
retained_array_key_index :: proc(input: Retained_Check_Input, value: Retained_Operand) -> (u64, bool, Error) {
	if value.mode != .Constant || value.type == 0 {return 0, false, .None}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, value.type)
	if class_error == .Invalid_Kind {return 0, false, .None}
	if class_error != .None {return 0, false, class_error}
	if class != .Integer {return 0, false, .None}
	return retained_array_count(input, value)
}

@(private="package")
retained_keyed_array_composite :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID, type: Type_ID, info: Type_Info) -> (Retained_Operand, Error) {
	if info.count == 0 || info.count > u64(max(int)) {return retained_expr_uncovered(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	filled := make([]bool, int(info.count), input.scratch)
	if filled == nil {return {}, .Allocation_Failed}
	defer delete(filled, input.scratch)
	elements := make([]Exact_ID, int(info.count), input.scratch)
	if elements == nil {return {}, .Allocation_Failed}
	defer delete(elements, input.scratch)
	has_runtime := false
	for current := first; current != 0; {
		entry, entry_error := syntax.node(input.tree, current)
		if entry_error != .None {return {}, .Invalid_Value}
		if entry.kind != .Element_Value {return retained_expr_uncovered(input, report)}
		key, key_error := syntax.first_child(input.tree, current)
		if key_error != .None || key == 0 {return {}, .Invalid_Value}
		operator, operator_error := syntax.next_sibling(input.tree, key)
		if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
		value_node, value_error := syntax.next_sibling(input.tree, operator)
		if value_error != .None || value_node == 0 {return {}, .Invalid_Value}
		after, after_error := syntax.next_sibling(input.tree, value_node)
		op_node, op_error := syntax.node(input.tree, operator)
		if after_error != .None || after != 0 || op_error != .None ||
		   op_node.kind != .Operator || op_node.tokens.end != op_node.tokens.start + 1 {
			return {}, .Invalid_Value
		}
		token, token_error := syntax.token(input.tree, op_node.tokens.start)
		if token_error != .None || token.span != op_node.span || token.kind != .Assign {
			return {}, .Invalid_Value
		}
		key_node, node_error := syntax.node(input.tree, key)
		if node_error != .None {return {}, .Invalid_Value}
		key_input := input
		key_input.node, key_input.expected_type = key, 0
		low, high: u64
		if key_node.kind == .Range_Expression {
			interval, range_error := retained_check_range(key_input, report, false, false)
			if range_error != .None {return {}, range_error}
			low_value, low_known, low_error := retained_array_key_index(key_input, interval.lower)
			high_value, high_known, high_error := retained_array_key_index(key_input, interval.upper)
			if low_error != .None {return {}, low_error}
			if high_error != .None {return {}, high_error}
			if !low_known || !high_known {return retained_expr_uncovered(input, report)}
			low, high = low_value, high_value
			if !interval.half_open {
				if high >= info.count {return retained_expr_uncovered(input, report)}
				high += 1
			}
		} else {
			index, index_error := check_retained_expression(key_input, report)
			if index_error != .None {return {}, index_error}
			known: bool
			low, known, index_error = retained_array_key_index(key_input, index)
			if index_error != .None {return {}, index_error}
			if !known || low >= info.count {return retained_expr_uncovered(input, report)}
			high = low + 1
		}
		if low >= high || high > info.count {return retained_expr_uncovered(input, report)}
		for i := low; i < high; i += 1 {
			if filled[int(i)] {return retained_expr_uncovered(input, report)}
			filled[int(i)] = true
		}
		value, check_error := retained_checked_same_type_value(input, report, value_node, info.elem_a)
		if check_error != .None {return {}, check_error}
		if value.mode != .Constant {
			has_runtime = true
		} else if value.exact == 0 || u64(value.exact) > u64(len(checker.values)) {
			return {}, .Invalid_Constant
		}
		for i := low; i < high; i += 1 {elements[int(i)] = value.exact}
		current, entry_error = syntax.next_sibling(input.tree, current)
		if entry_error != .None {return {}, .Invalid_Value}
	}
	sparse := false
	for present in filled {
		if !present {sparse = true; break}
	}
	if sparse {
		basic, basic_error := retained_underlying_basic(checker.artifact, info.elem_a)
		if basic_error == .Invalid_Kind || basic_error == .Unresolved {return retained_expr_uncovered(input, report)}
		if basic_error != .None {return {}, basic_error}
		class, class_error := retained_value_class(checker.artifact, info.elem_a)
		if class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
		if class_error != .None {return {}, class_error}
		if basic.typed == .Invalid || class != .Integer {return retained_expr_uncovered(input, report)}
		if !has_runtime {
			buffer: [32]u8
			zero, zero_error := exact_rune(0, buffer[:])
			if zero_error != .None {return {}, zero_error}
			zero_id, store_error := retained_store_exact(checker, 0, zero)
			if store_error != .None {return {}, store_error}
			for present, i in filled {
				if !present {elements[i] = zero_id}
			}
		}
	}
	if has_runtime {return {mode = .Value, type = type, provenance = {input.node, node.span}}, .None}
	exact, exact_error := retained_store_exact(checker, 0, Exact_Value{kind = .Compound}, elements)
	if exact_error != .None {return {}, exact_error}
	return {mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
}
