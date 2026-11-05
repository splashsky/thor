package semantic

import "../diagnostic"
import "../syntax"

@(private="package", require_results)
retained_body_needs_direct_signature :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (bool, Error) {
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return false, .Invalid_Value}
	if node.kind != .Procedure_Expression {return false, .None}
	procedure, procedure_error := syntax.first_child(input.tree, input.node)
	if procedure_error != .None || procedure == 0 {return false, .Invalid_Value}
	part, part_error := syntax.first_child(input.tree, procedure)
	if part_error != .None {return false, .Invalid_Value}
	for part != 0 {
		part_node, part_node_error := syntax.node(input.tree, part)
		if part_node_error != .None {return false, .Invalid_Value}
		if part_node.kind == .Procedure_Tag_List {return true, .None}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return false, .Invalid_Value}
	}
	list, list_error := retained_proc_parameters(input.tree, procedure)
	if list_error != .None {return false, list_error}
	part, part_error = syntax.first_child(input.tree, list)
	if part_error != .None {return false, .Invalid_Value}
	for part != 0 {
		info, info_error := retained_proc_part_type(input, part, false, report)
		if info_error != .None {return false, info_error}
		if info.using_param || info.variadic || info.no_alias || info.any_int {return true, .None}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return false, .Invalid_Value}
	}
	return false, .None
}

@(private="package", require_results)
retained_body_bind_parameter_usings :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	procedure, procedure_error := syntax.first_child(input.tree, input.node)
	if procedure_error != .None || procedure == 0 {return .Invalid_Value}
	list, list_error := retained_proc_parameters(input.tree, procedure)
	if list_error != .None {return list_error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	part, part_error := syntax.first_child(input.tree, list)
	if part_error != .None {return .Invalid_Value}
	for part != 0 {
		info, info_error := retained_proc_part_type(input, part, false, report)
		if info_error != .None {return info_error}
		if info.using_param {
			name, span, name_error := retained_proc_using_name(input, part)
			if name_error != .None {return name_error}
			symbol := scope_member(artifact, input.scope, name, false)
			if symbol == 0 || artifact.symbols[int(symbol) - 1].span != span {
				return retained_uncovered_node(input, report)
			}
			carrier, carrier_error := retained_lexical_operand(input.checker, input.scope, symbol)
			if carrier_error != .None {return carrier_error}
			nested := input
			nested.node = part
			if promotion_error := retained_body_promote_using(nested, carrier, report, true); promotion_error != .None {
				return promotion_error
			}
		}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return .Invalid_Value}
	}
	return .None
}

@(private="package", require_results)
retained_body_parameter_using_field :: proc(input: Retained_Check_Input, name: string) -> (Symbol_ID, Error) {
	if input.lexical_body == nil {return 0, .None}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	root_scope := false
	for entry in body.scopes {
		if entry.scope == input.scope && entry.node == body.body {root_scope = true; break}
	}
	if !root_scope {return 0, .None}
	artifact, artifact_error := artifact_data((^Retained_Checker_Data)(input.checker).artifact)
	if artifact_error != .None {return 0, artifact_error}
	for field in body.using_fields {
		if field.symbol == 0 || u64(field.symbol) > u64(len(artifact.symbols)) {return 0, .Invalid_Symbol}
		binding := artifact.symbols[int(field.symbol) - 1]
		if binding.scope == body.procedure_scope && member_name(artifact, binding) == name {return field.symbol, .None}
	}
	return 0, .None
}

@(private="package")
retained_stmt_using :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	if input.lexical_body == nil || input.enclosing_procedure == 0 || input.diagnostics == nil {
		return retained_uncovered_node(input, report)
	}
	known, known_error := retained_block_local_options_known(input)
	if known_error != .None {return known_error}
	if !known {return retained_uncovered_node(input, report)}
	statement, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return .Invalid_Value}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	operator_node, op_node_error := syntax.node(input.tree, operator)
	if op_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return .Invalid_Value}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_Using || token.span != operator_node.span {return .Invalid_Value}
	list, list_error := syntax.next_sibling(input.tree, operator)
	if list_error != .None || list == 0 {return .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	next, next_error := syntax.next_sibling(input.tree, list)
	if list_node_error != .None || next_error != .None || next != 0 {return .Invalid_Value}
	if list_node.kind != .Expression_List {return retained_uncovered_node(input, report)}
	enabled, supported, policy_error := retained_body_using_policy(input)
	if policy_error != .None {return policy_error}
	if !supported {return retained_uncovered_node(input, report)}
	if enabled {return retained_stmt_using_enabled(input, list, report)}
	expression, expression_error := syntax.first_child(input.tree, list)
	if expression_error != .None || expression == 0 {return .Invalid_Value}
	for expression != 0 {
		literal, _, literal_error := retained_builtin_unparen(input.tree, expression)
		if literal_error != .None {return literal_error}
		literal_node, literal_node_error := syntax.node(input.tree, literal)
		if literal_node_error != .None {return .Invalid_Value}
		if literal_node.kind != .Literal_Expression {return retained_uncovered_node(input, report)}
		expression, expression_error = syntax.next_sibling(input.tree, expression)
		if expression_error != .None {return .Invalid_Value}
	}
	notes := [1]string{
		"\tIf you do require it for refactoring purposes or legacy code, it can be enabled on a per-file basis with '#+feature using-stmt'",
	}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = statement.span,
		message = "'using' has been disallowed as it is considered bad practice to use as a statement outside of immediate refactoring",
		notes = notes[:],
	})
}

