package semantic

import "../syntax"

@(private="package")
retained_struct_composite :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, list: syntax.Node_ID, type, base: Type_ID, info: Type_Info) -> (Retained_Operand, Error) {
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
		supported, support_error := retained_composite_basic(data.artifact, field.type)
		if support_error != .None {return {}, support_error}
		if !supported {return retained_expr_uncovered(input, report)}
		fields[index] = field.type
		index += 1
	}
	first, first_error := syntax.first_child(input.tree, list)
	if first_error != .None {return {}, .Invalid_Value}
	elements := 0
	for current := first; current != 0; {
		element, element_error := syntax.node(input.tree, current)
		if element_error != .None {return {}, .Invalid_Value}
		if element.kind == .Element_Value || elements == max(int) {return retained_expr_uncovered(input, report)}
		elements += 1
		current, first_error = syntax.next_sibling(input.tree, current)
		if first_error != .None {return {}, .Invalid_Value}
	}
	if elements != count {return retained_expr_uncovered(input, report)}
	has_runtime := false
	current := first
	for field_type in fields {
		value, value_error := retained_composite_element(input, report, current, field_type)
		if value_error != .None {return {}, value_error}
		if value.mode != .Constant {has_runtime = true}
		current, first_error = syntax.next_sibling(input.tree, current)
		if first_error != .None {return {}, .Invalid_Value}
	}
	if !has_runtime {return retained_expr_uncovered(input, report)}
	return {mode = .Value, type = type, provenance = {input.node, node.span}}, .None
}
