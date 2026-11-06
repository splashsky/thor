package semantic

import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_group_max_arity :: proc(input: Retained_Check_Input, owner: Symbol_ID, adjustment: ^i64, default_free: ^bool = nil) -> (int, bool, Error) {
	if adjustment == nil {return 0, false, .Invalid_Value}
	if default_free != nil {default_free^ = true}
	adjustment^ = -2
	data := (^Retained_Checker_Data)(input.checker)
	entry, found, entry_error := retained_generic_declaration(data, owner)
	if entry_error != .None {return 0, false, entry_error}
	if !found || entry.variable || entry.declaring_scope != entry.file_scope {return 0, false, .None}
	file_index := -1
	for file, index in input.declaration_files {
		if file.file != entry.collected.file {continue}
		if file_index >= 0 {return 0, false, .Invalid_Value}
		file_index = index
	}
	if file_index < 0 {return 0, false, .None}
	report: Uncovered_Report
	definition, definition_error := retained_declaration_input(input, entry, input.declaration_files[file_index], &report)
	if definition_error != .None {return 0, false, definition_error}
	type_node := syntax.Node_ID(0)
	expression, expression_error := retained_declaration_value_node(definition, entry.collected, &type_node, &report)
	if expression_error == .Uncovered_Construct {return 0, false, .None}
	if expression_error != .None {return 0, false, expression_error}
	if type_node != 0 {return 0, false, .None}
	expression, _, expression_error = retained_procedure_value(definition, expression, &report)
	if expression_error == .Uncovered_Construct {return 0, false, .None}
	if expression_error != .None {return 0, false, expression_error}
	signature, signature_error := syntax.first_child(definition.tree, expression)
	if signature_error != .None || signature == 0 {return 0, false, .Invalid_Value}
	operator, operator_error := syntax.first_child(definition.tree, signature)
	if operator_error != .None || operator == 0 {return 0, false, .Invalid_Value}
	parameters, parameters_error := syntax.next_sibling(definition.tree, operator)
	if parameters_error != .None || parameters == 0 {return 0, false, .Invalid_Value}
	parameters_node, parameters_node_error := syntax.node(definition.tree, parameters)
	if parameters_node_error != .None {return 0, false, .Invalid_Value}
	if parameters_node.kind == .Calling_Convention {
		parameters, parameters_error = syntax.next_sibling(definition.tree, parameters)
		if parameters_error != .None || parameters == 0 {return 0, false, .Invalid_Value}
		parameters_node, parameters_node_error = syntax.node(definition.tree, parameters)
		if parameters_node_error != .None {return 0, false, .Invalid_Value}
	}
	if parameters_node.kind != .Parameter_List {return 0, false, .None}
	count := 0
	part, part_error := syntax.first_child(definition.tree, parameters)
	if part_error != .None {return 0, false, .Invalid_Value}
	for part != 0 {
		info, info_error := retained_proc_part_type(definition, part, false, &report)
		if info_error == .Uncovered_Construct {return 0, false, .None}
		if info_error != .None {return 0, false, info_error}
		if info.default_node != 0 && default_free != nil {default_free^ = false}
		if info.variadic || info.c_vararg || info.invalid_c_vararg {return 0, false, .None}
		if info.type_node != 0 {
			_, type_node, type_error := retained_builtin_unparen(definition.tree, info.type_node)
			if type_error != .None {return 0, false, type_error}
			if type_node.kind == .Typeid_Specialization {return 0, false, .None}
		}
		first, first_error := syntax.first_child(definition.tree, part)
		if first_error != .None || first == 0 {return 0, false, .Invalid_Value}
		first_node, first_node_error := syntax.node(definition.tree, first)
		if first_node_error != .None {return 0, false, .Invalid_Value}
		if first_node.kind == .Parameter_Prefix_List {
			first, first_error = syntax.next_sibling(definition.tree, first)
			if first_error != .None || first == 0 {return 0, false, .Invalid_Value}
			first_node, first_node_error = syntax.node(definition.tree, first)
			if first_node_error != .None {return 0, false, .Invalid_Value}
		}
		names := 1
		if first_node.kind == .Name_List {
			names = 0
			name, name_error := syntax.first_child(definition.tree, first)
			if name_error != .None {return 0, false, .Invalid_Value}
			for name != 0 {
				name_node, name_node_error := syntax.node(definition.tree, name)
				if name_node_error != .None {return 0, false, .Invalid_Value}
				if name_node.kind == .Polymorphic_Name {return 0, false, .None}
				if names == max(int) {return 0, false, .Too_Large}
				names += 1
				name, name_error = syntax.next_sibling(definition.tree, name)
				if name_error != .None {return 0, false, .Invalid_Value}
			}
		}
		if names > max(int) - count {return 0, false, .Too_Large}
		count += names
		part, part_error = syntax.next_sibling(definition.tree, part)
		if part_error != .None {return 0, false, .Invalid_Value}
	}
	pattern := Retained_Group_Pattern{
		nodes = make([dynamic]Retained_Group_Pattern_Node, 0, 0, input.scratch),
		bindings = make([dynamic]Retained_Group_Pattern_Binding, 0, 0, input.scratch),
		parameters = make([dynamic]int, 0, 0, input.scratch),
	}
	defer {delete(pattern.nodes); delete(pattern.bindings); delete(pattern.parameters)}
	pattern_error := retained_group_pattern_build(input, owner, &pattern)
	if pattern_error == .Uncovered_Construct {return 0, false, .None}
	if pattern_error != .None {return 0, false, pattern_error}
	for parameter in pattern.parameters {
		if parameter <= 0 || parameter > len(pattern.nodes) {return 0, false, .Invalid_Value}
		node := pattern.nodes[parameter - 1]
		if node.kind == .Generic && node.child != 0 {adjustment^ = -1}
	}
	return count, true, .None
}

