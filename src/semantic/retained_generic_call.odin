package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Generic_Call :: struct {
	declaration: Retained_Check_Input,
	owner: Symbol_ID,
	signature: Type_ID,
	where_clause: syntax.Node_ID,
	caller_span: source.Span,
	binding_storage: []Retained_Polymorphic_Syntax_Binding,
	bindings: []Retained_Polymorphic_Syntax_Binding,
	values: []Retained_Polymorphic_Binding,
}

@(private="package", require_results)
retained_generic_call_polymorphic_count :: proc(input: Retained_Check_Input, root: syntax.Node_ID) -> (int, Error) {
	pending := make([dynamic]syntax.Node_ID, 0, 0, input.scratch)
	defer delete(pending)
	if append(&pending, root) != 1 {return 0, .Allocation_Failed}
	count := 0
	for len(pending) > 0 {
		current := pop(&pending)
		node, error := syntax.node(input.tree, current)
		if error != .None {return 0, .Invalid_Value}
		if node.kind == .Polymorphic_Type || node.kind == .Polymorphic_Name {
			count += 1
		}
		child, child_error := syntax.first_child(input.tree, current)
		if child_error != .None {return 0, .Invalid_Value}
		for child != 0 {
			if append(&pending, child) != 1 {return 0, .Allocation_Failed}
			child, child_error = syntax.next_sibling(input.tree, child)
			if child_error != .None {return 0, .Invalid_Value}
		}
	}
	return count, .None
}

@(private="package", require_results)
retained_generic_scoped_argument_type :: proc(input: Retained_Check_Input, argument: syntax.Node_ID) -> (Type_ID, Retained_Untyped_Kind, Error) {
	checkpoint := retained_generic_checkpoint(input.checker)
	defer retained_generic_rollback(input.checker, checkpoint)
	trial := input
	trial.diagnostics, trial.file_reader, trial.retention_owner, trial.expected_type = nil, {}, 0, 0
	report: Uncovered_Report
	value, error := retained_generic_trial_operand(trial, argument, &report)
	if error != .None {return 0, .Invalid, error}
	if value.mode != .Value && value.mode != .Variable && value.mode != .Constant {
		return 0, .Invalid, .Uncovered_Construct
	}
	if value.type != 0 && u64(value.type) <= u64(checkpoint.types) {return value.type, .Invalid, .None}
	artifact := (^Retained_Checker_Data)(input.checker).artifact
	basic, basic_error := retained_basic_info(artifact, value.type)
	if basic_error != .None || basic.untyped == .Invalid {return 0, .Invalid, .Uncovered_Construct}
	return 0, basic.untyped, .None
}

@(private="package", require_results)
retained_generic_call_argument_type :: proc(input: Retained_Check_Input, argument: syntax.Node_ID, arguments: []Retained_Group_Argument = nil) -> (Type_ID, Error) {
	if arguments != nil {
		value, found := retained_group_argument(arguments, argument)
		if !found || value.mode != .Value && value.mode != .Variable && value.mode != .Constant {
			return 0, .Uncovered_Construct
		}
		return value.type, .None
	}
	original := (^Retained_Checker_Data)(input.checker)
	type, untyped, scoped_error := retained_generic_scoped_argument_type(input, argument)
	if scoped_error == .None {
		if type != 0 {return type, .None}
		return retained_untyped_basic(original.artifact, untyped)
	}
	if scoped_error != .Uncovered_Construct {return 0, scoped_error}
	fork, fork_error := fork_artifact(original.artifact, input.scratch)
	if fork_error != .None {return 0, fork_error}
	defer destroy_artifact(&fork)
	checker, checker_error := retained_generic_trial_checker(input.checker, fork, input.scratch)
	if checker_error != .None {return 0, checker_error}
	defer destroy_retained_checker(&checker)
	trial := input
	trial.checker, trial.diagnostics, trial.expected_type = checker, nil, 0
	trial.file_reader = {}
	report: Uncovered_Report
	value: Retained_Operand
	error: Error
	if trial.lexical_body == nil && trial.control_flow == nil {
		trial.node = argument
		value, error = check_retained_expression(trial, &report)
	} else {
		value, error = retained_generic_trial_operand(trial, argument, &report)
	}
	if error != .None {return 0, error}
	if value.mode != .Value && value.mode != .Variable && value.mode != .Constant {return 0, .Uncovered_Construct}
	original_data, original_error := artifact_data(original.artifact)
	if original_error != .None {return 0, original_error}
	if value.type != 0 && u64(value.type) <= u64(len(original_data.types)) {return value.type, .None}
	basic, basic_error := retained_basic_info(fork, value.type)
	if basic_error != .None || basic.untyped == .Invalid {return 0, .Uncovered_Construct}
	return retained_untyped_basic(original.artifact, basic.untyped)
}

