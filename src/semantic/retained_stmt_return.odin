package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_stmt_return :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	if input.enclosing_procedure == 0 {return retained_uncovered_node(input, report)}
	statement, statement_error := syntax.node(input.tree, input.node)
	if statement_error != .None {return .Invalid_Value}
	operator_id, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator_id == 0 {return .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator_id)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return .Invalid_Value}
	operator, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || operator.kind != .Kw_Return {return .Invalid_Value}

	in_defer := false
	procedure_found := false
	for parent := statement.parent; parent != 0; {
		node, node_error := syntax.node(input.tree, parent)
		if node_error != .None {return .Invalid_Value}
		if node.kind == .Procedure_Expression {
			procedure_found = true
			break
		}
		if node.kind == .Defer_Statement {in_defer = true}
		parent = node.parent
	}
	if !procedure_found {return retained_uncovered_node(input, report)}
	if in_defer {
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error,
			primary = {operator.span.file, operator.span.start, operator.span.start},
			message = "'return' cannot be used within a defer statement",
		})
	}

	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	signature := artifact.types[int(input.enclosing_procedure) - 1]
	result_count := 0
	first_type := Type_ID(0)
	named_results := false
	for result in artifact.symbols {
		if result.scope != signature.results {continue}
		if result.kind != .Variable || result.type == 0 {return .Invalid_Type}
		if result_count == 0 {
			first_type = result.type
			named_results = result.name_len != 0
		}
		result_count += 1
	}
	list, list_error := syntax.next_sibling(input.tree, operator_id)
	if list_error != .None {return .Invalid_Value}
	if list == 0 {
		if result_count == 0 || named_results {return .None}
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		digits: [20]u8
		at := len(digits)
		count := result_count
		for count > 0 {
			at -= 1
			digits[at] = u8('0') + u8(count % 10)
			count /= 10
		}
		message: [64]u8
		size := copy(message[:], "Expected ")
		size += copy(message[size:], digits[at:])
		size += copy(message[size:], " return values, got 0")
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = statement.span, message = string(message[:size]),
		})
	}
	list_node, list_node_error := syntax.node(input.tree, list)
	if list_node_error != .None || list_node.kind != .Expression_List {return .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, list)
	if next_error != .None || next != 0 {return .Invalid_Value}
	expression, expression_error := syntax.first_child(input.tree, list)
	if expression_error != .None || expression == 0 {return .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, expression)
	if next_error != .None {return .Invalid_Value}
	if next != 0 || result_count > 1 {return retained_uncovered_node(input, report)}
	scalar, scalar_error := retained_stmt_scalar_expression(input.tree, expression)
	if scalar_error != .None {return scalar_error}
	if !scalar {
		uncovered := input
		uncovered.node = expression
		return retained_uncovered_node(uncovered, report)
	}
	nested := input
	nested.node, nested.expected_type = expression, first_type
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return check_error}
	if operand.mode == .Map_Index || operand.mode == .Optional_Ok || operand.mode == .Optional_Ok_Pointer {
		return retained_uncovered_node(nested, report)
	}
	if result_count == 0 {
		if operand.mode == .Type || operand.mode == .No_Value || operand.mode == .Builtin ||
		   operand.mode == .Procedure_Group {return retained_uncovered_node(nested, report)}
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		expression_node, node_error := syntax.node(input.tree, expression)
		if node_error != .None {return .Invalid_Value}
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = expression_node.span, message = "No return values expected",
		})
	}
	_, assignment_error := retained_check_assignment(nested, operand, first_type, "return statement", false, report)
	return assignment_error
}
