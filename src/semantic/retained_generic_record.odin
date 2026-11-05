package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Generic_Record :: struct {
	input: Retained_Check_Input,
	owner: Symbol_ID,
	kind: syntax.Kind,
	fields: syntax.Node_ID,
	constraint: syntax.Node_ID,
	tags: syntax.Node_ID,
	parameters: [dynamic]Retained_Generic_Record_Parameter,
}

@(private="package", require_results)
retained_generic_record_declaration :: proc(input: Retained_Check_Input, symbol: Symbol_ID, report: ^Uncovered_Report) -> (Retained_Generic_Record, bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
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
	shaped_root, _, root_shape_error := retained_decl_type_shape(file.tree, root)
	if root_shape_error != .None {return {}, false, root_shape_error}
	root = shaped_root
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
	if entry.declaring_scope != entry.file_scope || entry.collected.value_index != 0 {
		return {}, true, retained_uncovered_node(declaration_input, report)
	}
	if declaration.parent != 1 {
		parent, parent_error := syntax.node(file.tree, declaration.parent)
		if parent_error != .None {return {}, true, .Invalid_Value}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, true, artifact_error}
		if parent.kind != .Attributed_Declaration || parent.parent != 1 && !entry.conditional_selected ||
		   input.runtime_scope == 0 || u64(file.scope) > u64(len(artifact.scopes)) ||
		   artifact.scopes[int(file.scope) - 1].parent != input.runtime_scope {
			return {}, true, retained_uncovered_node(declaration_input, report)
		}
		view, view_error := source.view(file.snapshot)
		if view_error != .None {return {}, true, .Invalid_Value}
		only_builtin := false
		builtin, attribute_error := retained_runtime_builtin_attribute(file.tree, entry.collected.declaration, view.text, file.text_reader, &only_builtin)
		if attribute_error == .Uncovered_Construct {return {}, true, retained_uncovered_node(declaration_input, report)}
		if attribute_error != .None {return {}, true, attribute_error}
		if !builtin || !only_builtin {return {}, true, retained_uncovered_node(declaration_input, report)}
	}
	if entry.state != .Resolving && entry.state != .Resolved {return {}, true, retained_uncovered_node(declaration_input, report)}
	type_node := syntax.Node_ID(0)
	value, value_error := retained_declaration_value_node(declaration_input, entry.collected, &type_node, report)
	if value_error != .None {return {}, true, value_error}
	inner, _, shape_error := retained_decl_type_shape(file.tree, value)
	if shape_error != .None {return {}, true, shape_error}
	if inner != root || type_node != 0 {return {}, true, retained_uncovered_node(declaration_input, report)}
	fields, fields_error := syntax.next_sibling(file.tree, parameters)
	if fields_error != .None || fields == 0 {return {}, true, .Invalid_Value}
	fields_node, fields_node_error := syntax.node(file.tree, fields)
	if fields_node_error != .None {return {}, true, .Invalid_Value}
	tags := syntax.Node_ID(0)
	if fields_node.kind == .Aggregate_Tag_List {
		if root_node.kind != .Struct_Type {return {}, true, retained_uncovered_node(declaration_input, report)}
		tags = fields
		fields, fields_error = syntax.next_sibling(file.tree, fields)
		if fields_error != .None || fields == 0 {return {}, true, .Invalid_Value}
		fields_node, fields_node_error = syntax.node(file.tree, fields)
		if fields_node_error != .None {return {}, true, .Invalid_Value}
	}
	constraint := syntax.Node_ID(0)
	if fields_node.kind == .Where_Clause {
		constraint = fields
		fields, fields_error = syntax.next_sibling(file.tree, fields)
		if fields_error != .None || fields == 0 {return {}, true, .Invalid_Value}
		fields_node, fields_node_error = syntax.node(file.tree, fields)
	}
	after_fields, after_fields_error := syntax.next_sibling(file.tree, fields)
	if fields_node_error != .None || after_fields_error != .None {return {}, true, .Invalid_Value}
	if fields_node.kind != .Field_List || after_fields != 0 {
		return {}, true, retained_uncovered_node(declaration_input, report)
	}
	bindings, bindings_error := retained_generic_record_parameters(declaration_input, parameters, report)
	if bindings_error != .None {return {}, true, bindings_error}
	if tags != 0 {
		scope, scope_error := artifact_scope(data.artifact, declaration_input.scope, .Block)
		if scope_error != .None {delete(bindings); return {}, true, scope_error}
		for parameter in bindings {
			parameter_kind := Symbol_Kind.Type_Name if parameter.type == 0 else Symbol_Kind.Constant
			_, symbol_error := artifact_symbol(data.artifact, parameter.name, scope, parameter_kind, parameter.type, false, parameter.span)
			if symbol_error != .None {delete(bindings); return {}, true, symbol_error}
		}
		tag_input := declaration_input
		tag_input.scope = scope
		_, _, _, _, _, tag_error := retained_struct_tags(tag_input, tags, report)
		if tag_error != .None {delete(bindings); return {}, true, tag_error}
	}
	return {declaration_input, symbol, root_node.kind, fields, constraint, tags, bindings}, true, .None
}

