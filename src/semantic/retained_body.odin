package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(require_results)
retained_check_procedure_body :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	if input.control_flow != nil || input.lexical_body != nil {return .Invalid_Value}
	checked := input
	if _, input_error := retained_check_node(checked, report); input_error != .None {return input_error}
	data := (^Retained_Checker_Data)(input.checker)
	signature: Type_ID
	body: syntax.Node_ID
	polymorphic_scope := Scope_ID(0)
	direct_signature, direct_error := retained_body_needs_direct_signature(checked, report)
	if direct_error != .None {return direct_error}
	if len(input.polymorphic_bindings) == 0 && !direct_signature {
		procedure, procedure_error := retained_prepare_procedure_handle(checked, report)
		if procedure_error != .None {return procedure_error}
		info, info_error := retained_procedure_info(data.artifact, procedure)
		if info_error != .None {return info_error}
		signature, body = info.signature, info.body
	} else if len(input.polymorphic_bindings) != 0 {
		scope_error: Error
		polymorphic_scope, scope_error = retained_body_polymorphic_scope(checked, report)
		if scope_error != .None {return scope_error}
		signature, body, scope_error = retained_prepare_procedure_signature(checked, report, polymorphic_scope)
		if scope_error != .None {return scope_error}
	} else {
		signature_error: Error
		signature, body, signature_error = retained_prepare_procedure_signature(checked, report)
		if signature_error != .None {return signature_error}
	}
	known, known_error := retained_block_local_options_known(input)
	if known_error != .None {return known_error}
	if !known {return retained_uncovered_node(input, report)}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	signature_info := artifact.types[int(signature) - 1]
	if polymorphic_scope != 0 {
		for symbol, index in artifact.symbols {
			if symbol.scope != signature_info.params && symbol.scope != signature_info.results {continue}
			for binding in input.polymorphic_bindings {
				if member_name(artifact, symbol) != binding.name {continue}
				if symbol.scope == signature_info.params {
					value_parameter, value_error := retained_generic_value_parameter(input, polymorphic_scope, Symbol_ID(index + 1))
					if value_error != .None {return value_error}
					if value_parameter {continue}
				}
				return retained_uncovered_node(input, report)
			}
		}
	}
	parent_scope := input.scope
	if polymorphic_scope != 0 {parent_scope = polymorphic_scope}
	procedure_scope, scope_error := artifact_scope(data.artifact, parent_scope, .Procedure)
	if scope_error != .None {return scope_error}
	if binding_error := retained_body_bind_signature(checked, signature, procedure_scope); binding_error != .None {
		return binding_error
	}
	return retained_check_prepared_body(checked, signature, body, procedure_scope, report, polymorphic_scope)
}

@(private="package", require_results)
retained_check_prepared_body :: proc(input: Retained_Check_Input, signature: Type_ID, body: syntax.Node_ID, procedure_scope: Scope_ID, report: ^Uncovered_Report, polymorphic_scope := Scope_ID(0), anonymous := false) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	base_policy := input.checking_policy
	if input.lexical_body != nil {base_policy = (^Retained_Lexical_Body_Data)(input.lexical_body).base_checking_policy}
	policy, policy_error := retained_procedure_checking_policy(input, base_policy, report)
	if policy_error != .None {return policy_error}
	nested := input
	nested.scope, nested.node, nested.expected_type = procedure_scope, body, 0
	nested.enclosing_procedure = signature
	nested.signature_scope = 0
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if signature == 0 || u64(signature) > u64(len(artifact.types)) {return .Invalid_Type}
	signature_info := artifact.types[int(signature) - 1]
	if signature_info.kind != .Proc || !signature_info.retained_proc {return .Invalid_Type}
	convention, convention_ok := conv_canonical(artifact, signature_info.conv_off, signature_info.conv_len)
	if !convention_ok {return .Invalid_Value}
	if convention == "none" {
		body_node, body_error := syntax.node(input.tree, body)
		if body_error != .None {return .Invalid_Value}
		span := source.Span{body_node.span.file, body_node.span.start, body_node.span.start}
		if obligation_error := retained_program_record_obligation(input.checker, "Procedure_None", span, body_node.kind); obligation_error != .None {
			return obligation_error
		}
	}
	nested.context_availability = .Available if convention == "" else .Unavailable
	nested.checking_policy = policy
	lexical := Retained_Lexical_Body_Data{
		tree = input.tree, snapshot = input.snapshot, body = body,
		procedure_scope = procedure_scope, polymorphic_scope = polymorphic_scope,
		signature = signature, name_owner = 0 if anonymous else input.retention_owner, base_checking_policy = base_policy,
	}
	if input.lexical_body != nil {
		expression, expression_error := syntax.node(input.tree, input.node)
		if expression_error != .None || expression.kind != .Procedure_Expression || expression.parent == 0 {
			return .Invalid_Value
		}
		lexical.parent = input.lexical_body
		lexical.parent_scope, lexical.parent_node, lexical.expression = input.scope, expression.parent, input.node
		lexical.name_owner = 0
		for entry in data.declarations {
			if entry.collected.symbol != input.retention_owner || entry.declaring_scope != input.scope ||
			   entry.typed || entry.value_node == 0 {continue}
			is_procedure, shape_error := retained_expression_is_procedure(input.tree, entry.value_node)
			if shape_error != .None {return shape_error}
			if !is_procedure {continue}
			value, _, value_error := retained_procedure_value(input, entry.value_node, report)
			if value_error != .None {return value_error}
			if value == input.node {lexical.name_owner = entry.collected.symbol}
		}
	}
	scopes, scopes_error := make([dynamic]Retained_Lexical_Scope, 0, 0, input.scratch)
	if scopes_error != nil {return .Allocation_Failed}
	lexical.scopes = scopes
	defer delete(lexical.scopes)
	defer delete(lexical.procedures)
	defer delete(lexical.labels)
	defer delete(lexical.whens)
	defer delete(lexical.using_fields)
	nested.lexical_body = Retained_Lexical_Body(&lexical)
	if proof_error := retained_body_note_lexical_scope(nested, procedure_scope, body); proof_error != .None {
		return proof_error
	}
	using_input := nested
	using_input.node = input.node
	if using_error := retained_body_bind_parameter_usings(using_input, report); using_error != .None {return using_error}
	breaks, breaks_error := make([dynamic]syntax.Node_ID, 0, 0, input.scratch)
	if breaks_error != nil {return .Allocation_Failed}
	statements, statements_error := make([dynamic]Retained_Control_Flow_Statement, 0, 0, input.scratch)
	if statements_error != nil {delete(breaks); return .Allocation_Failed}
	flow := Retained_Control_Flow_Data{break_targets = breaks, statements = statements}
	defer delete(flow.break_targets)
	defer delete(flow.statements)
	defer delete(flow.selections)
	nested.control_flow = Retained_Control_Flow(&flow)
	if statement_error := check_retained_statement(nested, report); statement_error != .None {return statement_error}
	flow.complete = true
	result_count, result_error := proc_result_count(data.artifact, signature)
	if result_error != .None {return result_error}
	if result_count != 0 || signature_info.retained_proc_diverging {
		terminates, termination_error := retained_statement_terminates(nested, report)
		if termination_error != .None {return termination_error}
		if !terminates {
			if missing_error := retained_body_missing_return(nested, report, signature_info.retained_proc_diverging); missing_error != .None {
				return missing_error
			}
		}
	}
	for index in 0..<len(lexical.procedures) {
		procedure := lexical.procedures[index]
		if procedure.checked || procedure.body == 0 {continue}
		before := 0
		if procedure.input.diagnostics != nil {before = procedure.input.diagnostics.message_count}
		if body_error := retained_check_prepared_body(procedure.input, procedure.signature, procedure.body, procedure.scope, report); body_error != .None {
			return body_error
		}
		if procedure.requires_clean && procedure.input.diagnostics != nil &&
		   procedure.input.diagnostics.message_count != before {
			return retained_uncovered_node(procedure.input, report)
		}
		lexical.procedures[index].checked = true
	}
	return .None
}