@(private="package", require_results)
retained_generic_call_named_argument :: proc(input: Retained_Check_Input, first: syntax.Node_ID, name: string) -> (syntax.Node_ID, Error) {
	found := syntax.Node_ID(0)
	for argument := first; argument != 0; {
		node, node_error := syntax.node(input.tree, argument)
		if node_error != .None {return 0, .Invalid_Value}
		if node.kind == .Named_Argument {
			actual, value, value_error := retained_named_call_argument(input, argument)
			if value_error != .None {return 0, value_error}
			if actual == name {
				if found != 0 {return 0, .Uncovered_Construct}
				found = value
			}
		}
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return 0, .Invalid_Value}
		argument = next
	}
	return found, .None
}

@(private="package", require_results)
retained_generic_call_positional_argument :: proc(input: Retained_Check_Input, first: syntax.Node_ID, index: int) -> (syntax.Node_ID, Error) {
	remaining := index
	for argument := first; argument != 0; {
		node, node_error := syntax.node(input.tree, argument)
		if node_error != .None {return 0, .Invalid_Value}
		if node.kind != .Named_Argument {
			if remaining == 0 {return argument, .None}
			remaining -= 1
		}
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return 0, .Invalid_Value}
		argument = next
	}
	return 0, .Uncovered_Construct
}

