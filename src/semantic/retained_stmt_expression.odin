package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_stmt_expression :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	list, list_error := syntax.first_child(input.tree, input.node)
	if list_error != .None || list == 0 {return .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, list)
	list_node, node_error := syntax.node(input.tree, list)
	if next_error != .None || next != 0 || node_error != .None {
		return .Invalid_Value
	}
	if list_node.kind != .Expression_List {return retained_uncovered_node(input, report)}
	expression, expression_error := syntax.first_child(input.tree, list)
	if expression_error != .None || expression == 0 {return .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, expression)
	if next_error != .None || next != 0 {return .Invalid_Value}
	expression_node, expression_node_error := syntax.node(input.tree, expression)
	if expression_node_error != .None || expression_node.span.end < expression_node.span.start ||
	   expression_node.span.end - expression_node.span.start > u64(max(int) - 128) {return .Invalid_Value}

	nested := input
	nested.node, nested.expected_type = expression, 0
	previous_messages := 0
	if input.diagnostics != nil {previous_messages = input.diagnostics.message_count}
	operand, error := check_retained_expression(nested, report)
	if error != .None {return error}
	if operand.mode == .Invalid {
		if obligation_error := retained_program_record_obligation(
			input.checker, "Invalid_Expression_Statement", expression_node.span, expression_node.kind,
		); obligation_error != .None {return obligation_error}
		return retained_flow_statement(input, false)
	}
	if operand.provenance.id != expression || operand.provenance.span != expression_node.span {return .Invalid_Value}
	if operand.optional_exit_statement && (operand.mode == .No_Value || operand.mode == .Value) {
		return retained_flow_statement(input, false)
	}
	if operand.mode == .Value && operand.call_falls_through {
		if operand.diverges {return .Invalid_Value}
		if input.diagnostics == nil || input.diagnostics.message_count != previous_messages {
			return retained_uncovered_node(input, report)
		}
		return retained_flow_statement(input, false)
	}
	if operand.mode == .No_Value && (operand.diverges || operand.call_falls_through) {
		if operand.diverges && operand.call_falls_through {return .Invalid_Value}
		if (operand.diverges && input.control_flow == nil) || input.diagnostics == nil ||
		   input.diagnostics.message_count != previous_messages {
			return retained_uncovered_node(input, report)
		}
		return retained_flow_statement(input, operand.diverges)
	}
	if operand.mode == .Constant || operand.mode == .Value {
		call, call_node, call_error := retained_builtin_unparen(input.tree, expression)
		if call_error != .None {return call_error}
		if call_node.kind == .Call_Expression {
			callee, callee_error := syntax.first_child(input.tree, call)
			if callee_error != .None || callee == 0 {return .Invalid_Value}
			callee_node, callee_node_error := syntax.node(input.tree, callee)
			if callee_node_error != .None {return .Invalid_Value}
			if callee_node.kind == .Basic_Directive {return retained_flow_statement(input, false)}
		}
	}
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	buffer := make([]u8, max(1, int(expression_node.span.end - expression_node.span.start)), input.scratch)
	if buffer == nil {return .Allocation_Failed}
	defer delete(buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, expression, buffer)
	if spelling_error == .Invalid_Kind {return retained_uncovered_node(input, report)}
	if spelling_error != .None {return spelling_error}
	prefix, suffix := "Expression is not used: '", "'"
	if operand.mode == .Type {
		data := (^Retained_Checker_Data)(input.checker)
		basic, basic_error := retained_basic_info(data.artifact, operand.type)
		if basic_error == .Invalid_Kind {return retained_uncovered_node(input, report)}
		if basic_error != .None {return basic_error}
		spelling = retained_basic_spelling(basic)
		if spelling == "" {return retained_uncovered_node(input, report)}
		prefix, suffix = "'", "' is not an expression but a type and cannot be used as a statement"
	} else if operand.mode != .Constant && operand.mode != .Value &&
	          operand.mode != .Variable && operand.mode != .Context &&
	          operand.mode != .Map_Index && operand.mode != .SOA_Variable &&
	          operand.mode != .Swizzle_Value && operand.mode != .Swizzle_Variable {
		return retained_uncovered_node(input, report)
	}
	if len(spelling) > max(int) - len(prefix) - len(suffix) {return .Too_Large}
	message := make([]u8, len(prefix) + len(spelling) + len(suffix), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], spelling)
	at += copy(message[at:], suffix)
	node, statement_error := syntax.node(input.tree, input.node)
	if statement_error != .None {return .Invalid_Value}
	if record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = node.span, message = string(message[:at]),
	}); record_error != .None {return record_error}
	return retained_flow_statement(input, false)
}
