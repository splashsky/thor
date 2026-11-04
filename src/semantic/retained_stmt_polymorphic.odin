package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_polymorphic_name :: proc(input: Retained_Check_Input, id: syntax.Node_ID) -> (string, source.Span, Error) {
	node, node_error := syntax.node(input.tree, id)
	if node_error != .None || (node.kind != .Polymorphic_Type && node.kind != .Polymorphic_Name) {
		return "", {}, .Invalid_Value
	}
	operator, operator_error := syntax.first_child(input.tree, id)
	if operator_error != .None || operator == 0 {return "", {}, .Invalid_Value}
	name, name_error := syntax.next_sibling(input.tree, operator)
	if name_error != .None || name == 0 {return "", {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, name)
	operator_node, op_error := syntax.node(input.tree, operator)
	name_node, name_node_error := syntax.node(input.tree, name)
	view, view_error := source.view(input.snapshot)
	if next_error != .None || op_error != .None || name_node_error != .None || view_error != .None {
		return "", {}, .Invalid_Value
	}
	if next != 0 {return "", {}, .Uncovered_Construct}
	if operator_node.kind != .Operator || name_node.kind != .Name ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 ||
	   name_node.span.file != view.file || name_node.span.end < name_node.span.start ||
	   name_node.span.end > u64(len(view.text)) {return "", {}, .Invalid_Value}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Dollar || token.span != operator_node.span {
		return "", {}, .Invalid_Value
	}
	return view.text[int(name_node.span.start):int(name_node.span.end)], name_node.span, .None
}

@(private="package", require_results)
retained_polymorphic_count_position :: proc(tree: syntax.Tree, id: syntax.Node_ID) -> (bool, Error) {
	node, error := syntax.node(tree, id)
	if error != .None {return false, .Invalid_Value}
	parent := node.parent
	for parent != 0 {
		node, error = syntax.node(tree, parent)
		if error != .None {return false, .Invalid_Value}
		if node.kind != .Parenthesized_Expression && node.kind != .Type_Region {break}
		parent = node.parent
	}
	if parent == 0 || node.kind != .Type_Parameters || node.parent == 0 {return false, .None}
	container, container_error := syntax.node(tree, node.parent)
	if container_error != .None {return false, .Invalid_Value}
	return container.kind == .Array_Type || container.kind == .Fixed_Dynamic_Array_Type ||
	       container.kind == .Matrix_Type, .None
}

@(private="package", require_results)
retained_expr_polymorphic :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	if len(input.polymorphic_bindings) == 0 {return retained_expr_uncovered(input, report)}
	count_position, position_error := retained_polymorphic_count_position(input.tree, input.node)
	if position_error != .None {return {}, position_error}
	if !count_position {return retained_expr_type(input, report)}
	name, span, name_error := retained_polymorphic_name(input, input.node)
	if name_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
	if name_error != .None {return {}, name_error}
	symbol, lookup_error := retained_lookup_checked(input, name, report)
	if lookup_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if lookup_error != .None {return {}, lookup_error}
	data := (^Retained_Checker_Data)(input.checker)
	operand, operand_error := retained_generic_parameter_operand(data, symbol)
	if operand_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if operand_error != .None {return {}, operand_error}
	declared, declared_error := symbol_span(data.artifact, symbol)
	if declared_error != .None {return {}, declared_error}
	if declared != span || operand.mode != .Constant {return retained_expr_uncovered(input, report)}
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return {}, .Invalid_Value}
	operand.provenance = {input.node, node.span}
	return operand, .None
}

