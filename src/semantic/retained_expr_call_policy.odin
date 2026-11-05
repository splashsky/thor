package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_expr_call_policy :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	hash, hash_error := syntax.first_child(input.tree, input.node)
	if hash_error != .None || hash == 0 {return {}, .Invalid_Value}
	name, name_error := syntax.next_sibling(input.tree, hash)
	if name_error != .None || name == 0 {return {}, .Invalid_Value}
	call, call_error := syntax.next_sibling(input.tree, name)
	if call_error != .None || call == 0 {return {}, .Invalid_Value}
	after, after_error := syntax.next_sibling(input.tree, call)
	hash_node, hash_node_error := syntax.node(input.tree, hash)
	name_node, name_node_error := syntax.node(input.tree, name)
	_, call_node_error := syntax.node(input.tree, call)
	view, view_error := source.view(input.snapshot)
	if after_error != .None || after != 0 || hash_node_error != .None || name_node_error != .None ||
	   call_node_error != .None || view_error != .None || hash_node.kind != .Operator || name_node.kind != .Name ||
	   u64(hash_node.tokens.end) != u64(hash_node.tokens.start) + 1 ||
	   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	hash_token, hash_token_error := syntax.token(input.tree, hash_node.tokens.start)
	if hash_token_error != .None || hash_token.kind != .Hash || hash_token.span != hash_node.span {
		return {}, .Invalid_Value
	}
	policy := view.text[int(name_node.span.start):int(name_node.span.end)]
	if policy != "force_inline" && policy != "force_no_inline" {return retained_expr_uncovered(input, report)}
	target, procedure_node, procedure_error := retained_builtin_unparen(input.tree, call)
	if procedure_error != .None {return {}, procedure_error}
	if procedure_node.kind == .Procedure_Expression {
		procedure, inline_policy, value_error := retained_procedure_value(input, input.node, report)
		if value_error != .None {return {}, value_error}
		data := (^Retained_Checker_Data)(input.checker)
		for entry in data.declarations {
			if entry.collected.symbol != input.retention_owner || entry.state != .Resolving ||
			   entry.declaring_scope != input.scope || entry.value_node == 0 {continue}
			value, _, declaration_error := retained_procedure_value(input, entry.value_node, report)
			if declaration_error != .None {return {}, declaration_error}
			if value == procedure {
				if record_error := retained_record_procedure_inline_policy(input.checker, input.retention_owner, inline_policy); record_error != .None {
					return {}, record_error
				}
			}
		}
		nested := input
		nested.node = procedure
		result, check_error := check_retained_expression(nested, report)
		if check_error != .None {return {}, check_error}
		result.provenance = {input.node, node.span}
		return result, .None
	}
	if procedure_node.kind != .Call_Expression {return retained_expr_uncovered(input, report)}
	call_input := input
	call_input.node = target
	inline_policy := Retained_Procedure_Inline_Policy.Force_Inline
	if policy == "force_no_inline" {inline_policy = .Force_No_Inline}
	result, result_error := retained_expr_call_with_inline_policy(call_input, report, inline_policy)
	if result_error != .None {return {}, result_error}
	result.provenance = {input.node, node.span}
	return result, .None
}

@(private="package")
retained_inline_builtin_call :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, operand: Retained_Operand, arguments: syntax.Node_ID) -> (Retained_Operand, Error) {
	call_node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None || call_node.kind != .Call_Expression {return {}, .Invalid_Value}
	callee, callee_error := syntax.first_child(input.tree, input.node)
	if callee_error != .None || callee == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, arguments)
	callee_node, callee_node_error := syntax.node(input.tree, callee)
	arguments_node, arguments_node_error := syntax.node(input.tree, arguments)
	if next_error != .None || next != 0 || callee_node_error != .None ||
	   arguments_node_error != .None || arguments_node.kind != .Argument_List {return {}, .Invalid_Value}
	if callee_node.kind != .Identifier_Expression {return retained_expr_uncovered(input, report)}
	first, first_error := syntax.first_child(input.tree, arguments)
	if first_error != .None {return {}, .Invalid_Value}
	named := false
	for argument := first; argument != 0; {
		argument_node, argument_error := syntax.node(input.tree, argument)
		if argument_error != .None {return {}, .Invalid_Value}
		if argument == first {
			named = argument_node.kind == .Named_Argument
		} else if (argument_node.kind == .Named_Argument) != named {
			return retained_expr_uncovered(input, report)
		}
		argument, first_error = syntax.next_sibling(input.tree, argument)
		if first_error != .None {return {}, .Invalid_Value}
	}
	previous_messages := 0
	if input.diagnostics != nil {previous_messages = input.diagnostics.message_count}
	if builtin_callee_error := retained_check_builtin_callee(input, report, operand, arguments); builtin_callee_error != .None {
		return {}, builtin_callee_error
	}
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	if input.diagnostics.message_count == previous_messages {
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = call_node.span,
			message = "Inlining operators are not allowed on built-in procedures",
		}); diagnostic_error != .None {return {}, diagnostic_error}
	}
	builtin_start := input.diagnostics^
	result, result_error := retained_check_builtin_after_callee(input, operand.builtin, report)
	if result_error != .None {return {}, result_error}
	result.optional_exit_statement = false
	for message in input.diagnostics.messages[builtin_start.message_count:input.diagnostics.message_count] {
		if message.primary.file == call_node.span.file && message.primary.start == call_node.span.start {
			input.diagnostics^ = builtin_start
			return retained_expr_uncovered(input, report)
		}
	}
	return result, .None
}
