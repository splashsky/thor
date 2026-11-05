package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Generic_Group_Template :: struct {
	parameters: [16]Type_ID,
	names: [16]string,
	any_int: [16]bool,
	count: int,
	polymorphic_names: [16]string,
	type_spelling: [16]string,
	type_parentheses: [16]int,
	result: Type_ID,
	result_polymorphic: string,
	result_spelling: string,
	result_parentheses: int,
	result_prefixes: [64]syntax.Kind,
	result_prefix_parentheses: [64]int,
	result_prefix_count: int,
	result_leaf_parentheses: int,
	has_result: bool,
}

@(private="package", require_results)
retained_generic_group_unwrap_type :: proc(tree: syntax.Tree, id: syntax.Node_ID) -> (syntax.Node_ID, syntax.Node, int, Error) {
	current := id
	count := 0
	for {
		node, error := syntax.node(tree, current)
		if error != .None {return 0, {}, 0, .Invalid_Value}
		if node.kind != .Parenthesized_Expression {return current, node, count, .None}
		child, child_error := syntax.first_child(tree, current)
		if child_error != .None || child == 0 {return 0, {}, 0, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, child)
		if next_error != .None || next != 0 {return 0, {}, 0, .Invalid_Value}
		if count == max(int) {return 0, {}, 0, .Too_Large}
		count += 1
		current = child
	}
}

@(private="package", require_results)
retained_generic_group_basic_type :: proc(input: Retained_Check_Input, id: syntax.Node_ID, scoped_trial := false) -> (Type_ID, bool, Error) {
	nested := input
	nested.node, nested.diagnostics = id, nil
	report: Uncovered_Report
	if scoped_trial {
		name, name_error := retained_generic_syntax_identifier(nested, id)
		if name_error != .None {return 0, false, name_error}
		symbol, lookup_error := retained_lookup_checked(nested, name, &report)
		if lookup_error == .Unresolved {return 0, false, .None}
		if lookup_error != .None {return 0, false, lookup_error}
		kind, kind_error := symbol_kind((^Retained_Checker_Data)(input.checker).artifact, symbol)
		if kind_error != .None {return 0, false, kind_error}
		if kind != .Type_Name {return 0, false, .None}
	}
	type, error := retained_resolve_type(nested, &report)
	if error == .Uncovered_Construct || error == .Unresolved {return 0, false, .None}
	if error != .None {return 0, false, error}
	artifact := (^Retained_Checker_Data)(input.checker).artifact
	basic, basic_error := retained_basic_info(artifact, type)
	class, class_error := retained_value_class(artifact, type)
	if basic_error == .Invalid_Kind || class_error == .Invalid_Kind {return 0, false, .None}
	if basic_error != .None {return 0, false, basic_error}
	if class_error != .None {return 0, false, class_error}
	if basic.untyped != .Invalid || class != .Bool && class != .Integer && class != .Float {return 0, false, .None}
	return type, true, .None
}

