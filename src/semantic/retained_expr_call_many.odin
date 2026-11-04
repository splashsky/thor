package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_many_call_arguments :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, callee_id, args_id: syntax.Node_ID, params, results: Scope_ID, node: syntax.Node) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	callee, callee_error := syntax.node(input.tree, callee_id)
	if callee_error != .None {return {}, .Invalid_Value}
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return {}, artifact_error}
	parameter_count, required_count := 0, 0
	for parameter, index in artifact.symbols {
		if parameter.scope != params && parameter.scope != results {continue}
		path: [65]Type_ID
		if parameter.kind != .Variable || !retained_type_proven(artifact, parameter.type, &path, 0) {
			return retained_expr_uncovered(input, report)
		}
		if parameter.scope != params {continue}
		parameter_count += 1
		found, proven, default_error := retained_proven_parameter_default(input, Symbol_ID(index + 1))
		if default_error != .None {return {}, default_error}
		if found && !proven {return retained_expr_uncovered(input, report)}
		if !found {required_count += 1}
	}
	argument, argument_error := syntax.first_child(input.tree, args_id)
	if argument_error != .None {return {}, .Invalid_Value}
	expanded_count := 0
	for argument != 0 {
		nested := input
		nested.node, nested.expected_type = argument, 0
		before := input.diagnostics.message_count
		value, value_error := check_retained_expression(nested, report)
		if value_error != .None {return {}, value_error}
		if (value.mode != .Constant && value.mode != .Value && value.mode != .Variable) ||
		   value.type == 0 || input.diagnostics.message_count != before {
			return retained_expr_uncovered(input, report)
		}
		is_tuple, tuple_error := retained_operand_is_tuple(checker.artifact, value)
		if tuple_error != .None {return {}, tuple_error}
		argument_count := 1
		if is_tuple {
			argument_count, tuple_error = tuple_count(checker.artifact, value.type)
			if tuple_error != .None {return {}, tuple_error}
			if argument_count < 1 {return retained_expr_uncovered(input, report)}
		}
		if expanded_count > max(int) - argument_count {return {}, .Too_Large}
		expanded_count += argument_count
		argument, argument_error = syntax.next_sibling(input.tree, argument)
		if argument_error != .None {return {}, .Invalid_Value}
	}
	if callee.span.end < callee.span.start || callee.span.end - callee.span.start > u64(max(int)) {
		return {}, .Invalid_Value
	}
	buffer := make([]u8, max(1, int(callee.span.end - callee.span.start)), input.scratch)
	if buffer == nil {return {}, .Allocation_Failed}
	defer delete(buffer, input.scratch)
	name, name_error := retained_simple_expression_text(input, callee_id, buffer)
	if name_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if name_error != .None {return {}, name_error}
	if len(name) > max(int) - 128 {return {}, .Too_Large}
	message := make([]u8, len(name) + 128, input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	expected_digits, required_digits, count_digits: [20]u8
	at := copy(message, "Too many arguments for '")
	at += copy(message[at:], name)
	at += copy(message[at:], "', expected ")
	if required_count != parameter_count {
		at += copy(message[at:], render_u64(u64(required_count), required_digits[:]))
		at += copy(message[at:], "..=")
	}
	at += copy(message[at:], render_u64(u64(parameter_count), expected_digits[:]))
	at += copy(message[at:], " arguments, got ")
	at += copy(message[at:], render_u64(u64(expanded_count), count_digits[:]))
	finding := diagnostic.Message{code = "SEM015", severity = .Error, primary = node.span, message = string(message[:at])}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
