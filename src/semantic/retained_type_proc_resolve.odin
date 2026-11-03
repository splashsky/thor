package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_proc_part_type :: proc(input: Retained_Check_Input, part: syntax.Node_ID, result: bool, report: ^Uncovered_Report) -> (syntax.Node_ID, Error) {
	node, error := syntax.node(input.tree, part)
	if error != .None {return 0, .Invalid_Value}
	uncovered := input
	uncovered.node = part
	if node.kind != .Parameter_Declaration {
		if !result || node.kind == .Operator {return 0, retained_uncovered_node(uncovered, report)}
		return part, .None
	}
	first, first_error := syntax.first_child(input.tree, part)
	if first_error != .None || first == 0 {return 0, .Invalid_Value}
	first_node, first_node_error := syntax.node(input.tree, first)
	if first_node_error != .None {return 0, .Invalid_Value}
	type_node := first
	if first_node.kind == .Name_List {
		colon, colon_error := syntax.next_sibling(input.tree, first)
		if colon_error != .None || colon == 0 {return 0, .Invalid_Value}
		colon_node, colon_node_error := syntax.node(input.tree, colon)
		if colon_node_error != .None || colon_node.kind != .Operator {return 0, .Invalid_Value}
		type_node, error = syntax.next_sibling(input.tree, colon)
		if error != .None || type_node == 0 {return 0, retained_uncovered_node(uncovered, report)}
	} else if first_node.kind == .Parameter_Prefix_List {
		return 0, retained_uncovered_node(uncovered, report)
	}
	next, next_error := syntax.next_sibling(input.tree, type_node)
	if next_error != .None {return 0, .Invalid_Value}
	if next != 0 {return 0, retained_uncovered_node(uncovered, report)}
	type_info, type_error := syntax.node(input.tree, type_node)
	if type_error != .None {return 0, .Invalid_Value}
	if type_info.kind == .Variadic_Type {return 0, retained_uncovered_node(uncovered, report)}
	return type_node, .None
}

@(private="package", require_results)
retained_proc_part_add :: proc(input: Retained_Check_Input, params, results: Scope_ID, part: syntax.Node_ID, result: bool, value_type: Type_ID, report: ^Uncovered_Report) -> Error {
	checker := (^Retained_Checker_Data)(input.checker)
	node, error := syntax.node(input.tree, part)
	if error != .None {return .Invalid_Value}
	if node.kind != .Parameter_Declaration {
		return retained_proc_add(checker.artifact, params, results, result, "", value_type, node.span)
	}
	first, first_error := syntax.first_child(input.tree, part)
	if first_error != .None || first == 0 {return .Invalid_Value}
	first_node, first_node_error := syntax.node(input.tree, first)
	if first_node_error != .None {return .Invalid_Value}
	if first_node.kind != .Name_List {
		return retained_proc_add(checker.artifact, params, results, result, "", value_type, node.span)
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
		add_error := retained_proc_add(checker.artifact, params, results, result, spelling, value_type, name_node.span)
		if add_error == .Invalid_Value {return retained_uncovered_node(uncovered, report)}
		if add_error != .None {return add_error}
		name, name_error = syntax.next_sibling(input.tree, name)
		if name_error != .None {return .Invalid_Value}
	}
	return .None
}