@(private="package", require_results)
retained_generic_group_template :: proc(input: Retained_Check_Input, owner: Symbol_ID, scoped_trial := false) -> (Retained_Generic_Group_Template, bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	kind, kind_error := symbol_kind(data.artifact, owner)
	if kind_error != .None {return {}, false, kind_error}
	if kind != .Procedure {return {}, false, .None}
	entry, found, entry_error := retained_generic_declaration(data, owner)
	if entry_error != .None {return {}, false, entry_error}
	if !found || entry.variable || entry.declaring_scope != entry.file_scope || entry.collected.value_index != 0 {
		return {}, false, .None
	}
	file_index := -1
	for file, index in input.declaration_files {
		if file.file != entry.collected.file {continue}
		if file_index >= 0 {return {}, false, .Invalid_Value}
		file_index = index
	}
	if file_index < 0 {return {}, false, .None}
	report: Uncovered_Report
	definition, definition_error := retained_declaration_input(input, entry, input.declaration_files[file_index], &report)
	if definition_error != .None {return {}, false, definition_error}
	declaration, declaration_error := syntax.node(definition.tree, entry.collected.declaration)
	if declaration_error != .None {return {}, false, .Invalid_Value}
	if declaration.kind != .Value_Declaration || declaration.parent != 1 {return {}, false, .None}
	declaration_name, declaration_name_error := syntax.first_child(definition.tree, entry.collected.declaration)
	if declaration_name_error != .None || declaration_name == 0 {return {}, false, .Invalid_Value}
	declaration_name_node, declaration_name_node_error := syntax.node(definition.tree, declaration_name)
	region, region_error := syntax.next_sibling(definition.tree, declaration_name)
	if declaration_name_node_error != .None || region_error != .None || region == 0 {return {}, false, .Invalid_Value}
	region_node, region_node_error := syntax.node(definition.tree, region)
	after_region, after_region_error := syntax.next_sibling(definition.tree, region)
	if region_node_error != .None || after_region_error != .None {return {}, false, .Invalid_Value}
	if declaration_name_node.kind != .Name || region_node.kind != .Value_Region || after_region != 0 {
		return {}, false, .None
	}
	view, view_error := source.view(definition.snapshot)
	owner_name, owner_name_error := symbol_name(data.artifact, owner)
	if view_error != .None || owner_name_error != .None || source.validate_span(definition.snapshot, declaration_name_node.span) != .None {
		return {}, false, .Invalid_Value
	}
	if owner_name != view.text[int(declaration_name_node.span.start):int(declaration_name_node.span.end)] {
		return {}, false, .None
	}
	type_node := syntax.Node_ID(0)
	expression, expression_error := retained_declaration_value_node(definition, entry.collected, &type_node, &report)
	if expression_error != .None {return {}, false, expression_error}
	expression_node: syntax.Node
	shape_error: Error
	expression, expression_node, shape_error = retained_builtin_unparen(definition.tree, expression)
	if shape_error != .None {return {}, false, shape_error}
	if type_node != 0 || expression_node.kind != .Procedure_Expression {return {}, false, .None}
	signature, signature_error := syntax.first_child(definition.tree, expression)
	if signature_error != .None || signature == 0 {return {}, false, .Invalid_Value}
	signature_node, signature_node_error := syntax.node(definition.tree, signature)
	if signature_node_error != .None {return {}, false, .Invalid_Value}
	if signature_node.kind != .Procedure_Type {return {}, false, .None}
	body, body_error := syntax.next_sibling(definition.tree, signature)
	if body_error != .None || body == 0 {return {}, false, .Invalid_Value}
	body_node, body_node_error := syntax.node(definition.tree, body)
	after_body, after_body_error := syntax.next_sibling(definition.tree, body)
	if body_node_error != .None || after_body_error != .None {return {}, false, .Invalid_Value}
	if body_node.kind != .Region || after_body != 0 {return {}, false, .None}
	block, block_error := syntax.first_child(definition.tree, body)
	if block_error != .None || block == 0 {return {}, false, .Invalid_Value}
	block_node, block_node_error := syntax.node(definition.tree, block)
	after_block, after_block_error := syntax.next_sibling(definition.tree, block)
	if block_node_error != .None || after_block_error != .None {return {}, false, .Invalid_Value}
	if block_node.kind != .Block_Statement || after_block != 0 {return {}, false, .None}
	operator, operator_error := syntax.first_child(definition.tree, signature)
	if operator_error != .None || operator == 0 {return {}, false, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(definition.tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return {}, false, .Invalid_Value}
	operator_token, operator_token_error := syntax.token(definition.tree, operator_node.tokens.start)
	if operator_token_error != .None || operator_token.kind != .Kw_Proc || operator_token.span != operator_node.span {
		return {}, false, .Invalid_Value
	}
	parameters, parameters_error := syntax.next_sibling(definition.tree, operator)
	if parameters_error != .None || parameters == 0 {return {}, false, .Invalid_Value}
	parameters_node, parameters_node_error := syntax.node(definition.tree, parameters)
	if parameters_node_error != .None {return {}, false, .Invalid_Value}
	if parameters_node.kind != .Parameter_List {return {}, false, .None}
	template: Retained_Generic_Group_Template
	names: [16]string
	type_names: [16]string
	poly_count := 0
	part, part_error := syntax.first_child(definition.tree, parameters)
	if part_error != .None {return {}, false, .Invalid_Value}
	for part != 0 {
		if template.count == len(template.parameters) {return {}, false, .None}
		info, info_error := retained_proc_part_type(definition, part, false, &report)
		if info_error == .Uncovered_Construct {return {}, false, .None}
		if info_error != .None {return {}, false, info_error}
		if info.c_vararg || info.invalid_c_vararg || info.variadic || info.no_alias || info.no_broadcast || info.using_param || info.default_node != 0 {
			return {}, false, .None
		}
		name_list, name_list_error := syntax.first_child(definition.tree, part)
		if name_list_error != .None || name_list == 0 {return {}, false, .Invalid_Value}
		name_list_node, name_list_node_error := syntax.node(definition.tree, name_list)
		if name_list_node_error != .None {return {}, false, .Invalid_Value}
		if name_list_node.kind == .Parameter_Prefix_List {
			name_list, name_list_error = syntax.next_sibling(definition.tree, name_list)
			if name_list_error != .None || name_list == 0 {return {}, false, .Invalid_Value}
			name_list_node, name_list_node_error = syntax.node(definition.tree, name_list)
			if name_list_node_error != .None {return {}, false, .Invalid_Value}
		}
		if name_list_node.kind != .Name_List {return {}, false, .None}
		name, name_error := syntax.first_child(definition.tree, name_list)
		if name_error != .None || name == 0 {return {}, false, .Invalid_Value}
		name_node, name_node_error := syntax.node(definition.tree, name)
		next, next_error := syntax.next_sibling(definition.tree, name)
		if name_node_error != .None || next_error != .None {return {}, false, .Invalid_Value}
		if name_node.kind != .Name || next != 0 {return {}, false, .None}
		if source.validate_span(definition.snapshot, name_node.span) != .None {
			return {}, false, .Invalid_Value
		}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		if spelling == "" || spelling == "_" {return {}, false, .None}
		for earlier in names[:template.count] {if earlier == spelling {return {}, false, .None}}
		names[template.count] = spelling
		template.names[template.count] = spelling
		type_id, type_info, parentheses, type_shape_error := retained_generic_group_unwrap_type(definition.tree, info.type_node)
		if type_shape_error != .None {return {}, false, type_shape_error}
		template.type_parentheses[template.count] = parentheses
		if type_info.kind == .Polymorphic_Type {
			if info.any_int {return {}, false, .None}
			name, _, poly_error := retained_generic_syntax_name(definition, type_id)
			if poly_error != .None {return {}, false, poly_error}
			for earlier in template.polymorphic_names[:template.count] {if earlier == name {return {}, false, .None}}
			template.polymorphic_names[template.count] = name
			template.type_spelling[template.count] = name
			poly_count += 1
		} else {
			if type_info.kind != .Identifier_Expression {return {}, false, .None}
			type_name, type_name_error := retained_generic_syntax_identifier(definition, type_id)
			if type_name_error != .None {return {}, false, type_name_error}
			type_names[template.count] = type_name
			template.type_spelling[template.count] = type_name
			type, known, type_error := retained_generic_group_basic_type(definition, type_id, scoped_trial)
			if type_error != .None {return {}, false, type_error}
			if !known {return {}, false, .None}
			if info.any_int {
				valid, valid_error := is_any_int_parameter_type(data.artifact, type)
				if valid_error != .None {return {}, false, valid_error}
				if !valid {return {}, false, .None}
			}
			template.parameters[template.count] = type
		}
		template.any_int[template.count] = info.any_int
		template.count += 1
		part, part_error = syntax.next_sibling(definition.tree, part)
		if part_error != .None {return {}, false, .Invalid_Value}
	}
	if poly_count == 0 {return {}, false, .None}
	for poly_name in template.polymorphic_names[:template.count] {
		if poly_name == "" {continue}
		for name in names[:template.count] {if name == poly_name {return {}, false, .None}}
	}
	for type_name in type_names[:template.count] {
		if type_name == "" {continue}
		for poly_name in template.polymorphic_names[:template.count] {if type_name == poly_name {return {}, false, .None}}
		for name in names[:template.count] {if name == type_name {return {}, false, .None}}
	}
	after, after_error := syntax.next_sibling(definition.tree, parameters)
	if after_error != .None {return {}, false, .Invalid_Value}
	if after != 0 {
		arrow, arrow_error := syntax.node(definition.tree, after)
		if arrow_error != .None || arrow.kind != .Operator || u64(arrow.tokens.end) != u64(arrow.tokens.start) + 1 {
			return {}, false, .None
		}
		token, token_error := syntax.token(definition.tree, arrow.tokens.start)
		if token_error != .None || token.kind != .Arrow {return {}, false, .None}
		results, result_error := syntax.next_sibling(definition.tree, after)
		if result_error != .None || results == 0 {return {}, false, .Invalid_Value}
		result_node, result_node_error := syntax.node(definition.tree, results)
		after_result, after_result_error := syntax.next_sibling(definition.tree, results)
		if result_node_error != .None || after_result_error != .None {return {}, false, .Invalid_Value}
		if result_node.kind != .Result_List || after_result != 0 {return {}, false, .None}
		result: syntax.Node_ID
		result, result_error = syntax.first_child(definition.tree, results)
		if result_error != .None || result == 0 {return {}, false, .Invalid_Value}
		result_node, result_node_error = syntax.node(definition.tree, result)
		next_result, next_result_error := syntax.next_sibling(definition.tree, result)
		if result_node_error != .None || next_result_error != .None {return {}, false, .Invalid_Value}
		if next_result != 0 {return {}, false, .None}
		parentheses: int
		result_shape_error: Error
		result, result_node, parentheses, result_shape_error = retained_generic_group_unwrap_type(definition.tree, result)
		if result_shape_error != .None {return {}, false, result_shape_error}
		template.result_parentheses = parentheses
		parentheses = 0
		for result_node.kind == .Pointer_Type || result_node.kind == .Multi_Pointer_Type || result_node.kind == .Slice_Type {
			if template.result_prefix_count == len(template.result_prefixes) {return {}, false, .None}
			index := template.result_prefix_count
			template.result_prefixes[index] = result_node.kind
			template.result_prefix_parentheses[index] = parentheses
			template.result_prefix_count += 1
			element, element_error := retained_generic_prefix_type_element(definition.tree, result, result_node.kind)
			if element_error != .None {return {}, false, element_error}
			result, result_node, parentheses, result_shape_error = retained_generic_group_unwrap_type(definition.tree, element)
			if result_shape_error != .None {return {}, false, result_shape_error}
		}
		if result_node.kind != .Identifier_Expression {return {}, false, .None}
		name, name_error := retained_generic_syntax_identifier(definition, result)
		if name_error != .None {return {}, false, name_error}
		template.has_result = true
		template.result_spelling, template.result_leaf_parentheses = name, parentheses
		for poly_name in template.polymorphic_names[:template.count] {
			if name == poly_name {template.result_polymorphic = name; break}
		}
		if template.result_polymorphic == "" {
			for parameter_name in names[:template.count] {if parameter_name == name {return {}, false, .None}}
			type, known, type_error := retained_generic_group_basic_type(definition, result, scoped_trial)
			if type_error != .None {return {}, false, type_error}
			if !known {return {}, false, .None}
			template.result = type
		}
	}
	return template, true, .None
}
