package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_body_local_binding :: proc(tree: syntax.Tree, declaration: syntax.Node_ID) -> (syntax.Node_ID, syntax.Node_ID, bool, bool, Error) {
	names, names_error := syntax.first_child(tree, declaration)
	if names_error != .None || names == 0 {return 0, 0, false, false, .Invalid_Value}
	names_node, names_node_error := syntax.node(tree, names)
	if names_node_error != .None {return 0, 0, false, false, .Invalid_Value}
	if names_node.kind != .Name_List {return 0, 0, false, false, .None}
	colon, colon_error := syntax.next_sibling(tree, names)
	if colon_error != .None || colon == 0 {return 0, 0, false, false, .Invalid_Value}
	colon_node, colon_node_error := syntax.node(tree, colon)
	if colon_node_error != .None || colon_node.kind != .Operator ||
	   u64(colon_node.tokens.end) != u64(colon_node.tokens.start) + 1 {return 0, 0, false, false, .Invalid_Value}
	colon_token, colon_token_error := syntax.token(tree, colon_node.tokens.start)
	if colon_token_error != .None || colon_token.kind != .Colon {return 0, 0, false, false, .Invalid_Value}
	part, part_error := syntax.next_sibling(tree, colon)
	if part_error != .None || part == 0 {return 0, 0, false, false, .Invalid_Value}
	part_node, part_node_error := syntax.node(tree, part)
	if part_node_error != .None {return 0, 0, false, false, .Invalid_Value}
	if part_node.kind != .Operator {
		part, part_error = syntax.next_sibling(tree, part)
		if part_error != .None {return 0, 0, false, false, .Invalid_Value}
		if part == 0 {return names, 0, false, true, .None}
		part_node, part_node_error = syntax.node(tree, part)
		if part_node_error != .None {return 0, 0, false, false, .Invalid_Value}
	}
	if part_node.kind != .Operator || u64(part_node.tokens.end) != u64(part_node.tokens.start) + 1 {
		return 0, 0, false, false, .None
	}
	token, token_error := syntax.token(tree, part_node.tokens.start)
	if token_error != .None {return 0, 0, false, false, .Invalid_Value}
	if token.kind == .Assign {return names, 0, false, true, .None}
	if token.kind != .Colon {return 0, 0, false, false, .None}
	values, values_error := syntax.next_sibling(tree, part)
	if values_error != .None || values == 0 {return 0, 0, false, false, .Invalid_Value}
	values_node, values_node_error := syntax.node(tree, values)
	next, next_error := syntax.next_sibling(tree, values)
	if values_node_error != .None || next_error != .None {return 0, 0, false, false, .Invalid_Value}
	if values_node.kind != .Expression_List || next != 0 {return 0, 0, false, false, .None}
	return names, values, true, true, .None
}

@(private="package", require_results)
retained_body_constants_registered :: proc(input: Retained_Check_Input, scope: Scope_ID, declaration, names: syntax.Node_ID) -> (bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return false, .Invalid_Value}
	name, name_error := syntax.first_child(input.tree, names)
	if name_error != .None {return false, .Invalid_Value}
	count := 0
	for name != 0 {
		node, node_error := syntax.node(input.tree, name)
		if node_error != .None || node.kind != .Name || node.span.end < node.span.start ||
		   node.span.end > u64(len(view.text)) {return false, .Invalid_Value}
		text := view.text[int(node.span.start):int(node.span.end)]
		if text == "" || text == "_" {return false, .None}
		matches := 0
		for entry in data.declarations {
			if entry.declaring_scope != scope || entry.collected.declaration != declaration ||
			   entry.collected.value_index != count || entry.collected.file != view.file {continue}
			if entry.collected.symbol == 0 || u64(entry.collected.symbol) > u64(len(artifact.symbols)) {
				return false, .Invalid_Symbol
			}
			symbol := artifact.symbols[int(entry.collected.symbol) - 1]
			if symbol.scope != scope || symbol.span != node.span || member_name(artifact, symbol) != text {
				return false, .None
			}
			matches += 1
		}
		if matches != 1 {return false, .None}
		count += 1
		name, name_error = syntax.next_sibling(input.tree, name)
		if name_error != .None {return false, .Invalid_Value}
	}
	return count != 0, .None
}