@(private="package", require_results)
retained_generic_call_prepare :: proc(input: Retained_Check_Input, callee_id, args_id: syntax.Node_ID, report: ^Uncovered_Report, instance: ^Retained_Generic_Call, forced_owner := Symbol_ID(0), scoped_trial := false, no_match: ^bool = nil, arguments: []Retained_Group_Argument = nil) -> (Retained_Operand, bool, Error) {
	callee, node, shape_error := retained_builtin_unparen(input.tree, callee_id)
	if shape_error != .None {return {}, false, shape_error}
	if node.kind != .Identifier_Expression {return {}, false, .None}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || node.span.file != view.file || node.span.end < node.span.start ||
	   node.span.end > u64(len(view.text)) {return {}, false, .Invalid_Value}
	lookup := input
	lookup.node = callee
	name := view.text[int(node.span.start):int(node.span.end)]
	owner := forced_owner
	if owner == 0 {
		lookup_error: Error
		owner, lookup_error = retained_lookup_checked(lookup, name, report)
		if lookup_error == .Unresolved {return {}, false, .None}
		if lookup_error != .None {return {}, false, lookup_error}
	}
	data := (^Retained_Checker_Data)(input.checker)
	kind, kind_error := symbol_kind(data.artifact, owner)
	if kind_error != .None {return {}, false, kind_error}
	if kind != .Procedure {return {}, false, .None}
	_, resolved_error := retained_resolved_entity(input.checker, owner)
	if resolved_error == .None {return {}, false, .None}
	if resolved_error != .Unresolved {return {}, false, resolved_error}
	entry, found, entry_error := retained_generic_declaration(data, owner)
	if entry_error != .None {return {}, false, entry_error}
	if !found || entry.variable || entry.declaring_scope != entry.file_scope {return {}, false, .None}
	file_index := -1
	for file, index in input.declaration_files {
		if file.file != entry.collected.file {continue}
		if file_index >= 0 {return {}, false, .Invalid_Value}
		file_index = index
	}
	if file_index < 0 {return {}, false, .None}
	definition, definition_error := retained_declaration_input(input, entry, input.declaration_files[file_index], report)
	if definition_error != .None {return {}, false, definition_error}
	definition.control_flow, definition.lexical_body, definition.enclosing_procedure = nil, nil, 0
	definition.conditional_call_tree, definition.conditional_call_root = nil, 0
	type_node := syntax.Node_ID(0)
	expression, expression_error := retained_declaration_value_node(definition, entry.collected, &type_node, report)
	if expression_error != .None {return {}, false, expression_error}
	is_procedure, procedure_error := retained_expression_is_procedure(definition.tree, expression)
	if procedure_error != .None {return {}, false, procedure_error}
	if type_node != 0 || !is_procedure {return {}, false, .None}
	expression, _, expression_error = retained_procedure_value(definition, expression, report)
	if expression_error != .None {return {}, false, expression_error}
	expression_node, expression_node_error := syntax.node(definition.tree, expression)
	if expression_node_error != .None {return {}, false, .Invalid_Value}
	signature, signature_error := syntax.first_child(definition.tree, expression)
	if signature_error != .None || signature == 0 {return {}, false, .Invalid_Value}
	operator, operator_error := syntax.first_child(definition.tree, signature)
	if operator_error != .None || operator == 0 {return {}, false, .Invalid_Value}
	parameters, parameters_error := syntax.next_sibling(definition.tree, operator)
	if parameters_error != .None || parameters == 0 {return {}, false, .Invalid_Value}
	parameters_node, parameters_node_error := syntax.node(definition.tree, parameters)
	if parameters_node_error != .None {return {}, false, .Invalid_Value}
	if parameters_node.kind == .Calling_Convention {
		parameters, parameters_error = syntax.next_sibling(definition.tree, parameters)
		if parameters_error != .None || parameters == 0 {return {}, false, .Invalid_Value}
		parameters_node, parameters_node_error = syntax.node(definition.tree, parameters)
		if parameters_node_error != .None {return {}, false, .Invalid_Value}
	}
	if parameters_node.kind != .Parameter_List {return {}, false, .None}
	capacity, capacity_error := retained_generic_call_polymorphic_count(definition, parameters)
	if capacity_error != .None {return {}, false, capacity_error}
	if capacity == 0 {return {}, false, .None}
	bindings := make([]Retained_Polymorphic_Syntax_Binding, capacity, input.scratch)
	if bindings == nil {return {}, true, .Allocation_Failed}
	instance.binding_storage = bindings
	count := 0
	argument, argument_error := syntax.first_child(input.tree, args_id)
	if argument_error != .None {return {}, true, .Invalid_Value}
	first_argument := argument
	first_named := syntax.Node_ID(0)
	named, ordered, argument_count, positional_count := false, true, 0, 0
	for current := argument; current != 0; {
		current_node, current_error := syntax.node(input.tree, current)
		if current_error != .None {return {}, true, .Invalid_Value}
		if current_node.kind == .Named_Argument {
			if !named {first_named = current}
			named = true
		} else {
			if named {ordered = false}
			positional_count += 1
		}
		argument_count += 1
		current, current_error = syntax.next_sibling(input.tree, current)
		if current_error != .None {return {}, true, .Invalid_Value}
	}
	parameter_count, omitted_defaults, variadic_adjustment := 0, 0, 0
	part, part_error := syntax.first_child(definition.tree, parameters)
	if part_error != .None {return {}, true, .Invalid_Value}
	for part != 0 {
		info, info_error := retained_proc_part_type(definition, part, false, report)
		if info_error != .None {return {}, true, info_error}
		if info.type_node == 0 {
			uncovered := definition
			uncovered.node = part
			return {}, true, retained_uncovered_node(uncovered, report)
		}
		if info.no_alias || info.no_broadcast {
			uncovered := definition
			uncovered.node = part
			return {}, true, retained_uncovered_node(uncovered, report)
		}
		if info.c_vararg || info.using_param {
			return {}, true, .Uncovered_Construct
		}
		if info.variadic {
			after, after_error := syntax.next_sibling(definition.tree, part)
			if after_error != .None {return {}, true, .Invalid_Value}
			if after != 0 || !ordered {return {}, true, .Uncovered_Construct}
		}
		first, first_error := syntax.first_child(definition.tree, part)
		if first_error != .None || first == 0 {return {}, true, .Invalid_Value}
		first_node, first_node_error := syntax.node(definition.tree, first)
		if first_node_error != .None {return {}, true, .Invalid_Value}
		if first_node.kind == .Parameter_Prefix_List {
			first, first_error = syntax.next_sibling(definition.tree, first)
			if first_error != .None || first == 0 {return {}, true, .Invalid_Value}
			first_node, first_node_error = syntax.node(definition.tree, first)
			if first_node_error != .None {return {}, true, .Invalid_Value}
		}
		names := 1
		name := syntax.Node_ID(0)
		if first_node.kind == .Name_List {
			names = 0
			first_name, name_error := syntax.first_child(definition.tree, first)
			if name_error != .None {return {}, true, .Invalid_Value}
			name = first_name
			for current := name; current != 0; {
				name_node, name_node_error := syntax.node(definition.tree, current)
				if name_node_error != .None {return {}, true, .Invalid_Value}
				if name_node.kind != .Name && name_node.kind != .Polymorphic_Name {
					return {}, true, .Uncovered_Construct
				}
				names += 1
				current, name_error = syntax.next_sibling(definition.tree, current)
				if name_error != .None {return {}, true, .Invalid_Value}
			}
		}
		polymorphic, polymorphic_error := retained_generic_call_polymorphic_count(definition, info.type_node)
		if polymorphic_error != .None {return {}, true, polymorphic_error}
		if info.any_int {
			valid, valid_error := retained_generic_concrete_any_int(definition, info.type_node, bindings[:count])
			if valid_error != .None {return {}, true, valid_error}
			if !valid {return {}, true, .Uncovered_Construct}
		}
		for _ in 0..<names {
			value_parameter := false
			value_name := ""
			value_span: source.Span
			if name != 0 {
				name_node, name_error := syntax.node(definition.tree, name)
				if name_error != .None {return {}, true, .Invalid_Value}
				if name_node.kind == .Polymorphic_Name {
					if names != 1 || info.variadic || info.default_node != 0 {return {}, true, .Uncovered_Construct}
					value_parameter = true
					value_name, value_span, definition_error = retained_polymorphic_name(definition, name)
					if definition_error != .None {return {}, true, definition_error}
				}
			}
			if info.variadic && polymorphic == 0 && !named {
				if names != 1 || value_parameter {return {}, true, .Uncovered_Construct}
				actual_count := 0
				for argument != 0 {
					actual_count += 1
					argument, argument_error = syntax.next_sibling(input.tree, argument)
					if argument_error != .None {return {}, true, .Invalid_Value}
				}
				variadic_adjustment = actual_count - 1
				parameter_count += 1
				continue
			}
			if !named && argument == 0 && info.default_node != 0 && polymorphic == 0 && names == 1 {
				parameter_count += 1
				omitted_defaults += 1
				continue
			}
			actual_argument := argument
			if parameter_count >= positional_count {
				if name == 0 {return {}, true, .Uncovered_Construct}
				name_node, name_error := syntax.node(definition.tree, name)
				definition_view, definition_view_error := source.view(definition.snapshot)
				if name_error != .None || definition_view_error != .None ||
				   name_node.span.file != definition_view.file || name_node.span.end < name_node.span.start ||
				   name_node.span.end > u64(len(definition_view.text)) {return {}, true, .Invalid_Value}
				actual_name := definition_view.text[int(name_node.span.start):int(name_node.span.end)]
				if value_parameter {actual_name = value_name}
				matched_argument, match_error := retained_generic_call_named_argument(input, first_named, actual_name)
				if match_error != .None {return {}, true, match_error}
				if matched_argument == 0 {
					if info.default_node == 0 || polymorphic != 0 || names != 1 || value_parameter {
						return {}, true, .Uncovered_Construct
					}
					parameter_count += 1
					omitted_defaults += 1
					continue
				}
				actual_argument = matched_argument
			} else if named {
				matched_argument, match_error := retained_generic_call_positional_argument(input, first_argument, parameter_count)
				if match_error != .None {return {}, true, match_error}
				actual_argument = matched_argument
			} else if argument == 0 {
				return {}, true, .Uncovered_Construct
			}
			if info.variadic {
				if names != 1 {return {}, true, .Uncovered_Construct}
				if parameter_count < positional_count {
					actual_node, actual_node_error := syntax.node(input.tree, actual_argument)
					if actual_node_error != .None {return {}, true, .Invalid_Value}
					if actual_node.kind != .Spread_Argument {return {}, true, .Uncovered_Construct}
					spread_value, spread_error := retained_spread_call_argument(input, actual_argument)
					if spread_error != .None {return {}, true, spread_error}
					actual_argument = spread_value
				}
			}
			if polymorphic != 0 {
				actual: Type_ID
				actual_error: Error
				if scoped_trial {
					value, value_error := retained_generic_trial_operand(input, actual_argument, report, arguments)
					actual, actual_error = value.type, value_error
					if actual_error == .None && value.mode != .Value && value.mode != .Variable && value.mode != .Constant {
						return {}, true, .Uncovered_Construct
					}
				} else {
					actual, actual_error = retained_generic_call_argument_type(input, actual_argument, arguments)
				}
				if actual_error != .None {return {}, true, actual_error}
				if info.variadic {
					base, base_error := type_identity(data.artifact, actual)
					if base_error != .None {return {}, true, base_error}
					slice, slice_error := type_info(data.artifact, base)
					if slice_error != .None {return {}, true, slice_error}
					if slice.kind != .Slice {return {}, true, .Uncovered_Construct}
					actual = slice.elem_a
				}
				matched, match_error := retained_deduce_polymorphic_syntax(definition, info.type_node, actual, bindings, &count, report)
				if match_error != .None {return {}, true, match_error}
				if !matched {
					if scoped_trial && no_match != nil {
						no_match^ = true
						return {}, true, .None
					}
					next_part, next_part_error := syntax.next_sibling(definition.tree, part)
					next_argument, next_argument_error := syntax.next_sibling(input.tree, actual_argument)
					if next_part_error != .None || next_argument_error != .None {return {}, true, .Invalid_Value}
					if forced_owner == 0 && !named && parameter_count == 1 && argument_count == 2 &&
					   next_part == 0 && next_argument == 0 {
						handled, mismatch_error := retained_generic_value_array_mismatch(input, definition, info.type_node, actual, actual_argument, first_argument, bindings[:count], owner, node.span, report)
						if mismatch_error != .None {return {}, true, mismatch_error}
						if handled {
							call_node, call_node_error := syntax.node(input.tree, input.node)
							if call_node_error != .None {return {}, true, .Invalid_Value}
							return {mode = .Invalid, provenance = {input.node, call_node.span}}, true, .None
						}
					}
					return {}, true, .Uncovered_Construct
				}
			}
			if value_parameter {
				destination, destination_error := retained_generic_value_type(definition, info.type_node, bindings[:count], report)
				if destination_error != .None {return {}, true, destination_error}
				basic, basic_error := retained_underlying_basic(data.artifact, destination)
				if basic_error != .None && basic_error != .Invalid_Kind {return {}, true, basic_error}
				binding := Retained_Polymorphic_Syntax_Binding{name = value_name, span = value_span}
				if basic_error == .None && basic.typed == .Typeid {
					type, value_error := retained_generic_type_argument(input, actual_argument)
					if value_error != .None {return {}, true, value_error}
					binding.kind, binding.type = .Type, type
				} else {
					value, value_error := retained_generic_value_argument(input, actual_argument, destination)
					if value_error == .Uncovered_Construct && forced_owner == 0 {
						next_part, next_part_error := syntax.next_sibling(definition.tree, part)
						if next_part_error != .None {return {}, true, .Invalid_Value}
						single := parameter_count == 0 && argument_count == 1 && next_part == 0
						handled, diagnostic_error := retained_generic_nonconstant_value(input, actual_argument, destination, owner, node.span, report, single)
						if diagnostic_error != .None {return {}, true, diagnostic_error}
						if handled {
							call_node, call_node_error := syntax.node(input.tree, input.node)
							if call_node_error != .None {return {}, true, .Invalid_Value}
							return {mode = .Invalid, provenance = {input.node, call_node.span}}, true, .None
						}
						if single {
							handled, diagnostic_error = retained_generic_value_mismatch(input, actual_argument, destination, owner, node.span, report)
							if diagnostic_error != .None {return {}, true, diagnostic_error}
							if handled {
								call_node, call_node_error := syntax.node(input.tree, input.node)
								if call_node_error != .None {return {}, true, .Invalid_Value}
								return {mode = .Invalid, provenance = {input.node, call_node.span}}, true, .None
							}
						}
					}
					if value_error != .None {return {}, true, value_error}
					binding.kind, binding.value = .Value, value
				}
				added, add_error := retained_generic_syntax_binding(definition, bindings, &count, binding)
				if add_error != .None {return {}, true, add_error}
				if !added {return {}, true, .Uncovered_Construct}
			}
			parameter_count += 1
			if name != 0 {
				name, argument_error = syntax.next_sibling(definition.tree, name)
				if argument_error != .None {return {}, true, .Invalid_Value}
			}
			if !named {
				argument, argument_error = syntax.next_sibling(input.tree, argument)
				if argument_error != .None {return {}, true, .Invalid_Value}
			}
		}
		part, part_error = syntax.next_sibling(definition.tree, part)
		if part_error != .None {return {}, true, .Invalid_Value}
	}
	if (!named && argument != 0) || parameter_count - omitted_defaults + variadic_adjustment != argument_count || count == 0 {
		return {}, true, .Uncovered_Construct
	}
	instance.bindings = bindings[:count]
	values := make([]Retained_Polymorphic_Binding, count, input.scratch)
	if values == nil {return {}, true, .Allocation_Failed}
	instance.values = values
	for binding, index in instance.bindings {
		operand := Retained_Operand{mode = .Type, type = binding.type}
		if binding.kind == .Count {
			operand, definition_error = retained_builtin_integer(definition, expression_node, binding.count)
			if definition_error != .None {return {}, true, definition_error}
		} else if binding.kind == .Value {
			operand = binding.value
		}
		values[index] = {binding.name, operand}
	}
	definition.node = expression
	definition.polymorphic_bindings = values
	scope, scope_error := retained_body_polymorphic_scope(definition, report)
	if scope_error != .None {return {}, true, scope_error}
	concrete, _, concrete_error := retained_prepare_procedure_signature(definition, report, scope)
	if concrete_error != .None {return {}, true, concrete_error}
	where_clause := syntax.Node_ID(0)
	child, child_error := syntax.first_child(definition.tree, signature)
	if child_error != .None {return {}, true, .Invalid_Value}
	for child != 0 {
		current, current_error := syntax.node(definition.tree, child)
		if current_error != .None {return {}, true, .Invalid_Value}
		if current.kind == .Where_Clause {
			if where_clause != 0 {return {}, true, .Invalid_Value}
			where_clause = child
		}
		child, child_error = syntax.next_sibling(definition.tree, child)
		if child_error != .None {return {}, true, .Invalid_Value}
	}
	if dependency_error := retained_reference_dependency(input, owner, node.span); dependency_error != .None {
		return {}, true, dependency_error
	}
	callee_node, callee_node_error := syntax.node(input.tree, callee_id)
	if callee_node_error != .None || callee_node.parent == 0 {return {}, true, .Invalid_Value}
	caller, caller_error := syntax.node(input.tree, callee_node.parent)
	if caller_error != .None || caller.kind != .Call_Expression {return {}, true, .Invalid_Value}
	instance.declaration, instance.owner, instance.signature = definition, owner, concrete
	instance.where_clause, instance.caller_span = where_clause, caller.span
	return {mode = .Value, type = concrete, symbol = owner, provenance = {callee_id, node.span}}, true, .None
}