@(private="package", require_results)
retained_generic_group_trial_template :: proc(input: Retained_Check_Input, owner: Symbol_ID, callee_id, args_id: syntax.Node_ID, signature: ^string, scratch: mem.Allocator, arguments: []Retained_Group_Argument = nil) -> (bool, i64, Error) {
	first, first_error := syntax.first_child(input.tree, args_id)
	if first_error != .None {return false, 0, .Invalid_Value}
	count := 0
	for argument := first; argument != 0; {
		node, node_error := syntax.node(input.tree, argument)
		if node_error != .None {return false, 0, .Invalid_Value}
		if node.kind == .Spread_Argument {return false, 0, .Uncovered_Construct}
		count += 1
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return false, 0, .Invalid_Value}
		argument = next
	}
	checkpoint := retained_generic_checkpoint(input.checker)
	defer retained_generic_rollback(input.checker, checkpoint)
	trial := input
	trial.diagnostics, trial.file_reader, trial.retention_owner = nil, {}, 0
	template, known, template_error := retained_generic_group_template(trial, owner, true)
	if template_error != .None {return false, 0, template_error}
	fork: Artifact
	forked_checker: Retained_Checker
	defer if fork != nil {destroy_artifact(&fork)}
	defer if forked_checker != nil {destroy_retained_checker(&forked_checker)}
	adjustment := i64(-2)
	if !known {
		if input.conditional_lookup_guard || len((^Retained_Checker_Data)(input.checker).type_cycles) != 0 {
			return false, 0, .Uncovered_Construct
		}
		fork_error: Error
		fork, fork_error = fork_artifact((^Retained_Checker_Data)(input.checker).artifact, input.scratch)
		if fork_error != .None {return false, 0, fork_error}
		forked_checker, fork_error = retained_generic_trial_checker(input.checker, fork, input.scratch)
		if fork_error != .None {return false, 0, fork_error}
		trial.checker = forked_checker
		trial.control_flow = nil
		maximum, bounded, arity_error := retained_generic_group_max_arity(trial, owner, &adjustment)
		if arity_error != .None {return false, 0, arity_error}
		if !bounded {return false, 0, .Uncovered_Construct}
		if count < maximum {return false, 0, .Uncovered_Construct}
		if count > maximum {
			for argument := first; argument != 0; {
				node, node_error := syntax.node(input.tree, argument)
				if node_error != .None {return false, 0, .Invalid_Value}
				value := argument
				if node.kind == .Named_Argument {
					named_error: Error
					_, value, named_error = retained_named_call_argument(input, argument)
					if named_error != .None {return false, 0, named_error}
				}
				type, type_error := retained_generic_call_argument_type(trial, value, arguments)
				if type_error != .None {return false, 0, type_error}
				identity, identity_error := type_identity((^Retained_Checker_Data)(trial.checker).artifact, type)
				if identity_error != .None {return false, 0, identity_error}
				info, info_error := type_info((^Retained_Checker_Data)(trial.checker).artifact, identity)
				if info_error != .None {return false, 0, info_error}
				if info.kind == .Tuple || info.kind == .Void {return false, 0, .Uncovered_Construct}
				argument, node_error = syntax.next_sibling(input.tree, argument)
				if node_error != .None {return false, 0, .Invalid_Value}
			}
			return false, 0, .None
		}
	}
	if known {
		if count != template.count {return false, 0, .None}
		bound: [16]bool
		positional := 0
		named := false
		for argument := first; argument != 0; {
			node, node_error := syntax.node(input.tree, argument)
			if node_error != .None {return false, 0, .Invalid_Value}
			if node.kind == .Named_Argument {
				named = true
				name, _, name_error := retained_named_call_argument(input, argument)
				if name_error != .None {return false, 0, name_error}
				index := -1
				for parameter_name, i in template.names[:template.count] {
					if parameter_name == name {index = i; break}
				}
				if index < 0 || bound[index] {return false, 0, .None}
				bound[index] = true
			} else {
				if named {return false, 0, .Uncovered_Construct}
				if positional >= template.count || bound[positional] {return false, 0, .None}
				bound[positional] = true
				positional += 1
			}
			argument, node_error = syntax.next_sibling(input.tree, argument)
			if node_error != .None {return false, 0, .Invalid_Value}
		}
	}
	instance: Retained_Generic_Call
	defer if instance.binding_storage != nil {delete(instance.binding_storage, input.scratch)}
	defer if instance.values != nil {delete(instance.values, input.scratch)}
	report: Uncovered_Report
	no_match := false
	callee, generic, prepare_error := retained_generic_call_prepare(trial, callee_id, args_id, &report, &instance, owner, true, &no_match, arguments)
	if prepare_error != .None {return false, 0, prepare_error}
	if no_match {return false, 0, .None}
	if !generic || callee.type == 0 {return false, 0, .Uncovered_Construct}
	matched, score, trial_error := retained_generic_group_trial(trial, callee.type, first, arguments)
	if trial_error != .None || !matched {return matched, score, trial_error}
	text, text_error := retained_generic_group_instance_text(trial, callee.type, scratch)
	if text_error != .None {return false, 0, text_error}
	signature^ = text
	if score < min(i64) - adjustment {return false, 0, .Too_Large}
	return true, score + adjustment, .None
}