@(private="package", require_results)
retained_body_polymorphic_scope :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Scope_ID, Error) {
	if len(input.polymorphic_bindings) == 0 {return 0, .Invalid_Value}
	procedure, procedure_error := syntax.node(input.tree, input.node)
	if procedure_error != .None || procedure.kind != .Procedure_Expression {return 0, .Invalid_Value}
	signature, signature_error := syntax.first_child(input.tree, input.node)
	if signature_error != .None || signature == 0 {return 0, .Invalid_Value}
	operator, operator_error := syntax.first_child(input.tree, signature)
	if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
	parameters, parameters_error := syntax.next_sibling(input.tree, operator)
	if parameters_error != .None || parameters == 0 {return 0, .Invalid_Value}
	parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
	if parameters_node_error != .None {return 0, .Invalid_Value}
	if parameters_node.kind == .Calling_Convention {
		parameters, parameters_error = syntax.next_sibling(input.tree, parameters)
		if parameters_error != .None || parameters == 0 {return 0, .Invalid_Value}
		parameters_node, parameters_node_error = syntax.node(input.tree, parameters)
		if parameters_node_error != .None {return 0, .Invalid_Value}
	}
	if parameters_node.kind != .Parameter_List {return 0, retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	spans := make([]source.Span, len(input.polymorphic_bindings), input.scratch)
	if spans == nil {return 0, .Allocation_Failed}
	defer delete(spans, input.scratch)
	for binding, index in input.polymorphic_bindings {
		if binding.name == "" || binding.name == "_" || binding.value.type == 0 ||
		   (binding.value.mode != .Type && binding.value.mode != .Constant) {
			return 0, .Invalid_Value
		}
		if u64(binding.value.type) > u64(len(artifact.types)) {return 0, .Invalid_Type}
		path: [65]Type_ID
		if !retained_type_proven(artifact, binding.value.type, &path, 0) {
			basic, basic_error := retained_basic_info(data.artifact, binding.value.type)
			if basic_error != .None || binding.value.mode != .Constant || basic.untyped != .Integer {
				return 0, retained_uncovered_node(input, report)
			}
			count, known, count_error := retained_array_count(input, binding.value)
			if count_error != .None {return 0, count_error}
			if !known || !retained_array_count_proven(count) {return 0, retained_uncovered_node(input, report)}
		}
		for earlier in input.polymorphic_bindings[:index] {
			if earlier.name == binding.name {return 0, .Invalid_Value}
		}
	}
	pending := make([dynamic]syntax.Node_ID, 0, 0, input.scratch)
	defer delete(pending)
	if reserve(&pending, 1) != nil {return 0, .Allocation_Failed}
	append(&pending, parameters)
	for len(pending) > 0 {
		current := pop(&pending)
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return 0, .Invalid_Value}
		if node.kind == .Procedure_Expression {continue}
		if node.kind == .Polymorphic_Type || node.kind == .Polymorphic_Name {
			name: string
			span: source.Span
			name_error: Error
			if node.kind == .Polymorphic_Type {
				name, span, name_error = retained_generic_syntax_name(input, current, true)
			} else {
				name, span, name_error = retained_polymorphic_name(input, current)
			}
			if name_error == .Uncovered_Construct {return 0, retained_uncovered_node(input, report)}
			if name_error != .None {return 0, name_error}
			match := -1
			for binding, index in input.polymorphic_bindings {
				if binding.name == name {match = index; break}
			}
			if match < 0 || spans[match].file != 0 {return 0, retained_uncovered_node(input, report)}
			count_position, position_error := retained_polymorphic_count_position(input.tree, current)
			if position_error != .None {return 0, position_error}
			if node.kind == .Polymorphic_Name {
				basic, basic_error := retained_basic_info(data.artifact, input.polymorphic_bindings[match].value.type)
				if basic_error == .None && basic.untyped != .Invalid {return 0, retained_uncovered_node(input, report)}
				if basic_error != .None && basic_error != .Invalid_Kind {return 0, basic_error}
			}
			expected := Addressing_Mode.Type
			if node.kind == .Polymorphic_Name || count_position {expected = .Constant}
			if input.polymorphic_bindings[match].value.mode != expected {
				return 0, retained_uncovered_node(input, report)
			}
			spans[match] = span
		}
		child, child_error := syntax.first_child(input.tree, current)
		if child_error != .None {return 0, .Invalid_Value}
		for child != 0 {
			if len(pending) == max(int) {return 0, .Too_Large}
			if reserve(&pending, len(pending) + 1) != nil {return 0, .Allocation_Failed}
			append(&pending, child)
			child, child_error = syntax.next_sibling(input.tree, child)
			if child_error != .None {return 0, .Invalid_Value}
		}
	}
	for span in spans {
		if span.file == 0 {return 0, retained_uncovered_node(input, report)}
	}
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return 0, scope_error}
	for binding, index in input.polymorphic_bindings {
		if error := retained_generic_bind(input.checker, scope, binding.name, binding.value, spans[index]); error != .None {
			return 0, error
		}
	}
	return scope, .None
}

@(private="package", require_results)
retained_body_polymorphic_bindings_proven :: proc(input: Retained_Check_Input, scope: Scope_ID) -> (bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	if scope == 0 || u64(scope) > u64(len(artifact.scopes)) {return false, .Invalid_Scope}
	if artifact.scopes[int(scope) - 1].kind != .Block || len(input.polymorphic_bindings) == 0 {return false, .None}
	count := 0
	for symbol, index in artifact.symbols {
		if symbol.scope != scope {continue}
		count += 1
		matches := 0
		for binding in input.polymorphic_bindings {
			if member_name(artifact, symbol) != binding.name {continue}
			expected_kind := Symbol_Kind.Type_Name if binding.value.mode == .Type else Symbol_Kind.Constant
			if symbol.kind != expected_kind || symbol.type != binding.value.type {return false, .None}
			operand, operand_error := retained_generic_parameter_operand(data, Symbol_ID(index + 1))
			if operand_error == .Unresolved {return false, .None}
			if operand_error != .None {return false, operand_error}
			if operand.mode != binding.value.mode || operand.type != binding.value.type ||
			   operand.exact != binding.value.exact {return false, .None}
			matches += 1
		}
		if matches != 1 {return false, .None}
	}
	return count == len(input.polymorphic_bindings), .None
}
