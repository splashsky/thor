package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_many_call_arguments :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, callee_id, args_id: syntax.Node_ID, params, results: Scope_ID, count: int, node: syntax.Node) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	callee, callee_error := syntax.node(input.tree, callee_id)
	if callee_error != .None {return {}, .Invalid_Value}
	if callee.kind != .Identifier_Expression {return retained_expr_uncovered(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return {}, artifact_error}
	parameter_count := 0
	for parameter, index in artifact.symbols {
		if parameter.scope != params && parameter.scope != results {continue}
		path: [65]Type_ID
		if parameter.kind != .Variable || !retained_type_proven(artifact, parameter.type, &path, 0) {
			return retained_expr_uncovered(input, report)
		}
		if parameter.scope != params {continue}
		parameter_count += 1
		_, _, found, default_error := parameter_default_value(checker.artifact, Symbol_ID(index + 1))
		if default_error != .None {return {}, default_error}
		if found {return retained_expr_uncovered(input, report)}
	}
	argument, argument_error := syntax.first_child(input.tree, args_id)
	if argument_error != .None {return {}, .Invalid_Value}
	for argument != 0 {
		arg_node, node_error := syntax.node(input.tree, argument)
		if node_error != .None {return {}, .Invalid_Value}
		if arg_node.kind != .Literal_Expression {return retained_expr_uncovered(input, report)}
		nested := input
		nested.node, nested.expected_type = argument, 0
		before := input.diagnostics.message_count
		value, value_error := check_retained_expression(nested, report)
		if value_error != .None {return {}, value_error}
		if value.mode != .Constant || value.type == 0 || input.diagnostics.message_count != before {
			return retained_expr_uncovered(input, report)
		}
		argument, argument_error = syntax.next_sibling(input.tree, argument)
		if argument_error != .None {return {}, .Invalid_Value}
	}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || callee.span.file != view.file ||
	   callee.span.end < callee.span.start || callee.span.end > u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	name := view.text[int(callee.span.start):int(callee.span.end)]
	if len(name) > max(int) - 128 {return {}, .Too_Large}
	message := make([]u8, len(name) + 128, input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	expected_digits, count_digits: [20]u8
	at := copy(message, "Too many arguments for '")
	at += copy(message[at:], name)
	at += copy(message[at:], "', expected ")
	at += copy(message[at:], render_u64(u64(parameter_count), expected_digits[:]))
	at += copy(message[at:], " arguments, got ")
	at += copy(message[at:], render_u64(u64(count), count_digits[:]))
	finding := diagnostic.Message{code = "SEM015", severity = .Error, primary = node.span, message = string(message[:at])}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