@(private="package", require_results)
retained_body_procedure_proven :: proc(input: Retained_Check_Input, entry: Retained_Declaration, operand: Retained_Operand) -> (bool, Error) {
	if input.lexical_body == nil || entry.value_node == 0 || operand.mode != .Value || operand.type == 0 {
		return false, .None
	}
	expression, _, error := retained_builtin_unparen(input.tree, entry.value_node)
	if error != .None {return false, error}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	for procedure in body.procedures {
		if procedure.owner == entry.collected.symbol && procedure.expression == expression &&
		   procedure.signature == operand.type && procedure.checked {
			return true, .None
		}
	}
	return false, .None
}

@(private="package", require_results)
retained_body_prior_bindings :: proc(input: Retained_Check_Input, statement: syntax.Node_ID, names: ^[dynamic]string, using_names: ^bool, depth: int) -> Error {
	if depth >= 64 {return .Uncovered_Construct}
	node, error := syntax.node(input.tree, statement)
	if error != .None {return .Invalid_Value}
	#partial switch node.kind {
	case .Local_Declaration:
		list, _, constant, known, binding_error := retained_body_local_binding(input.tree, statement)
		if binding_error != .None {return binding_error}
		if !known {return .Uncovered_Construct}
		if constant {return .None}
		view, view_error := source.view(input.snapshot)
		if view_error != .None {return .Invalid_Value}
		name, name_error := syntax.first_child(input.tree, list)
		if name_error != .None {return .Invalid_Value}
		for name != 0 {
			part, part_error := syntax.node(input.tree, name)
			if part_error != .None || part.kind != .Name || part.span.end < part.span.start ||
			   part.span.end > u64(len(view.text)) {return .Invalid_Value}
			spelling := view.text[int(part.span.start):int(part.span.end)]
			if spelling != "_" {
				if len(names^) == max(int) {return .Too_Large}
				if reserve(names, len(names^) + 1) != nil {return .Allocation_Failed}
				append(names, spelling)
			}
			name, name_error = syntax.next_sibling(input.tree, name)
			if name_error != .None {return .Invalid_Value}
		}
	case .Using_Statement:
		using_names^ = true
	case .Defer_Statement:
		operator, operator_error := syntax.first_child(input.tree, statement)
		if operator_error != .None || operator == 0 {return .Invalid_Value}
		deferred, deferred_error := syntax.next_sibling(input.tree, operator)
		if deferred_error != .None || deferred == 0 {return .Invalid_Value}
		return retained_body_prior_bindings(input, deferred, names, using_names, depth + 1)
	case .Checking_Statement:
		nested := input
		nested.node = statement
		inner, inner_error := retained_checking_statement_inner(nested)
		if inner_error != .None {return inner_error}
		return retained_body_prior_bindings(inner, inner.node, names, using_names, depth + 1)
	case .When_Statement:
		selected, found := retained_body_when_selection(input, statement)
		if !found {return .Uncovered_Construct}
		if selected == 0 {return .None}
		part, part_error := syntax.node(input.tree, selected)
		if part_error != .None {return .Invalid_Value}
		if part.kind == .When_Statement {
			return retained_body_prior_bindings(input, selected, names, using_names, depth + 1)
		}
		if part.kind != .Block_Statement {return .Uncovered_Construct}
		child, child_error := syntax.first_child(input.tree, selected)
		if child_error != .None {return .Invalid_Value}
		for child != 0 {
			if binding_error := retained_body_prior_bindings(input, child, names, using_names, depth + 1); binding_error != .None {
				return binding_error
			}
			child, child_error = syntax.next_sibling(input.tree, child)
			if child_error != .None {return .Invalid_Value}
		}
	}
	return .None
}

