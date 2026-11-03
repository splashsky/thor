package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Proc_Part :: struct {
	type_node: syntax.Node_ID,
	variadic: bool,
	c_vararg: bool,
	any_int: bool,
}

@(private="package", require_results)
retained_proc_part_type :: proc(input: Retained_Check_Input, part: syntax.Node_ID, result: bool, report: ^Uncovered_Report) -> (Retained_Proc_Part, Error) {
	node, error := syntax.node(input.tree, part)
	if error != .None {return {}, .Invalid_Value}
	uncovered := input
	uncovered.node = part
	if node.kind != .Parameter_Declaration {
		if !result || node.kind == .Operator {return {}, retained_uncovered_node(uncovered, report)}
		return {type_node = part}, .None
	}
	first, first_error := syntax.first_child(input.tree, part)
	if first_error != .None || first == 0 {return {}, .Invalid_Value}
	first_node, first_node_error := syntax.node(input.tree, first)
	if first_node_error != .None {return {}, .Invalid_Value}
	c_vararg := false
	any_int := false
	if first_node.kind == .Parameter_Prefix_List {
		prefix, prefix_error := syntax.first_child(input.tree, first)
		if prefix_error != .None || prefix == 0 {return {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, prefix)
		prefix_node, prefix_node_error := syntax.node(input.tree, prefix)
		if next_error != .None || prefix_node_error != .None {return {}, .Invalid_Value}
		if next != 0 || prefix_node.kind != .Parameter_Prefix {return {}, retained_uncovered_node(uncovered, report)}
		hash, hash_error := syntax.first_child(input.tree, prefix)
		if hash_error != .None || hash == 0 {return {}, .Invalid_Value}
		name, name_error := syntax.next_sibling(input.tree, hash)
		if name_error != .None {return {}, .Invalid_Value}
		if name == 0 {return {}, retained_uncovered_node(uncovered, report)}
		hash_node, hash_node_error := syntax.node(input.tree, hash)
		name_node, name_node_error := syntax.node(input.tree, name)
		extra, extra_error := syntax.next_sibling(input.tree, name)
		view, view_error := source.view(input.snapshot)
		if hash_node_error != .None || name_node_error != .None || extra_error != .None || view_error != .None ||
		   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
			return {}, .Invalid_Value
		}
		if hash_node.kind != .Operator || name_node.kind != .Name || extra != 0 {
			return {}, retained_uncovered_node(uncovered, report)
		}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		if spelling == "c_vararg" {
			c_vararg = true
		} else if spelling == "any_int" && !result {
			any_int = true
		} else {
			return {}, retained_uncovered_node(uncovered, report)
		}
		hash_token, hash_token_error := syntax.token(input.tree, hash_node.tokens.start)
		if hash_token_error != .None {return {}, .Invalid_Value}
		if hash_token.kind != .Hash || u64(hash_node.tokens.end) != u64(hash_node.tokens.start) + 1 {
			return {}, retained_uncovered_node(uncovered, report)
		}
		first, first_error = syntax.next_sibling(input.tree, first)
		if first_error != .None || first == 0 {return {}, .Invalid_Value}
		first_node, first_node_error = syntax.node(input.tree, first)
		if first_node_error != .None {return {}, .Invalid_Value}
	}
	type_node := first
	if first_node.kind == .Name_List {
		colon, colon_error := syntax.next_sibling(input.tree, first)
		if colon_error != .None || colon == 0 {return {}, .Invalid_Value}
		colon_node, colon_node_error := syntax.node(input.tree, colon)
		if colon_node_error != .None || colon_node.kind != .Operator {return {}, .Invalid_Value}
		type_node, error = syntax.next_sibling(input.tree, colon)
		if error != .None || type_node == 0 {return {}, retained_uncovered_node(uncovered, report)}
	}
	next, next_error := syntax.next_sibling(input.tree, type_node)
	if next_error != .None {return {}, .Invalid_Value}
	if next != 0 {return {}, retained_uncovered_node(uncovered, report)}
	type_info, type_error := syntax.node(input.tree, type_node)
	if type_error != .None {return {}, .Invalid_Value}
	if type_info.kind != .Variadic_Type {
		if c_vararg {return {}, retained_uncovered_node(uncovered, report)}
		return {type_node = type_node, any_int = any_int}, .None
	}
	if result || any_int {return {}, retained_uncovered_node(uncovered, report)}
	if first_node.kind == .Name_List {
		name, name_error := syntax.first_child(input.tree, first)
		if name_error != .None || name == 0 {return {}, .Invalid_Value}
		after_name, after_error := syntax.next_sibling(input.tree, name)
		if after_error != .None {return {}, .Invalid_Value}
		if after_name != 0 {return {}, retained_uncovered_node(uncovered, report)}
	}
	operator, operator_error := syntax.first_child(input.tree, type_node)
	element, element_error := syntax.next_sibling(input.tree, operator)
	if operator_error != .None || operator == 0 || element_error != .None || element == 0 {return {}, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	extra, extra_error := syntax.next_sibling(input.tree, element)
	if operator_node_error != .None || operator_node.kind != .Operator || extra_error != .None || extra != 0 {
		return {}, .Invalid_Value
	}
	operator_token, operator_token_error := syntax.token(input.tree, operator_node.tokens.start)
	if operator_token_error != .None || operator_token.kind != .Range ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return {}, .Invalid_Value}
	return {type_node = element, variadic = true, c_vararg = c_vararg}, .None
}

