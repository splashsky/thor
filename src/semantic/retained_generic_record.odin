package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Generic_Record :: struct {
	input: Retained_Check_Input,
	owner: Symbol_ID,
	kind: syntax.Kind,
	fields: syntax.Node_ID,
	parameter: string,
	parameter_span: source.Span,
}

@(private="package", require_results)
retained_generic_record_scalar_argument :: proc(artifact: Artifact, type: Type_ID) -> (bool, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	current := type
	for _ in 0..=len(data.types) {
		if current == 0 || u64(current) > u64(len(data.types)) {return false, .Invalid_Type}
		info := data.types[int(current) - 1]
		#partial switch info.kind {
		case .Alias, .Distinct:
			if info.elem_a == 0 {return false, .None}
			current = info.elem_a
		case .Basic:
			return info.basic.typed != .Invalid && info.basic.untyped == .Invalid, .None
		case .Boolean, .Integer, .Float, .String, .CString, .Typeid, .Any, .Raw_Pointer:
			return true, .None
		case:
			return false, .None
		}
	}
	return false, .None
}

@(private="package", require_results)
retained_generic_record_declaration :: proc(input: Retained_Check_Input, callee: syntax.Node_ID, report: ^Uncovered_Report) -> (Retained_Generic_Record, bool, Error) {
	node, error := syntax.node(input.tree, callee)
	if error != .None {return {}, false, .Invalid_Value}
	if node.kind != .Identifier_Expression {return {}, false, .None}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
		return {}, false, .Invalid_Value
	}
	data := (^Retained_Checker_Data)(input.checker)
	name := view.text[int(node.span.start):int(node.span.end)]
	symbol, lookup_error := lookup_name(data.artifact, input.scope, name)
	if lookup_error == .Unresolved {return {}, false, .None}
	if lookup_error != .None {return {}, false, lookup_error}
	kind, kind_error := symbol_kind(data.artifact, symbol)
	if kind_error != .None {return {}, false, kind_error}
	if kind != .Constant {return {}, false, .None}
	index := -1
	for entry, i in data.declarations {
		if entry.collected.symbol == symbol {index = i; break}
	}
	if index < 0 {return {}, false, .None}
	entry := data.declarations[index]
	file_index := -1
	for file, i in input.declaration_files {
		if file.file != entry.collected.file {continue}
		if file_index >= 0 {return {}, false, .Invalid_Value}
		file_index = i
	}
	if file_index < 0 {return {}, false, .None}
	file := input.declaration_files[file_index]
	declaration, declaration_error := syntax.node(file.tree, entry.collected.declaration)
	if declaration_error != .None {return {}, false, .Invalid_Value}
	if declaration.kind != .Value_Declaration {return {}, false, .None}
	first, first_error := syntax.first_child(file.tree, entry.collected.declaration)
	if first_error != .None || first == 0 {return {}, false, .Invalid_Value}
	region, region_error := syntax.next_sibling(file.tree, first)
	if region_error != .None {return {}, false, .Invalid_Value}
	if region == 0 {return {}, false, .None}
	region_node, region_node_error := syntax.node(file.tree, region)
	if region_node_error != .None {return {}, false, .Invalid_Value}
	if region_node.kind != .Value_Region {return {}, false, .None}
	list, list_error := syntax.first_child(file.tree, region)
	if list_error != .None || list == 0 {return {}, false, .Invalid_Value}
	list_node, list_node_error := syntax.node(file.tree, list)
	if list_node_error != .None {return {}, false, .Invalid_Value}
	if list_node.kind != .Expression_List {return {}, false, .None}
	root, root_error := syntax.first_child(file.tree, list)
	if root_error != .None || root == 0 {return {}, false, .Invalid_Value}
	root_node, root_node_error := syntax.node(file.tree, root)
	if root_node_error != .None {return {}, false, .Invalid_Value}
	if root_node.kind != .Struct_Type && root_node.kind != .Union_Type {return {}, false, .None}
	operator, operator_error := syntax.first_child(file.tree, root)
	if operator_error != .None || operator == 0 {return {}, false, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(file.tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return {}, false, .Invalid_Value}
	operator_token, operator_token_error := syntax.token(file.tree, operator_node.tokens.start)
	if operator_token_error != .None || operator_token.span != operator_node.span ||
	   root_node.kind == .Struct_Type && operator_token.kind != .Kw_Struct ||
	   root_node.kind == .Union_Type && operator_token.kind != .Kw_Union {return {}, false, .Invalid_Value}
	parameters, parameters_error := syntax.next_sibling(file.tree, operator)
	if parameters_error != .None || parameters == 0 {return {}, false, .Invalid_Value}
	parameters_node, parameters_node_error := syntax.node(file.tree, parameters)
	if parameters_node_error != .None {return {}, false, .Invalid_Value}
	if parameters_node.kind != .Parameter_List {return {}, false, .None}
	declaration_input, context_error := retained_declaration_input(input, entry, file, report)
	if context_error != .None {return {}, true, context_error}
	declaration_input.node = root
	if _, check_error := retained_check_node(declaration_input, report); check_error != .None {
		return {}, true, check_error
	}
	if declaration.parent != 1 || entry.declaring_scope != entry.file_scope || entry.collected.value_index != 0 {
		return {}, true, retained_uncovered_node(declaration_input, report)
	}
	if entry.state != .Unresolved {return {}, true, retained_uncovered_node(declaration_input, report)}
	type_node := syntax.Node_ID(0)
	value, value_error := retained_declaration_value_node(declaration_input, entry.collected, &type_node, report)
	if value_error != .None {return {}, true, value_error}
	if value != root || type_node != 0 {return {}, true, retained_uncovered_node(declaration_input, report)}
	part, part_error := syntax.first_child(file.tree, parameters)
	if part_error != .None {return {}, true, .Invalid_Value}
	if part == 0 {return {}, true, retained_uncovered_node(declaration_input, report)}
	part_node, part_node_error := syntax.node(file.tree, part)
	after_part, after_part_error := syntax.next_sibling(file.tree, part)
	if part_node_error != .None || after_part_error != .None {return {}, true, .Invalid_Value}
	if part_node.kind != .Parameter_Declaration || after_part != 0 {
		return {}, true, retained_uncovered_node(declaration_input, report)
	}
	names, names_error := syntax.first_child(file.tree, part)
	if names_error != .None || names == 0 {return {}, true, .Invalid_Value}
	names_node, names_node_error := syntax.node(file.tree, names)
	if names_node_error != .None {return {}, true, .Invalid_Value}
	if names_node.kind != .Name_List {return {}, true, retained_uncovered_node(declaration_input, report)}
	parameter, parameter_error := syntax.first_child(file.tree, names)
	if parameter_error != .None || parameter == 0 {return {}, true, .Invalid_Value}
	parameter_node, parameter_node_error := syntax.node(file.tree, parameter)
	after_parameter, after_parameter_error := syntax.next_sibling(file.tree, parameter)
	if parameter_node_error != .None || after_parameter_error != .None {return {}, true, .Invalid_Value}
	if parameter_node.kind != .Name || after_parameter != 0 {
		return {}, true, retained_uncovered_node(declaration_input, report)
	}
	colon, colon_error := syntax.next_sibling(file.tree, names)
	if colon_error != .None || colon == 0 {return {}, true, .Invalid_Value}
	colon_node, colon_node_error := syntax.node(file.tree, colon)
	if colon_node_error != .None || colon_node.kind != .Operator ||
	   u64(colon_node.tokens.end) != u64(colon_node.tokens.start) + 1 {return {}, true, .Invalid_Value}
	colon_token, colon_token_error := syntax.token(file.tree, colon_node.tokens.start)
	if colon_token_error != .None || colon_token.kind != .Colon || colon_token.span != colon_node.span {
		return {}, true, .Invalid_Value
	}
	type_name, type_name_error := syntax.next_sibling(file.tree, colon)
	if type_name_error != .None || type_name == 0 {return {}, true, .Invalid_Value}
	type_name_node, type_name_node_error := syntax.node(file.tree, type_name)
	after_type, after_type_error := syntax.next_sibling(file.tree, type_name)
	if type_name_node_error != .None || after_type_error != .None {return {}, true, .Invalid_Value}
	if type_name_node.kind != .Identifier_Expression || after_type != 0 {
		return {}, true, retained_uncovered_node(declaration_input, report)
	}
	definition_view, definition_view_error := source.view(file.snapshot)
	if definition_view_error != .None || parameter_node.span.end < parameter_node.span.start ||
	   parameter_node.span.end > u64(len(definition_view.text)) ||
	   type_name_node.span.end < type_name_node.span.start || type_name_node.span.end > u64(len(definition_view.text)) {
		return {}, true, .Invalid_Value
	}
	parameter_text := definition_view.text[int(parameter_node.span.start):int(parameter_node.span.end)]
	type_text := definition_view.text[int(type_name_node.span.start):int(type_name_node.span.end)]
	if parameter_text == "" || parameter_text == "_" || type_text != "typeid" {
		return {}, true, retained_uncovered_node(declaration_input, report)
	}
	type_symbol, type_error := lookup_name(data.artifact, entry.declaring_scope, type_text)
	if type_error == .Unresolved {return {}, true, retained_uncovered_node(declaration_input, report)}
	if type_error != .None {return {}, true, type_error}
	type_operand, universe_error := retained_universe_operand(input.checker, type_symbol)
	if universe_error == .Unresolved {return {}, true, retained_uncovered_node(declaration_input, report)}
	if universe_error != .None {return {}, true, universe_error}
	basic, basic_error := retained_basic_info(data.artifact, type_operand.type)
	if basic_error == .Invalid_Kind {return {}, true, retained_uncovered_node(declaration_input, report)}
	if basic_error != .None {return {}, true, basic_error}
	if type_operand.mode != .Type || basic.typed != .Typeid {
		return {}, true, retained_uncovered_node(declaration_input, report)
	}
	fields, fields_error := syntax.next_sibling(file.tree, parameters)
	if fields_error != .None || fields == 0 {return {}, true, .Invalid_Value}
	fields_node, fields_node_error := syntax.node(file.tree, fields)
	after_fields, after_fields_error := syntax.next_sibling(file.tree, fields)
	if fields_node_error != .None || after_fields_error != .None {return {}, true, .Invalid_Value}
	if fields_node.kind != .Field_List || after_fields != 0 {
		return {}, true, retained_uncovered_node(declaration_input, report)
	}
	return {declaration_input, symbol, root_node.kind, fields, parameter_text, parameter_node.span}, true, .None
}