@(private="package", require_results)
retained_stmt_using_enabled :: proc(input: Retained_Check_Input, list: syntax.Node_ID, report: ^Uncovered_Report) -> Error {
	expression, expression_error := syntax.first_child(input.tree, list)
	if expression_error != .None || expression == 0 {return .Invalid_Value}
	for expression != 0 {
		identifier, _, unwrap_error := retained_builtin_unparen(input.tree, expression)
		if unwrap_error != .None {return unwrap_error}
		node, node_error := syntax.node(input.tree, identifier)
		if node_error != .None {return .Invalid_Value}
		nested := input
		nested.node = expression
		if node.kind != .Identifier_Expression {return retained_uncovered_node(nested, report)}
		operand, check_error := check_retained_expression(nested, report)
		if check_error != .None {return check_error}
		if operand.symbol == 0 || (operand.mode != .Value && operand.mode != .Variable) {
			return retained_uncovered_node(nested, report)
		}
		carrier, carrier_error := retained_lexical_operand(input.checker, input.scope, operand.symbol)
		if carrier_error == .Unresolved {return retained_uncovered_node(nested, report)}
		if carrier_error != .None {return carrier_error}
		if carrier.type != operand.type || carrier.mode != operand.mode {return retained_uncovered_node(nested, report)}
		if promotion_error := retained_body_promote_using(nested, carrier, report); promotion_error != .None {return promotion_error}
		expression, expression_error = syntax.next_sibling(input.tree, expression)
		if expression_error != .None {return .Invalid_Value}
	}
	return .None
}

@(private="package", require_results)
retained_body_promote_using :: proc(input: Retained_Check_Input, carrier: Retained_Operand, report: ^Uncovered_Report, skip_parameter_collisions := false) -> Error {
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	base, indirect, base_error := retained_field_base(artifact, carrier.type)
	if base_error != .None {return base_error}
	info := artifact.types[int(base) - 1]
	path: [65]Type_ID
	if info.kind != .Struct || info.retained_soa || !retained_type_proven(artifact, base, &path, 0) {
		return retained_uncovered_node(input, report)
	}
	for edge in artifact.usings {
		if edge.scope == info.members {return retained_uncovered_node(input, report)}
	}
	count := len(artifact.symbols)
	for index in 0..<count {
		field := artifact.symbols[index]
		if field.scope != info.members {continue}
		if field.kind != .Variable || field.type == 0 {return retained_uncovered_node(input, report)}
		name := member_name(artifact, field)
		if name == "" || name == "_" {continue}
		if scope_member(artifact, input.scope, name, false) != 0 && !skip_parameter_collisions {
			return retained_uncovered_node(input, report)
		}
		parameter_field, parameter_error := retained_body_parameter_using_field(input, name)
		if parameter_error != .None {return parameter_error}
		if parameter_field != 0 && !skip_parameter_collisions {return retained_uncovered_node(input, report)}
		for previous in artifact.symbols[:index] {
			if previous.scope == info.members && member_name(artifact, previous) == name {
				return retained_uncovered_node(input, report)
			}
		}
	}
	if body.using_fields == nil {
		fields, allocation_error := make([dynamic]Retained_Lexical_Using_Field, 0, 0, input.scratch)
		if allocation_error != nil {return .Allocation_Failed}
		body.using_fields = fields
	}
	for index in 0..<count {
		field := artifact.symbols[index]
		if field.scope != info.members {continue}
		name := member_name(artifact, field)
		if name == "" || name == "_" {continue}
		if skip_parameter_collisions && scope_member(artifact, input.scope, name, false) != 0 {continue}
		if len(body.using_fields) == max(int) {return .Too_Large}
		if reserve(&body.using_fields, len(body.using_fields) + 1) != nil {return .Allocation_Failed}
		copied := make([]u8, len(name), input.scratch)
		if copied == nil {return .Allocation_Failed}
		copy(copied, name)
		binding, binding_error := artifact_symbol(data.artifact, string(copied), input.scope, .Variable, field.type, false, field.span)
		delete(copied, input.scratch)
		if binding_error != .None {return binding_error}
		mode := carrier.mode
		if indirect {mode = .Variable}
		if register_error := retained_register_lexical_operand(input.checker, binding, mode); register_error != .None {
			return register_error
		}
		append(&body.using_fields, Retained_Lexical_Using_Field{binding, Symbol_ID(index + 1), carrier.symbol})
	}
	return .None
}