@(private="package", require_results)
retained_proc_part_add :: proc(input: Retained_Check_Input, params, results: Scope_ID, part: syntax.Node_ID, result: bool, value_type: Type_ID, any_int: bool, report: ^Uncovered_Report) -> Error {
	checker := (^Retained_Checker_Data)(input.checker)
	if any_int {
		valid, valid_error := is_any_int_parameter_type(checker.artifact, value_type)
		if valid_error != .None {return valid_error}
		if !valid {
			uncovered := input
			uncovered.node = part
			return retained_uncovered_node(uncovered, report)
		}
	}
	node, error := syntax.node(input.tree, part)
	if error != .None {return .Invalid_Value}
	if node.kind != .Parameter_Declaration {
		return retained_proc_add(checker.artifact, params, results, result, "", value_type, node.span, any_int)
	}
	first, first_error := syntax.first_child(input.tree, part)
	if first_error != .None || first == 0 {return .Invalid_Value}
	first_node, first_node_error := syntax.node(input.tree, first)
	if first_node_error != .None {return .Invalid_Value}
	if first_node.kind == .Parameter_Prefix_List {
		first, first_error = syntax.next_sibling(input.tree, first)
		if first_error != .None || first == 0 {return .Invalid_Value}
		first_node, first_node_error = syntax.node(input.tree, first)
		if first_node_error != .None {return .Invalid_Value}
	}
	if first_node.kind != .Name_List {
		return retained_proc_add(checker.artifact, params, results, result, "", value_type, node.span, any_int)
	}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	name, name_error := syntax.first_child(input.tree, first)
	if name_error != .None || name == 0 {return .Invalid_Value}
	for name != 0 {
		name_node, name_node_error := syntax.node(input.tree, name)
		if name_node_error != .None || name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
			return .Invalid_Value
		}
		uncovered := input
		uncovered.node = name
		if name_node.kind != .Name {return retained_uncovered_node(uncovered, report)}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		add_error := retained_proc_add(checker.artifact, params, results, result, spelling, value_type, name_node.span, any_int)
		if add_error == .Invalid_Value {return retained_uncovered_node(uncovered, report)}
		if add_error != .None {return add_error}
		name, name_error = syntax.next_sibling(input.tree, name)
		if name_error != .None {return .Invalid_Value}
	}
	return .None
}