@(private="package", require_results)
retained_generic_record_call :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, callee_id, args_id: syntax.Node_ID) -> (Retained_Operand, bool, Error) {
	record, recognized, error := retained_generic_record_declaration(input, callee_id, report)
	if error != .None || !recognized {return {}, recognized, error}
	argument, argument_error := syntax.first_child(input.tree, args_id)
	if argument_error != .None {return {}, true, .Invalid_Value}
	if argument == 0 {return {}, true, retained_uncovered_node(input, report)}
	after_argument, after_error := syntax.next_sibling(input.tree, argument)
	if after_error != .None {return {}, true, .Invalid_Value}
	if after_argument != 0 {return {}, true, retained_uncovered_node(input, report)}
	field, field_error := syntax.first_child(record.input.tree, record.fields)
	if field_error != .None {return {}, true, .Invalid_Value}
	argument_input := input
	argument_input.node, argument_input.expected_type = argument, 0
	argument_type, type_error := retained_resolve_type(argument_input, report)
	if type_error != .None {return {}, true, type_error}
	data := (^Retained_Checker_Data)(input.checker)
	callee_node, callee_error := syntax.node(input.tree, callee_id)
	if callee_error != .None {return {}, true, .Invalid_Value}
	covered, covered_error := retained_generic_record_scalar_argument(data.artifact, argument_type)
	if covered_error != .None {return {}, true, covered_error}
	if !covered {return {}, true, retained_uncovered_node(argument_input, report)}
	args := [?]Retained_Operand{{mode = .Type, type = argument_type}}
	instance, created, reserve_error := retained_generic_instance_reserve(input.checker, record.owner, args[:], input.scratch)
	if reserve_error != .None {return {}, true, reserve_error}
	if !created {
		state, state_error := retained_generic_instance_state(data.artifact, instance)
		if state_error != .None {return {}, true, state_error}
		if state == .Resolving {return {}, true, retained_uncovered_node(input, report)}
		if state == .Incomplete {
			if resume_error := retained_generic_instance_resume(data.artifact, instance); resume_error != .None {
				return {}, true, resume_error
			}
		} else {
			call_node, node_error := syntax.node(input.tree, input.node)
			if node_error != .None {return {}, true, .Invalid_Value}
			if dependency_error := retained_reference_dependency(input, record.owner, callee_node.span); dependency_error != .None {
				return {}, true, dependency_error
			}
			return {mode = .Type, type = instance, provenance = {input.node, call_node.span}}, true, .None
		}
	}
	completed := false
	defer if !completed { _ = retained_generic_instance_suspend(data.artifact, instance) }
	bindings, scope_error := artifact_scope(data.artifact, record.input.scope, .Block)
	if scope_error != .None {return {}, true, scope_error}
	if bind_error := retained_generic_bind_type(input.checker, bindings, record.parameter, argument_type, record.parameter_span); bind_error != .None {
		return {}, true, bind_error
	}
	members, member_error := artifact_scope(data.artifact, bindings, .Block)
	if member_error != .None {return {}, true, member_error}
	field_input := record.input
	field_input.scope = bindings
	for current := field; current != 0; {
		type_node := current
		if record.kind == .Struct_Type {
			field_type_error: Error
			type_node, field_type_error = retained_struct_field_type(field_input, current, report)
			if field_type_error != .None {return {}, true, field_type_error}
		}
		field_input.node = type_node
		value_type, value_type_error := retained_resolve_type(field_input, report)
		if value_type_error != .None {return {}, true, value_type_error}
		if record.kind == .Struct_Type {
			if add_error := retained_struct_add_field(field_input, current, members, value_type, report); add_error != .None {
				return {}, true, add_error
			}
		} else {
			variant, variant_error := syntax.node(record.input.tree, current)
			if variant_error != .None {return {}, true, .Invalid_Value}
			add_error := retained_union_add(data.artifact, members, value_type, variant.span)
			if add_error == .Invalid_Value || add_error == .Invalid_Type || add_error == .Dangling_Reference {
				return {}, true, retained_uncovered_node(field_input, report)
			}
			if add_error != .None {return {}, true, add_error}
		}
		current, field_error = syntax.next_sibling(record.input.tree, current)
		if field_error != .None {return {}, true, .Invalid_Value}
	}
	base: Type_ID
	base_error: Error
	if record.kind == .Struct_Type {
		base, base_error = retained_struct_finish(field_input, record.input.node, members, false, false, false, false, 0, report)
	} else {
		base, base_error = retained_union_type(data.artifact, members, .Tagged, 0, input.description)
		if base_error == .Invalid_Value || base_error == .Invalid_Kind || base_error == .Invalid_Type ||
		   base_error == .Dangling_Reference || base_error == .Overflow {
			return {}, true, retained_uncovered_node(record.input, report)
		}
	}
	if base_error != .None {return {}, true, base_error}
	_, _, extent_error := type_extent(data.artifact, base, input.description)
	if extent_error != .None {return {}, true, retained_uncovered_node(record.input, report)}
	if complete_error := retained_generic_instance_complete(data.artifact, instance, base); complete_error != .None {
		return {}, true, complete_error
	}
	completed = true
	call_node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return {}, true, .Invalid_Value}
	if dependency_error := retained_reference_dependency(input, record.owner, callee_node.span); dependency_error != .None {
		return {}, true, dependency_error
	}
	return {mode = .Type, type = instance, provenance = {input.node, call_node.span}}, true, .None
}