@(private="package", require_results)
retained_body_bind_signature :: proc(input: Retained_Check_Input, signature: Type_ID, scope: Scope_ID) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	info := artifact.types[int(signature) - 1]
	count := len(artifact.symbols)
	for index in 0..<count {
		symbol := artifact.symbols[index]
		if symbol.scope != info.params && symbol.scope != info.results {continue}
		if symbol.kind != .Variable || symbol.type == 0 {return .Invalid_Type}
		name := member_name(artifact, symbol)
		if name == "" || name == "_" {continue}
		if symbol.scope == info.params && len(input.polymorphic_bindings) != 0 {
			if scope == 0 || u64(scope) > u64(len(artifact.scopes)) {return .Invalid_Scope}
			poly_scope := artifact.scopes[int(scope) - 1].parent
			value_parameter, value_error := retained_generic_value_parameter(input, poly_scope, Symbol_ID(index + 1))
			if value_error != .None {return value_error}
			if value_parameter {continue}
		}
		copied := make([]u8, len(name), input.scratch)
		if copied == nil {return .Allocation_Failed}
		copy(copied, name)
		local, local_error := artifact_symbol(data.artifact, string(copied), scope, .Variable, symbol.type, false, symbol.span)
		delete(copied, input.scratch)
		if local_error != .None {return local_error}
		mode := Addressing_Mode.Value
		if symbol.scope == info.results {
			mode = .Variable
			if obligation_error := retained_program_stack_obligation(input, local); obligation_error != .None {
				return obligation_error
			}
		}
		if register_error := retained_register_lexical_operand(input.checker, local, mode); register_error != .None {
			return register_error
		}
	}
	return .None
}

@(private="package", require_results)
retained_body_missing_return :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, diverging := false) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None || node.kind != .Block_Statement || node.tokens.end <= node.tokens.start {
		return .Invalid_Value
	}
	close, close_error := syntax.token(input.tree, node.tokens.end - 1)
	if close_error != .None || close.kind != .Close_Brace {return .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	owner := input.retention_owner
	if input.lexical_body != nil {owner = (^Retained_Lexical_Body_Data)(input.lexical_body).name_owner}
	name := ""
	prefix, suffix := "Missing return statement at the end of the procedure", ""
	if diverging {prefix = "Missing diverging call at the end of the procedure"}
	if owner != 0 {
		name_error: Error
		name, name_error = symbol_name(data.artifact, owner)
		if name_error != .None {return name_error}
		prefix, suffix = "Missing return statement at the end of the procedure '", "'"
		if diverging {prefix = "Missing diverging call at the end of the procedure '"}
	}
	if len(name) > max(int) - len(prefix) - len(suffix) {return .Too_Large}
	message := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], name)
	at += copy(message[at:], suffix)
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM023", severity = .Error,
		primary = {close.span.file, close.span.start, close.span.start}, message = string(message[:at]),
	})
}