@(private="package", require_results)
retained_body_when_depends_on_prior :: proc(input: Retained_Check_Input, id: syntax.Node_ID, names: []string, using_names: bool, depth: int) -> (bool, Error) {
	if len(names) == 0 && !using_names {return false, .None}
	if depth >= 64 {return true, .None}
	node, error := syntax.node(input.tree, id)
	if error != .None {return false, .Invalid_Value}
	if node.kind == .Identifier_Expression {
		view, view_error := source.view(input.snapshot)
		if view_error != .None || node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
			return false, .Invalid_Value
		}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		if using_names {return true, .None}
		for name in names {
			if spelling == name {return true, .None}
		}
	}
	child, child_error := syntax.first_child(input.tree, id)
	if child_error != .None {return false, .Invalid_Value}
	for child != 0 {
		matches, match_error := retained_body_when_depends_on_prior(input, child, names, using_names, depth + 1)
		if match_error != .None || matches {return matches, match_error}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return false, .Invalid_Value}
	}
	return false, .None
}

@(private="package", require_results)
retained_body_collect_constants :: proc(input: Retained_Check_Input, scope: Scope_ID, block: syntax.Node_ID, report: ^Uncovered_Report, depth := 0, inherited_names: []string = nil, inherited_using := false) -> Error {
	if input.lexical_body == nil {return .None}
	if depth >= 64 {return retained_uncovered_node(input, report)}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if body.procedure_scope == 0 || u64(body.procedure_scope) > u64(len(artifact.scopes)) {return .Invalid_Scope}
	file_scope := artifact.scopes[int(body.procedure_scope) - 1].parent
	for file_scope != 0 {
		if u64(file_scope) > u64(len(artifact.scopes)) {return .Invalid_Scope}
		if artifact.scopes[int(file_scope) - 1].kind == .File {break}
		file_scope = artifact.scopes[int(file_scope) - 1].parent
	}
	if file_scope == 0 {return .Invalid_Scope}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	child, child_error := syntax.first_child(input.tree, block)
	if child_error != .None {return .Invalid_Value}
	for child != 0 {
		node, node_error := syntax.node(input.tree, child)
		if node_error != .None {return .Invalid_Value}
		if node.kind == .Local_Declaration {
			names, values, constant, known, local_error := retained_body_local_binding(input.tree, child)
			if local_error != .None {return local_error}
			if known && constant {
				name, name_error := syntax.first_child(input.tree, names)
				value, value_error := syntax.first_child(input.tree, values)
				if name_error != .None || value_error != .None {return .Invalid_Value}
				index := 0
				for name != 0 && value != 0 {
					name_node, name_node_error := syntax.node(input.tree, name)
					if name_node_error != .None || name_node.kind != .Name ||
					   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
						return .Invalid_Value
					}
					text := view.text[int(name_node.span.start):int(name_node.span.end)]
					if text == "" || text == "_" || scope_member(artifact, scope, text, false) != 0 {
						nested := input
						nested.node = child
						return retained_uncovered_node(nested, report)
					}
					symbol, symbol_error := artifact_symbol(data.artifact, text, scope, .Constant, 0, false, name_node.span)
					if symbol_error != .None {return symbol_error}
					if register_error := retained_register_lexical_declaration(
						input.checker, file_scope, {symbol, view.file, child, index}, body.signature,
					); register_error != .None {return register_error}
					index += 1
					name, name_error = syntax.next_sibling(input.tree, name)
					value, value_error = syntax.next_sibling(input.tree, value)
					if name_error != .None || value_error != .None {return .Invalid_Value}
				}
				if name != 0 || value != 0 || index == 0 {
					nested := input
					nested.node = child
					return retained_uncovered_node(nested, report)
				}
			}
		}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return .Invalid_Value}
	}
	child, child_error = syntax.first_child(input.tree, block)
	if child_error != .None {return .Invalid_Value}
	prior_names := make([dynamic]string, 0, 0, input.scratch)
	defer delete(prior_names)
	if len(inherited_names) > 0 {
		if reserve(&prior_names, len(inherited_names)) != nil {return .Allocation_Failed}
		append(&prior_names, ..inherited_names)
	}
	prior_using := inherited_using
	for child != 0 {
		node, node_error := syntax.node(input.tree, child)
		if node_error != .None {return .Invalid_Value}
		nested := input
		nested.scope, nested.node = scope, child
		for node.kind == .Checking_Statement {
			inner, inner_error := retained_checking_statement_inner(nested)
			if inner_error == .Uncovered_Construct {return retained_uncovered_node(nested, report)}
			if inner_error != .None {return inner_error}
			nested = inner
			node, node_error = syntax.node(input.tree, nested.node)
			if node_error != .None {return .Invalid_Value}
		}
		if node.kind == .When_Statement {
			operator, operator_error := syntax.first_child(input.tree, nested.node)
			if operator_error != .None || operator == 0 {return .Invalid_Value}
			condition, condition_error := syntax.next_sibling(input.tree, operator)
			if condition_error != .None || condition == 0 {return .Invalid_Value}
			depends, depends_error := retained_body_when_depends_on_prior(nested, condition, prior_names[:], prior_using, 0)
			if depends_error != .None {return depends_error}
			if depends {return retained_uncovered_node(nested, report)}
			if error := retained_body_prepare_when(nested, report, depth + 1, prior_names[:], prior_using); error != .None {return error}
		}
		if error := retained_body_prior_bindings(nested, nested.node, &prior_names, &prior_using, 0); error != .None {
			if error == .Uncovered_Construct {return retained_uncovered_node(nested, report)}
			return error
		}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return .Invalid_Value}
	}
	return .None
}

