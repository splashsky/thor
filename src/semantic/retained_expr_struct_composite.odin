package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_struct_keyed_composite :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID, type: Type_ID, members: Scope_ID, fields: []Type_ID, all_or_none: bool) -> (Retained_Operand, Error) {
	Entry :: struct {
		value: syntax.Node_ID,
		field: int,
	}
	entries := make([]Entry, len(fields), input.scratch)
	if entries == nil {return {}, .Allocation_Failed}
	defer delete(entries, input.scratch)
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return {}, artifact_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return {}, .Invalid_Value}
	count := 0
	for current := first; current != 0; {
		if count == len(entries) {return retained_expr_uncovered(input, report)}
		element, element_error := syntax.node(input.tree, current)
		if element_error != .None {return {}, .Invalid_Value}
		if element.kind != .Element_Value {return retained_expr_uncovered(input, report)}
		key, key_error := syntax.first_child(input.tree, current)
		if key_error != .None || key == 0 {return {}, .Invalid_Value}
		operator, operator_error := syntax.next_sibling(input.tree, key)
		if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
		value, value_error := syntax.next_sibling(input.tree, operator)
		if value_error != .None || value == 0 {return {}, .Invalid_Value}
		after, after_error := syntax.next_sibling(input.tree, value)
		key_node, key_node_error := syntax.node(input.tree, key)
		op_node, op_node_error := syntax.node(input.tree, operator)
		if after_error != .None || after != 0 || key_node_error != .None || op_node_error != .None ||
		   op_node.kind != .Operator || u64(op_node.tokens.end) != u64(op_node.tokens.start) + 1 {
			return {}, .Invalid_Value
		}
		if key_node.kind != .Identifier_Expression {return retained_expr_uncovered(input, report)}
		if key_node.span.file != view.file || key_node.span.end < key_node.span.start ||
		   key_node.span.end > u64(len(view.text)) {return {}, .Invalid_Value}
		token, token_error := syntax.token(input.tree, op_node.tokens.start)
		if token_error != .None || token.span != op_node.span || token.kind != .Assign {return {}, .Invalid_Value}
		name := view.text[int(key_node.span.start):int(key_node.span.end)]
		index, matched := 0, false
		for field in artifact.symbols {
			if field.scope != members {continue}
			if member_name(artifact, field) == name {matched = true; break}
			index += 1
		}
		if !matched || index >= len(fields) {return retained_expr_uncovered(input, report)}
		for prior in entries[:count] {
			if prior.field == index {return retained_expr_uncovered(input, report)}
		}
		entries[count] = {value, index}
		count += 1
		current, element_error = syntax.next_sibling(input.tree, current)
		if element_error != .None {return {}, .Invalid_Value}
	}
	if all_or_none && count != len(fields) {return retained_expr_uncovered(input, report)}
	has_runtime := false
	elements := make([]Exact_ID, len(fields), input.scratch)
	if elements == nil {return {}, .Allocation_Failed}
	defer delete(elements, input.scratch)
	for entry in entries[:count] {
		value, value_error := retained_checked_same_type_value(input, report, entry.value, fields[entry.field])
		if value_error != .None {return {}, value_error}
		if value.mode != .Constant {
			has_runtime = true
		} else if value.exact == 0 || u64(value.exact) > u64(len(checker.values)) {
			return {}, .Invalid_Constant
		}
		elements[entry.field] = value.exact
	}
	if !has_runtime {
		if count != len(fields) {return retained_expr_uncovered(input, report)}
		exact, exact_error := retained_store_exact(checker, 0, Exact_Value{kind = .Compound}, elements)
		if exact_error != .None {return {}, exact_error}
		return {mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
	}
	return {mode = .Value, type = type, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_struct_composite :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, list: syntax.Node_ID, type, base: Type_ID, info: Type_Info) -> (Retained_Operand, Error) {
	first, first_error := syntax.first_child(input.tree, list)
	if first_error != .None {return {}, .Invalid_Value}
	if first == 0 {
		data := (^Retained_Checker_Data)(input.checker)
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, type, &path, 0) {return retained_expr_uncovered(input, report)}
		exact, exact_error := retained_store_exact(data, 0, Exact_Value{kind = .Compound})
		if exact_error != .None {return {}, exact_error}
		return {mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
	}
	if !info.retained_struct || info.retained_soa || info.retained_struct_raw_union || info.members == 0 {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if _, attached := find_policy(artifact, base); attached {return retained_expr_uncovered(input, report)}
	count := 0
	for field in artifact.symbols {
		if field.scope == info.members {count += 1}
	}
	if count == 0 {return retained_expr_uncovered(input, report)}
	for default in artifact.defaults {
		if default.symbol == 0 || u64(default.symbol) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
		if artifact.symbols[int(default.symbol) - 1].scope == info.members {
			return retained_expr_uncovered(input, report)
		}
	}
	fields := make([]Type_ID, count, input.scratch)
	if fields == nil {return {}, .Allocation_Failed}
	defer delete(fields, input.scratch)
	index := 0
	for field in artifact.symbols {
		if field.scope != info.members {continue}
		name := member_name(artifact, field)
		if field.kind != .Variable || field.type == 0 || field.private || len(name) == 0 || is_blank(name) {
			return retained_expr_uncovered(input, report)
		}
		supported, support_error := retained_composite_type_supported(data.artifact, field.type)
		if support_error != .None {return {}, support_error}
		if !supported {return retained_expr_uncovered(input, report)}
		fields[index] = field.type
		index += 1
	}
	first_node, node_error := syntax.node(input.tree, first)
	if node_error != .None {return {}, .Invalid_Value}
	if first_node.kind == .Element_Value {
		return retained_struct_keyed_composite(input, report, node, first, type, info.members, fields, info.retained_struct_all_or_none)
	}
	elements := 0
	for current := first; current != 0; {
		element, element_error := syntax.node(input.tree, current)
		if element_error != .None {return {}, .Invalid_Value}
		if element.kind == .Element_Value || elements == max(int) {return retained_expr_uncovered(input, report)}
		elements += 1
		current, first_error = syntax.next_sibling(input.tree, current)
		if first_error != .None {return {}, .Invalid_Value}
	}
	if elements > 0 && elements != count && input.diagnostics != nil && count < max(int) {
		if elements < count && info.retained_struct_all_or_none {return retained_expr_uncovered(input, report)}
		current := first
		for field_type in fields[:min(elements, count)] {
			element, element_error := syntax.node(input.tree, current)
			if element_error != .None {return {}, .Invalid_Value}
			if element.kind != .Literal_Expression {return retained_expr_uncovered(input, report)}
			_, value_error := retained_checked_same_type_value(input, report, current, field_type)
			if value_error != .None {return {}, value_error}
			current, first_error = syntax.next_sibling(input.tree, current)
			if first_error != .None {return {}, .Invalid_Value}
		}
		span: source.Span
		got := elements
		if elements > count {
			excess, excess_error := syntax.node(input.tree, current)
			if excess_error != .None {return {}, .Invalid_Value}
			span, got = excess.span, count + 1
		} else {
			list_node, list_error := syntax.node(input.tree, list)
			if list_error != .None || list_node.tokens.end <= list_node.tokens.start {return {}, .Invalid_Value}
			brace, brace_error := syntax.token(input.tree, list_node.tokens.end - 1)
			if brace_error != .None || brace.kind != .Close_Brace || brace.span.end != node.span.end {
				return {}, .Invalid_Value
			}
			span = brace.span
		}
		messages: [1]diagnostic.Message
		text: [128]u8
		found, finding_error := check_composite_arity(count, got, span, messages[:], nil, text[:])
		if finding_error != .None {return {}, finding_error}
		if found != 1 {return {}, .Invalid_Value}
		messages[0].help = ""
		if record_error := retained_record_diagnostic(input.diagnostics, messages[0]); record_error != .None {
			return {}, record_error
		}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if elements != count {return retained_expr_uncovered(input, report)}
	has_runtime := false
	values := make([]Exact_ID, count, input.scratch)
	if values == nil {return {}, .Allocation_Failed}
	defer delete(values, input.scratch)
	current := first
	for field_type, value_index in fields {
		value, value_error := retained_checked_same_type_value(input, report, current, field_type)
		if value_error != .None {return {}, value_error}
		if value.mode != .Constant {
			has_runtime = true
		} else if value.exact == 0 || u64(value.exact) > u64(len(data.values)) {
			return {}, .Invalid_Constant
		}
		values[value_index] = value.exact
		current, first_error = syntax.next_sibling(input.tree, current)
		if first_error != .None {return {}, .Invalid_Value}
	}
	if !has_runtime {
		exact, exact_error := retained_store_exact(data, 0, Exact_Value{kind = .Compound}, values)
		if exact_error != .None {return {}, exact_error}
		return {mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
	}
	return {mode = .Value, type = type, provenance = {input.node, node.span}}, .None
}
