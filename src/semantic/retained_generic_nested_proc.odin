package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_generic_nested_parts :: proc(
	input: Retained_Check_Input, list: syntax.Node_ID, header: ^Retained_Generic_Header,
	names: ^[dynamic]string, introduced: ^[dynamic]Retained_Generic_Header_Name, result: bool, depth: int,
) -> (bool, Error) {
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return false, .Invalid_Value}
	report: Uncovered_Report
	part, part_error := syntax.first_child(input.tree, list)
	if part_error != .None {return false, .Invalid_Value}
	for part != 0 {
		node, node_error := syntax.node(input.tree, part)
		if node_error != .None {return false, .Invalid_Value}
		info, info_error := retained_proc_part_type(input, part, result, &report)
		if info_error == .Uncovered_Construct {return false, .None}
		if info_error != .None {return false, info_error}
		if info.type_node == 0 || info.default_node != 0 || info.variadic || info.c_vararg ||
		   info.invalid_c_vararg || info.any_int || info.no_alias || info.no_broadcast || info.using_param {
			return false, .None
		}
		dependent := false
		if result {
			dependency_error: Error
			dependent, dependency_error = retained_generic_result_dependency(input, info.type_node, header)
			if dependency_error == .Uncovered_Construct {return false, .None}
			if dependency_error != .None {return false, dependency_error}
		}
		if !dependent {
			before := len(header.names)
			known, type_error := retained_generic_declaration_type(input, info.type_node, header, depth + 1)
			if type_error != .None || !known {return known, type_error}
			if header.duplicate_count != 0 {return false, .None}
			for binding in header.names[before:] {
				if len(introduced^) == max(int) {return false, .Too_Large}
				if reserve(introduced, len(introduced^) + 1) != nil {return false, .Allocation_Failed}
				append(introduced, binding)
			}
		}
		if node.kind == .Parameter_Declaration {
			first, first_error := syntax.first_child(input.tree, part)
			if first_error != .None || first == 0 {return false, .Invalid_Value}
			first_node, first_node_error := syntax.node(input.tree, first)
			if first_node_error != .None {return false, .Invalid_Value}
			if first_node.kind == .Name_List {
				name, name_error := syntax.first_child(input.tree, first)
				if name_error != .None || name == 0 {return false, .Invalid_Value}
				for name != 0 {
					name_node, name_node_error := syntax.node(input.tree, name)
					if name_node_error != .None || name_node.kind != .Name ||
					   source.validate_span(input.snapshot, name_node.span) != .None {return false, .None}
					spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
					if spelling != "_" {
						for previous in names^ {
							if previous == spelling {return false, .None}
						}
						for binding in introduced^ {
							if binding.name == spelling {return false, .None}
						}
						if reserve(names, len(names^) + 1) != nil {return false, .Allocation_Failed}
						append(names, spelling)
						found := false
						for previous, index in header.names {
							if previous.name != spelling {continue}
							header.names[index] = {name = spelling, span = name_node.span}
							found = true
							break
						}
						if !found {
							if reserve(&header.names, len(header.names) + 1) != nil {return false, .Allocation_Failed}
							append(&header.names, Retained_Generic_Header_Name{name = spelling, span = name_node.span})
						}
					}
					name, name_error = syntax.next_sibling(input.tree, name)
					if name_error != .None {return false, .Invalid_Value}
				}
			}
		}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return false, .Invalid_Value}
	}
	return true, .None
}

@(private="package", require_results)
retained_generic_nested_procedure :: proc(input: Retained_Check_Input, id: syntax.Node_ID, outer: ^Retained_Generic_Header, depth: int) -> (bool, Error) {
	polymorphic, polymorphic_error := retained_generic_type_polymorphic(input, id, outer, true)
	if polymorphic_error != .None {return false, polymorphic_error}
	if !polymorphic {return retained_generic_header_concrete_type(input, id)}
	operator, operator_error := syntax.first_child(input.tree, id)
	if operator_error != .None || operator == 0 {return false, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   operator_node.tokens.end != operator_node.tokens.start + 1 {return false, .Invalid_Value}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_Proc || token.span != operator_node.span {return false, .Invalid_Value}
	parameters, parameters_error := syntax.next_sibling(input.tree, operator)
	if parameters_error != .None || parameters == 0 {return false, .Invalid_Value}
	parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
	if parameters_node_error != .None {return false, .Invalid_Value}
	if parameters_node.kind == .Calling_Convention {
		report: Uncovered_Report
		_, convention_error := retained_proc_written_convention(input, parameters, &report)
		if convention_error == .Uncovered_Construct || convention_error == .Invalid_Kind {return false, .None}
		if convention_error != .None {return false, convention_error}
		parameters, parameters_error = syntax.next_sibling(input.tree, parameters)
		if parameters_error != .None || parameters == 0 {return false, .Invalid_Value}
		parameters_node, parameters_node_error = syntax.node(input.tree, parameters)
		if parameters_node_error != .None {return false, .Invalid_Value}
	}
	if parameters_node.kind != .Parameter_List {return false, .None}
	local := Retained_Generic_Header{polymorphic = outer.polymorphic}
	bindings, allocation_error := make([dynamic]Retained_Generic_Header_Name, 0, len(outer.names), input.scratch)
	if allocation_error != nil {delete(bindings); return false, .Allocation_Failed}
	local.names = bindings
	defer delete(local.names)
	for binding in outer.names {append(&local.names, binding)}
	names, names_error := make([dynamic]string, 0, 0, input.scratch)
	if names_error != nil {delete(names); return false, .Allocation_Failed}
	defer delete(names)
	introduced, introduced_error := make([dynamic]Retained_Generic_Header_Name, 0, 0, input.scratch)
	if introduced_error != nil {delete(introduced); return false, .Allocation_Failed}
	defer delete(introduced)
	known, parts_error := retained_generic_nested_parts(input, parameters, &local, &names, &introduced, false, depth)
	if parts_error != .None || !known {return known, parts_error}
	next, next_error := syntax.next_sibling(input.tree, parameters)
	if next_error != .None {return false, .Invalid_Value}
	if next != 0 {
		arrow, arrow_error := syntax.node(input.tree, next)
		if arrow_error != .None || arrow.kind != .Operator || arrow.tokens.end != arrow.tokens.start + 1 {
			return false, .None
		}
		arrow_token, arrow_token_error := syntax.token(input.tree, arrow.tokens.start)
		if arrow_token_error != .None || arrow_token.kind != .Arrow || arrow_token.span != arrow.span {
			return false, .None
		}
		results, results_error := syntax.next_sibling(input.tree, next)
		if results_error != .None || results == 0 {return false, .Invalid_Value}
		results_node, results_node_error := syntax.node(input.tree, results)
		after, after_error := syntax.next_sibling(input.tree, results)
		if results_node_error != .None || after_error != .None {return false, .Invalid_Value}
		if results_node.kind != .Result_List || after != 0 {return false, .None}
		known, parts_error = retained_generic_nested_parts(input, results, &local, &names, &introduced, true, depth)
		if parts_error != .None || !known {return known, parts_error}
	}
	for binding in introduced {
		for previous in outer.names {
			if previous.name == binding.name {return false, .None}
		}
	}
	if len(introduced) > max(int) - len(outer.names) {return false, .Too_Large}
	if reserve(&outer.names, len(outer.names) + len(introduced)) != nil {return false, .Allocation_Failed}
	for binding in introduced {append(&outer.names, binding)}
	if len(introduced) != 0 {outer.polymorphic = true}
	return true, .None
}
