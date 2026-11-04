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
	if entry == 0 || input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	findings := make([dynamic]Retained_Generic_Group_Finding, 0, 0, input.scratch)
	defer delete(findings)
	for entry != 0 {
		member, member_error := syntax.node(input.tree, entry)
		if member_error != .None {return {}, .Invalid_Value}
		message := ""
		#partial switch member.kind {
		case .Literal_Expression:
			message = "Expected a valid entity name in procedure group, got basic literal"
		case .Parenthesized_Expression:
			message = "Expected a valid entity name in procedure group, got parentheses expression"
		case .Unary_Expression:
			message = "Expected a valid entity name in procedure group, got unary expression"
		case .Procedure_Expression:
			message = "Expected a valid entity name in procedure group, got procedure literal"
		case .Identifier_Expression:
			argument := input
			argument.node, argument.expected_type = entry, 0
			argument.diagnostics = nil
			operand, operand_error := check_retained_expression(argument, report)
			if operand_error != .None {return {}, operand_error}
			#partial switch operand.mode {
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
			uncovered.node = entry
			return retained_expr_uncovered(uncovered, report)
		}
		if len(findings) == max(int) {return {}, .Too_Large}
		if reserve(&findings, len(findings) + 1) != nil {return {}, .Allocation_Failed}
		append(&findings, Retained_Generic_Group_Finding{member.span, message})
		entry, entry_error = syntax.next_sibling(input.tree, entry)
		if entry_error != .None {return {}, .Invalid_Value}
	}
	sink := input.diagnostics
	if sink.message_count < 0 || sink.message_count > len(sink.messages) ||
	   sink.label_count < 0 || sink.label_count > len(sink.labels) ||
	   sink.note_count < 0 || sink.note_count > len(sink.notes) ||
	   sink.text_count < 0 || sink.text_count > len(sink.text) {return {}, .Invalid_Value}
	if len(findings) > len(sink.messages) - sink.message_count {return {}, .Exhausted}
	remaining := len(sink.text) - sink.text_count
	for finding in findings {
		message := diagnostic.Message{code = "SEM063", severity = .Error, primary = finding.span, message = finding.message}
		if !diagnostic.validate(message) {return {}, .Invalid_Value}
		if !retained_diagnostic_fits(&remaining, message.code) ||
		   !retained_diagnostic_fits(&remaining, message.message) {return {}, .Exhausted}
	}
	for finding in findings {
		if diagnostic_error := retained_record_diagnostic(sink, diagnostic.Message{
			code = "SEM063", severity = .Error, primary = finding.span, message = finding.message,
		}); diagnostic_error != .None {return {}, diagnostic_error}
	}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