@(private="package", require_results)
retained_generic_call_finish :: proc(input: Retained_Check_Input, instance: ^Retained_Generic_Call, report: ^Uncovered_Report) -> (bool, Error) {
	definition := instance.declaration
	if instance.where_clause != 0 {
		valid, where_error := retained_check_polymorphic_where(definition, instance.where_clause, instance.bindings, input.snapshot, instance.caller_span, report)
		if where_error != .None || !valid {return valid, where_error}
	}
	data := (^Retained_Checker_Data)(input.checker)
	keys := make([]Retained_Operand, len(instance.values), input.scratch)
	if len(instance.values) != 0 && keys == nil {return false, .Allocation_Failed}
	defer delete(keys, input.scratch)
	for binding, index in instance.values {
		keys[index] = binding.value
		if instance.bindings[index].kind == .Count {
			integer, integer_error := retained_default_type(data.artifact, binding.value.type)
			if integer_error != .None {return false, integer_error}
			converted, conversion_error := retained_convert_to_typed(definition, binding.value, integer)
			if conversion_error != .None {return false, conversion_error}
			keys[index] = converted
		}
	}
	id, created, reserve_error := retained_generic_procedure_reserve(input.checker, instance.owner, keys, input.scratch)
	if reserve_error != .None {return false, reserve_error}
	if !created {
		state, signature, state_error := retained_generic_procedure_state(data.artifact, id)
		if state_error != .None {return false, state_error}
		if state == .Resolving {return false, .Uncovered_Construct}
		if state == .Complete {
			equal, equal_error := retained_type_unique_tuples_equal(data.artifact, signature, instance.signature)
			if equal_error != .None {return false, equal_error}
			if !equal {return false, .Uncovered_Construct}
			return true, .None
		}
		if resume_error := retained_generic_procedure_resume(data.artifact, id); resume_error != .None {
			return false, resume_error
		}
	}
	completed := false
	defer if !completed {_ = retained_generic_procedure_suspend(data.artifact, id)}
	start := 0
	before: Retained_Diagnostic_Sink
	if input.diagnostics != nil {
		before = input.diagnostics^
		start = before.message_count
	}
	body_error := retained_check_procedure_body(definition, report)
	if body_error != .None {return false, body_error}
	if input.diagnostics != nil {
		for current in input.diagnostics.messages[start:input.diagnostics.message_count] {
			for previous in input.diagnostics.messages[:start] {
				if current.primary == previous.primary {
					input.diagnostics^ = before
					return false, .Uncovered_Construct
				}
			}
		}
	}
	if complete_error := retained_generic_procedure_complete(data.artifact, id, instance.signature); complete_error != .None {
		return false, complete_error
	}
	completed = true
	return true, .None
}
