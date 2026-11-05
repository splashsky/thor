package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
Retained_Generic_Group_Finding :: struct {
	span: source.Span,
	message: string,
}

@(private="package", require_results)
retained_generic_group_attributes :: proc(input: Retained_Check_Input, declaration: syntax.Node_ID, report: ^Uncovered_Report) -> Error {
	node, error := syntax.node(input.tree, declaration)
	if error != .None {return .Invalid_Value}
	if node.parent == 0 {return .Invalid_Value}
	parent, parent_error := syntax.node(input.tree, node.parent)
	if parent_error != .None {return .Invalid_Value}
	if parent.kind != .Attributed_Declaration {return .None}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	file_private := false
	_, only_private, private_error := private_declaration(input.tree, node.parent, view.text, input.text_reader, &file_private)
	if private_error != .None {return private_error}
	if only_private {return .None}
	attributes := input
	attributes.node, attributes.diagnostics = node.parent, nil
	valid, attribute_error := retained_check_constant_attributes(attributes, report)
	if attribute_error != .None {return attribute_error}
	if !valid {return retained_uncovered_node(attributes, report)}
	return .None
}

@(private="package", require_results)
retained_generic_group :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	if node.kind != .Procedure_Group {return {}, .Invalid_Value}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return {}, .Invalid_Value}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_Proc || token.span != operator_node.span {return {}, .Invalid_Value}
	entry, entry_error := syntax.next_sibling(input.tree, operator)
	if entry_error != .None {return {}, .Invalid_Value}
	if entry == 0 {return retained_expr_uncovered(input, report)}
	findings := make([dynamic]Retained_Generic_Group_Finding, 0, 0, input.scratch)
	defer delete(findings)
	members := make([dynamic]Symbol_ID, 0, 0, input.scratch)
	defer delete(members)
	for entry != 0 {
		member_id := entry
		member, member_error := syntax.node(input.tree, member_id)
		if member_error != .None {return {}, .Invalid_Value}
		if member.kind == .Binary_Expression {
			left, left_error := syntax.first_child(input.tree, entry)
			if left_error != .None || left == 0 {return {}, .Invalid_Value}
			where_operator, where_operator_error := syntax.next_sibling(input.tree, left)
			if where_operator_error != .None || where_operator == 0 {return {}, .Invalid_Value}
			condition, condition_error := syntax.next_sibling(input.tree, where_operator)
			if condition_error != .None || condition == 0 {return {}, .Invalid_Value}
			after, after_error := syntax.next_sibling(input.tree, condition)
			where_node, where_node_error := syntax.node(input.tree, where_operator)
			if after_error != .None || after != 0 || where_node_error != .None ||
			   where_node.kind != .Operator || u64(where_node.tokens.end) != u64(where_node.tokens.start) + 1 {
				return {}, .Invalid_Value
			}
			where_token, where_token_error := syntax.token(input.tree, where_node.tokens.start)
			if where_token_error != .None || where_token.span != where_node.span {return {}, .Invalid_Value}
			if where_token.kind == .Kw_Where {
				condition_input := input
				condition_input.node, condition_input.expected_type, condition_input.diagnostics = condition, 0, nil
				value, value_error := check_retained_expression(condition_input, report)
				if value_error != .None {return {}, value_error}
				data := (^Retained_Checker_Data)(input.checker)
				if value.mode != .Constant || value.type == 0 || value.exact == 0 ||
				   u64(value.exact) > u64(len(data.values)) {return retained_expr_uncovered(condition_input, report)}
				class, class_error := retained_value_class(data.artifact, value.type)
				if class_error == .Invalid_Kind {return retained_expr_uncovered(condition_input, report)}
				if class_error != .None {return {}, class_error}
				exact := data.values[int(value.exact) - 1].value
				if class != .Bool || exact.kind != .Bool {return retained_expr_uncovered(condition_input, report)}
				if !exact.boolean {
					entry, entry_error = syntax.next_sibling(input.tree, entry)
					if entry_error != .None {return {}, .Invalid_Value}
					continue
				}
				member_id = left
				member, member_error = syntax.node(input.tree, member_id)
				if member_error != .None {return {}, .Invalid_Value}
			}
		}
		message := ""
		#partial switch member.kind {
		case .Binary_Expression:
			message = "Expected a valid entity name in procedure group, got binary expression"
		case .Call_Expression:
			message = "Expected a valid entity name in procedure group, got call expression"
		case .Index_Expression:
			message = "Expected a valid entity name in procedure group, got index expression"
		case .Slice_Expression:
			message = "Expected a valid entity name in procedure group, got slice expression"
		case .Literal_Expression:
			message = "Expected a valid entity name in procedure group, got basic literal"
		case .Parenthesized_Expression:
			message = "Expected a valid entity name in procedure group, got parentheses expression"
		case .Unary_Expression:
			message = "Expected a valid entity name in procedure group, got unary expression"
		case .Procedure_Expression:
			message = "Expected a valid entity name in procedure group, got procedure literal"
		case .Identifier_Expression, .Selector_Expression:
			argument := input
			argument.node, argument.expected_type = member_id, 0
			argument.diagnostics = nil
			if member.kind == .Identifier_Expression {
				name, name_error := retained_generic_syntax_identifier(argument, member_id)
				if name_error != .None {return {}, name_error}
				symbol, lookup_error := retained_lookup_checked(argument, name, report)
				if lookup_error != .None && lookup_error != .Unresolved {return {}, lookup_error}
				if lookup_error == .None {
					checker := (^Retained_Checker_Data)(input.checker)
					kind, kind_error := symbol_kind(checker.artifact, symbol)
					if kind_error != .None {return {}, kind_error}
					if kind == .Procedure {
						_, resolved_error := retained_generic_group_resolved_member(input.checker, symbol)
						if resolved_error == .Unresolved {
							_, _, generic, _, generic_error := retained_generic_group_member_template(argument, symbol)
							if generic_error != .None {return {}, generic_error}
							if generic {
								if reserve(&members, len(members) + 1) != nil {return {}, .Allocation_Failed}
								append(&members, symbol)
								entry, entry_error = syntax.next_sibling(input.tree, entry)
								if entry_error != .None {return {}, .Invalid_Value}
								continue
							}
						} else if resolved_error != .None {return {}, resolved_error}
					}
				}
			}
			operand, operand_error := check_retained_expression(argument, report)
			if operand_error != .None {return {}, operand_error}
			#partial switch operand.mode {
			case .Value:
				checker := (^Retained_Checker_Data)(input.checker)
				kind, kind_error := symbol_kind(checker.artifact, operand.symbol)
				if kind_error != .None {return {}, kind_error}
				if kind != .Procedure {return retained_expr_uncovered(argument, report)}
				registered, registered_error := retained_generic_group_resolved_member(input.checker, operand.symbol)
				if registered_error == .Unresolved {return retained_expr_uncovered(argument, report)}
				if registered_error != .None {return {}, registered_error}
				if registered.mode != .Value || registered.type != operand.type {return retained_expr_uncovered(argument, report)}
				if reserve(&members, len(members) + 1) != nil {return {}, .Allocation_Failed}
				append(&members, operand.symbol)
				entry, entry_error = syntax.next_sibling(input.tree, entry)
				if entry_error != .None {return {}, .Invalid_Value}
				continue
			case .Type:
				checker := (^Retained_Checker_Data)(input.checker)
				artifact, artifact_error := artifact_data(checker.artifact)
				if artifact_error != .None {return {}, artifact_error}
				path: [65]Type_ID
				if !retained_type_proven(artifact, operand.type, &path, 0) {
					return retained_expr_uncovered(argument, report)
				}
				_, obligations_known := retained_generic_self_cycle(argument, artifact, operand.type, 0, &path, 0)
				if !obligations_known {return retained_expr_uncovered(argument, report)}
				message = "Expected a procedure entity"
			case .Builtin, .Generic_Record:
				message = "Expected a procedure entity"
			case .Procedure_Group:
				checker := (^Retained_Checker_Data)(input.checker)
				kind, kind_error := symbol_kind(checker.artifact, operand.symbol)
				if kind_error != .None {return {}, kind_error}
				if kind != .Procedure_Group {return retained_expr_uncovered(argument, report)}
				if member.kind == .Selector_Expression {
					message = "Expected a procedure entity"
				} else {
					message = "Expected a valid entity name in procedure group, got identifier"
				}
			case .Constant:
				data := (^Retained_Checker_Data)(input.checker)
				type, type_error := retained_underlying_type(data.artifact, operand.type)
				if type_error != .None {return {}, type_error}
				info, info_error := type_info(data.artifact, type)
				if info_error != .None {return {}, info_error}
				if info.kind == .Proc {return retained_expr_uncovered(argument, report)}
				message = "Expected a procedure entity"
			case:
				return retained_expr_uncovered(argument, report)
			}
		case:
			uncovered := input
			uncovered.node = member_id
			return retained_expr_uncovered(uncovered, report)
		}
		if len(findings) == max(int) {return {}, .Too_Large}
		if reserve(&findings, len(findings) + 1) != nil {return {}, .Allocation_Failed}
		append(&findings, Retained_Generic_Group_Finding{member.span, message})
		entry, entry_error = syntax.next_sibling(input.tree, entry)
		if entry_error != .None {return {}, .Invalid_Value}
	}
	if len(findings) == 0 {
		operand, declare_error := retained_generic_group_declare(input, members[:])
		if declare_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
		if declare_error != .None {return {}, declare_error}
		operand.provenance = {input.node, node.span}
		return operand, .None
	}
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	sink := input.diagnostics
	if sink.message_count < 0 || sink.message_count > len(sink.messages) ||
	   sink.label_count < 0 || sink.label_count > len(sink.labels) ||
	   sink.note_count < 0 || sink.note_count > len(sink.notes) ||
	   sink.text_count < 0 || sink.text_count > len(sink.text) {return {}, .Invalid_Value}
	if sink.growth_allocator.procedure == nil {
		if len(findings) > len(sink.messages) - sink.message_count {return {}, .Exhausted}
		remaining := len(sink.text) - sink.text_count
		for finding in findings {
			message := diagnostic.Message{code = "SEM063", severity = .Error, primary = finding.span, message = finding.message}
			if !diagnostic.validate(message) {return {}, .Invalid_Value}
			if len(message.code) > remaining {return {}, .Exhausted}
			remaining -= len(message.code)
			if len(message.message) > remaining {return {}, .Exhausted}
			remaining -= len(message.message)
		}
	} else {
		if len(findings) > max(int) - sink.message_count {return {}, .Exhausted}
		text_size := 0
		for finding in findings {
			message := diagnostic.Message{code = "SEM063", severity = .Error, primary = finding.span, message = finding.message}
			if !diagnostic.validate(message) {return {}, .Invalid_Value}
			for value in ([?]string{message.code, message.message}) {
				if len(value) > max(int) - text_size {return {}, .Exhausted}
				text_size += len(value)
			}
		}
		if reserve_error := retained_diagnostic_reserve(sink, len(findings), 0, 0, text_size); reserve_error != .None {
			return {}, reserve_error
		}
	}
	operand := Retained_Operand{mode = .Invalid}
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return {}, artifact_error}
	group_start := len(artifact.group_members)
	if len(members) != 0 {
		declared, declare_error := retained_generic_group_declare(input, members[:])
		if declare_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
		if declare_error != .None {return {}, declare_error}
		operand = declared
	}
	for finding in findings {
		if diagnostic_error := retained_record_diagnostic(sink, diagnostic.Message{
			code = "SEM063", severity = .Error, primary = finding.span, message = finding.message,
		}); diagnostic_error != .None {
			if len(members) != 0 {
				resize(&artifact.group_members, group_start)
				_ = artifact_assign_symbol_kind(checker.artifact, input.retention_owner, .Constant)
			}
			return {}, diagnostic_error
		}
	}
	operand.provenance = {input.node, node.span}
	return operand, .None
}