@(private="package", require_results)
retained_generic_record_call :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, callee: Retained_Operand, callee_id, args_id: syntax.Node_ID) -> (Retained_Operand, bool, Error) {
	if callee.mode != .Generic_Record || callee.generic_record_owner == 0 {return {}, false, .None}
	record, recognized, error := retained_generic_record_declaration(input, callee.generic_record_owner, report)
	if error != .None || !recognized {return {}, recognized, error}
	defer delete(record.parameters)
	arity, handled, arity_error := retained_generic_record_arity(input, report, args_id, len(record.parameters))
	if arity_error != .None || handled {return arity, true, arity_error}
	argument, argument_error := syntax.first_child(input.tree, args_id)
	if argument_error != .None {return {}, true, .Invalid_Value}
	field, field_error := syntax.first_child(record.input.tree, record.fields)
	if field_error != .None {return {}, true, .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	callee_node, callee_error := syntax.node(input.tree, callee_id)
	if callee_error != .None {return {}, true, .Invalid_Value}
	args := make([]Retained_Operand, len(record.parameters), input.scratch)
	if args == nil {return {}, true, .Allocation_Failed}
	defer delete(args, input.scratch)
	for parameter, i in record.parameters {
		if argument == 0 {return {}, true, retained_uncovered_node(input, report)}
		argument_input := input
		argument_input.node, argument_input.expected_type = argument, parameter.type
		args[i], error = check_retained_expression(argument_input, report)
		if error != .None {return {}, true, error}
		argument, argument_error = syntax.next_sibling(input.tree, argument)
		if argument_error != .None {return {}, true, .Invalid_Value}
	}
	if argument != 0 {return {}, true, retained_uncovered_node(input, report)}
	argument, argument_error = syntax.first_child(input.tree, args_id)
	if argument_error != .None {return {}, true, .Invalid_Value}
	invalid_arguments := false
	for parameter, i in record.parameters {
		argument_input := input
		argument_input.node, argument_input.expected_type = argument, parameter.type
		operand := args[i]
		if operand.mode == .Invalid {
			invalid_arguments = true
			argument, argument_error = syntax.next_sibling(input.tree, argument)
			if argument_error != .None {return {}, true, .Invalid_Value}
			continue
		}
		if parameter.type == 0 {
			if operand.mode != .Type {
				if operand.mode != .Constant && operand.mode != .Value && operand.mode != .Variable {
					return {}, true, retained_uncovered_node(argument_input, report)
				}
				invalid_arguments = true
				argument, argument_error = syntax.next_sibling(input.tree, argument)
				if argument_error != .None {return {}, true, .Invalid_Value}
				continue
			}
			argument_type := operand.type
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, true, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, argument_type, &path, 0) {
				return {}, true, retained_uncovered_node(argument_input, report)
			}
			_, obligations_known := retained_generic_self_cycle(argument_input, artifact, argument_type, 0, &path, 0, false)
			if !obligations_known {return {}, true, retained_uncovered_node(argument_input, report)}
			args[i] = {mode = .Type, type = argument_type}
		} else {
			if operand.mode == .Type {
				artifact, artifact_error := artifact_data(data.artifact)
				if artifact_error != .None {return {}, true, artifact_error}
				path: [65]Type_ID
				if !retained_type_proven(artifact, operand.type, &path, 0) {
					return {}, true, retained_uncovered_node(argument_input, report)
				}
				_, obligations_known := retained_generic_self_cycle(argument_input, artifact, operand.type, 0, &path, 0, false)
				if !obligations_known {return {}, true, retained_uncovered_node(argument_input, report)}
				args[i] = operand
				invalid_arguments = true
				argument, argument_error = syntax.next_sibling(input.tree, argument)
				if argument_error != .None {return {}, true, .Invalid_Value}
				continue
			}
			if (operand.mode == .Value || operand.mode == .Variable) && operand.type != 0 {
				assignable, assignment_error := retained_is_assignable_to(argument_input, operand, parameter.type, false)
				if assignment_error == .Invalid_Kind {return {}, true, retained_uncovered_node(argument_input, report)}
				if assignment_error != .None {return {}, true, assignment_error}
				if !assignable {return {}, true, retained_uncovered_node(argument_input, report)}
				invalid_arguments = true
				argument, argument_error = syntax.next_sibling(input.tree, argument)
				if argument_error != .None {return {}, true, .Invalid_Value}
				continue
			}
			if operand.mode != .Constant || operand.type == 0 || operand.exact == 0 {
				return {}, true, retained_uncovered_node(argument_input, report)
			}
			converted, convert_error := retained_convert_to_typed(argument_input, operand, parameter.type)
			if convert_error == .Invalid_Kind || convert_error == .Invalid_Value ||
			   convert_error == .Overflow || convert_error == .Truncates {
				return {}, true, retained_uncovered_node(argument_input, report)
			}
			if convert_error != .None {return {}, true, convert_error}
			class, class_error := retained_value_class(data.artifact, parameter.type)
			if class_error != .None {return {}, true, class_error}
			if class == .Float {
				exact, exact_error := retained_generic_float_conversion_exact(argument_input, operand, converted)
				if exact_error != .None {return {}, true, exact_error}
				if !exact {return {}, true, retained_uncovered_node(argument_input, report)}
			}
			assignable, assignment_error := retained_is_assignable_to(argument_input, converted, parameter.type, false)
			if assignment_error != .None {return {}, true, assignment_error}
			same, same_error := types_equal(data.artifact, converted.type, parameter.type)
			if same_error != .None {return {}, true, same_error}
			if !assignable || !same {return {}, true, retained_uncovered_node(argument_input, report)}
			converted.type = parameter.type
			args[i] = converted
		}
		argument, argument_error = syntax.next_sibling(input.tree, argument)
		if argument_error != .None {return {}, true, .Invalid_Value}
	}
	if argument != 0 {return {}, true, retained_uncovered_node(input, report)}
	if invalid_arguments {
		argument, argument_error = syntax.first_child(input.tree, args_id)
		if argument_error != .None {return {}, true, .Invalid_Value}
		for parameter, i in record.parameters {
			if parameter.type != 0 && args[i].mode == .Type {
				if finding_error := retained_generic_record_value_type_argument_error(input, argument, args[i].type, report); finding_error != .None {
					return {}, true, finding_error
				}
			} else if parameter.type == 0 && (args[i].mode == .Constant || args[i].mode == .Value || args[i].mode == .Variable) {
				finding_error := retained_generic_record_value_argument_error(input, argument, parameter.name, report)
				if finding_error == .Uncovered_Construct {
					argument_input := input
					argument_input.node = argument
					finding_error = retained_generic_record_type_argument_error(argument_input, parameter.name, report)
				}
				if finding_error != .None {
					return {}, true, finding_error
				}
			} else if parameter.type != 0 && (args[i].mode == .Value || args[i].mode == .Variable) {
				argument_input := input
				argument_input.node = argument
				if finding_error := retained_generic_record_constant_error(argument_input, report); finding_error != .None {
					return {}, true, finding_error
				}
			}
			argument, argument_error = syntax.next_sibling(input.tree, argument)
			if argument_error != .None {return {}, true, .Invalid_Value}
		}
		call_node, node_error := syntax.node(input.tree, input.node)
		if node_error != .None {return {}, true, .Invalid_Value}
		return {mode = .Invalid, provenance = {input.node, call_node.span}}, true, .None
	}
	instance, created, reserve_error := retained_generic_instance_reserve(input.checker, record.owner, args[:], input.scratch)
	if reserve_error != .None {return {}, true, reserve_error}
	if names_error := retained_generic_instance_names(input.checker, instance, record.parameters[:]); names_error != .None {
		if created { _ = retained_generic_instance_suspend(data.artifact, instance) }
		return {}, true, names_error
	}
	if !created {
		state, state_error := retained_generic_instance_state(data.artifact, instance)
		if state_error != .None {return {}, true, state_error}
		if state == .Resolving {
			call_node, node_error := syntax.node(input.tree, input.node)
			if node_error != .None {return {}, true, .Invalid_Value}
			if dependency_error := retained_reference_dependency(input, record.owner, callee_node.span); dependency_error != .None {
				return {}, true, dependency_error
			}
			return {mode = .Type, type = instance, provenance = {input.node, call_node.span}}, true, .None
		}
		if state == .Where_Rejected {
			if input.diagnostics == nil {return {}, true, retained_uncovered_node(input, report)}
			call_node, node_error := syntax.node(input.tree, input.node)
			if node_error != .None {return {}, true, .Invalid_Value}
			return {mode = .Invalid, provenance = {input.node, call_node.span}}, true, .None
		}
		if state == .Incomplete {
			if resume_error := retained_generic_instance_resume(data.artifact, instance); resume_error != .None {
				return {}, true, resume_error
			}
		} else {
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, true, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, instance, &path, 0) {return {}, true, retained_uncovered_node(input, report)}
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
	for parameter, i in record.parameters {
		if bind_error := retained_generic_bind(input.checker, bindings, parameter.name, args[i], parameter.span); bind_error != .None {
			return {}, true, bind_error
		}
	}
	packed, raw_union, all_or_none, simple := false, false, false, false
	alignment: u64
	if record.tags != 0 {
		tag_input := record.input
		tag_input.scope = bindings
		before := 0
		if input.diagnostics != nil {before = input.diagnostics.message_count}
		tag_error: Error
		packed, raw_union, all_or_none, simple, alignment, tag_error = retained_struct_tags(tag_input, record.tags, report)
		if tag_error != .None {return {}, true, tag_error}
		if input.diagnostics != nil && input.diagnostics.message_count != before {
			call_node, node_error := syntax.node(input.tree, input.node)
			if node_error != .None {return {}, true, .Invalid_Value}
			return {mode = .Invalid, provenance = {input.node, call_node.span}}, true, .None
		}
	}
	if record.constraint != 0 {
		where_input := record.input
		where_input.scope = bindings
		valid, where_error := retained_generic_record_where(where_input, record.constraint, report, record.parameters[:], args[:])
		if where_error != .None {return {}, true, where_error}
		if !valid {
			call_node, node_error := syntax.node(input.tree, input.node)
			if node_error != .None {return {}, true, .Invalid_Value}
			if state_error := retained_generic_instance_transition(data.artifact, instance, .Resolving, .Where_Rejected); state_error != .None {
				return {}, true, state_error
			}
			completed = true
			return {mode = .Invalid, provenance = {input.node, call_node.span}}, true, .None
		}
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
		base, base_error = retained_struct_finish(field_input, record.input.node, members, packed, raw_union, all_or_none, simple, alignment, report)
	} else {
		base, base_error = retained_union_type(data.artifact, members, .Tagged, 0, input.description)
		if base_error == .Invalid_Value || base_error == .Invalid_Kind || base_error == .Invalid_Type ||
		   base_error == .Dangling_Reference || base_error == .Overflow {
			return {}, true, retained_uncovered_node(record.input, report)
		}
	}
	if base_error != .None {return {}, true, base_error}
	_, _, extent_error := type_extent(data.artifact, base, input.description)
	if extent_error != .None {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, true, artifact_error}
		path: [65]Type_ID
		cycle, known := retained_generic_self_cycle(record.input, artifact, base, instance, &path, 0)
		if !cycle || !known {return {}, true, retained_uncovered_node(record.input, report)}
		if cycle_error := retained_generic_cycle_error(record.input, report, record.owner, record.parameters[:], args[:]); cycle_error != .None {
			return {}, true, cycle_error
		}
		call_node, node_error := syntax.node(input.tree, input.node)
		if node_error != .None {return {}, true, .Invalid_Value}
		return {mode = .Invalid, provenance = {input.node, call_node.span}}, true, .None
	}
	if complete_error := retained_generic_instance_complete(data.artifact, instance, base); complete_error != .None {
		return {}, true, complete_error
	}
	completed = true
	if _, name_error := retained_typeid_bind_generic_record(record, instance, args[:]); name_error != .None {
		return {}, true, name_error
	}
	call_node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return {}, true, .Invalid_Value}
	if dependency_error := retained_reference_dependency(input, record.owner, callee_node.span); dependency_error != .None {
		return {}, true, dependency_error
	}
	return {mode = .Type, type = instance, provenance = {input.node, call_node.span}}, true, .None
}