@(private="package", require_results)
retained_body_prepare_lexical_scope :: proc(input: Retained_Check_Input, scope: Scope_ID, node: syntax.Node_ID, report: ^Uncovered_Report) -> Error {
	if error := retained_body_note_lexical_scope(input, scope, node); error != .None {return error}
	if error := retained_body_collect_constants(input, scope, node, report); error != .None {return error}
	if input.lexical_body == nil {return .None}
	data := (^Retained_Checker_Data)(input.checker)
	count := len(data.declarations)
	for index in 0..<count {
		entry := data.declarations[index]
		if entry.declaring_scope != scope {continue}
		nested := input
		nested.scope, nested.node, nested.diagnostics = scope, entry.collected.declaration, nil
		type_node := syntax.Node_ID(0)
		value_node, value_error := retained_declaration_value_node(nested, entry.collected, &type_node, report)
		if value_error != .None {return value_error}
		_, value, unwrap_error := retained_builtin_unparen(input.tree, value_node)
		if unwrap_error != .None {return unwrap_error}
		if type_node == 0 && value.kind == .Procedure_Expression {nested.diagnostics = input.diagnostics}
		operand, error := retained_resolve_declaration(nested, entry.collected.symbol, report)
		if error != .None {return error}
		if operand.mode != .Constant {
			proven, proof_error := retained_body_procedure_proven(nested, data.declarations[index], operand)
			if proof_error != .None {return proof_error}
			if !proven {return retained_uncovered_node(nested, report)}
		}
	}
	return .None
}

@(private="package", require_results)
retained_body_constant_statement :: proc(input: Retained_Check_Input, statement: syntax.Node_ID) -> (bool, Error) {
	if input.lexical_body == nil {return false, .None}
	node, node_error := syntax.node(input.tree, statement)
	if node_error != .None {return false, .Invalid_Value}
	if node.kind != .Local_Declaration {return false, .None}
	names, _, constant, known, binding_error := retained_body_local_binding(input.tree, statement)
	if binding_error != .None {return false, binding_error}
	if !known || !constant {return false, .None}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	scope := Scope_ID(0)
	for entry in body.scopes {
		if entry.scope == input.scope && entry.scope != body.procedure_scope {
			if scope != 0 {return false, .Invalid_Scope}
			scope = entry.scope
		}
	}
	if scope == 0 {return false, .None}
	matched, match_error := retained_body_constants_registered(input, scope, statement, names)
	if match_error != .None || !matched {return false, match_error}
	data := (^Retained_Checker_Data)(input.checker)
	for entry in data.declarations {
		if entry.declaring_scope != scope || entry.collected.declaration != statement {continue}
		if entry.state != .Resolved {return false, .None}
		if entry.operand.mode == .Constant {continue}
		proven, proof_error := retained_body_procedure_proven(input, entry, entry.operand)
		if proof_error != .None || !proven {return false, proof_error}
	}
	return true, .None
}
