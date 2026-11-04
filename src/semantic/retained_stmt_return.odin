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
	if next == 0 && result_count > 1 {
		return retained_stmt_return_tuple(input, report, expression, first_type, result_count)
	}
	if next != 0 || result_count > 1 {
		return retained_stmt_return_values(input, report, expression, result_count)
	}
	nested := input
	nested.node, nested.expected_type = expression, first_type
	previous_messages, previous_errors := 0, 0
	previous_stopped := false
	if input.diagnostics != nil {
		previous_messages = input.diagnostics.message_count
		previous_errors = input.diagnostics.error_count
		previous_stopped = input.diagnostics.budget_stopped
	}
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return check_error}
	if operand.mode == .Map_Index || operand.mode == .Optional_Ok || operand.mode == .Optional_Ok_Pointer {
		return retained_uncovered_node(nested, report)
	}
	if result_count == 0 {
		if operand.mode == .Type || operand.mode == .No_Value || operand.mode == .Builtin ||
		   operand.mode == .Procedure_Group || operand.mode == .Generic_Record {return retained_uncovered_node(nested, report)}
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		expression_node, node_error := syntax.node(input.tree, expression)
		if node_error != .None {return .Invalid_Value}
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = expression_node.span, message = "No return values expected",
		})
	}
	if operand.mode == .Value {
		count, count_error := tuple_count(data.artifact, operand.type)
		if count_error == .None {
			if count == 1 || input.diagnostics == nil {return retained_uncovered_node(nested, report)}
			if input.diagnostics.message_count != previous_messages ||
			   input.diagnostics.error_count != previous_errors ||
			   input.diagnostics.budget_stopped != previous_stopped {
				return retained_uncovered_node(nested, report)
			}
			return retained_stmt_return_count_diagnostic(input, report, expression, result_count, count)
		}
		if count_error != .Invalid_Kind {return count_error}
	}
	_, assignment_error := retained_check_assignment(nested, operand, first_type, "return statement", false, report)
	return assignment_error
}

@(private="package")
retained_stmt_return_tuple :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, expression: syntax.Node_ID, first_type: Type_ID, result_count: int) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	result_type, result_error := procedure_result_type(data.artifact, input.enclosing_procedure)
	if result_error != .None {return result_error}
	expected_count, expected_error := tuple_count(data.artifact, result_type)
	if expected_error != .None {return expected_error}
	if expected_count != result_count {return .Invalid_Type}
	nested := input
	nested.node, nested.expected_type = expression, first_type
	previous_messages, previous_errors := 0, 0
	previous_stopped := false
	if input.diagnostics != nil {
		previous_messages = input.diagnostics.message_count
		previous_errors = input.diagnostics.error_count
		previous_stopped = input.diagnostics.budget_stopped
	}
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return check_error}
	if operand.mode != .Value && operand.mode != .Variable && operand.mode != .Constant {
		return retained_uncovered_node(nested, report)
	}
	actual_count, actual_error := tuple_count(data.artifact, operand.type)
	if actual_error == .Invalid_Kind {
		if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
		basic, basic_error := retained_basic_info(data.artifact, operand.type)
		if basic_error == .Invalid_Kind {return retained_uncovered_node(nested, report)}
		if basic_error != .None {return basic_error}
		if basic.untyped == .Uninit {return retained_uncovered_node(nested, report)}
		spelling := retained_basic_spelling(basic)
		if spelling == "" {return retained_uncovered_node(nested, report)}
		statement, statement_error := syntax.node(input.tree, input.node)
		if statement_error != .None {return .Invalid_Value}
		digits: [20]u8
		at := len(digits)
		count := result_count
		for count > 0 {
			at -= 1
			digits[at] = u8('0') + u8(count % 10)
			count /= 10
		}
		message: [128]u8
		size := copy(message[:], "Expected ")
		size += copy(message[size:], digits[at:])
		size += copy(message[size:], " return values, got 1 (")
		size += copy(message[size:], spelling)
		size += copy(message[size:], ")")
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = statement.span, message = string(message[:size]),
		})
	}
	if actual_error != .None {return actual_error}
	if operand.mode != .Value {return retained_uncovered_node(nested, report)}
	if actual_count != expected_count {
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		if input.diagnostics.message_count != previous_messages ||
		   input.diagnostics.error_count != previous_errors ||
		   input.diagnostics.budget_stopped != previous_stopped {
			return retained_uncovered_node(nested, report)
		}
		return retained_stmt_return_count_diagnostic(input, report, expression, result_count, actual_count)
	}
	for i in 0..<expected_count {
		actual, element_error := tuple_element(data.artifact, operand.type, i)
		if element_error != .None {return element_error}
		expected, expected_element_error := tuple_element(data.artifact, result_type, i)
		if expected_element_error != .None {return expected_element_error}
		equal, equal_error := types_equal(data.artifact, actual, expected)
		if equal_error != .None {return equal_error}
		if !equal {return retained_uncovered_node(nested, report)}
	}
	return .None
}

@(private="package")
retained_stmt_return_values :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, first: syntax.Node_ID, result_count: int) -> Error {
	count := 0
	for expression := first; expression != 0; {
		count += 1
		next, next_error := syntax.next_sibling(input.tree, expression)
		if next_error != .None {return .Invalid_Value}
		expression = next
	}
	if count != result_count {
		return retained_stmt_return_count_mismatch(input, report, first, result_count, count)
	}
	if result_count < 2 {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	result_type, result_error := procedure_result_type(data.artifact, input.enclosing_procedure)
	if result_error != .None {return result_error}
	tuple_size, tuple_error := tuple_count(data.artifact, result_type)
	if tuple_error != .None {return tuple_error}
	if tuple_size != result_count {return .Invalid_Type}
	operands := make([]Retained_Operand, count, input.scratch)
	if operands == nil {return .Allocation_Failed}
	defer delete(operands, input.scratch)
	nested := input
	expression := first
	for i in 0..<count {
		destination, destination_error := tuple_element(data.artifact, result_type, i)
		if destination_error != .None {return destination_error}
		nested.node, nested.expected_type = expression, destination
		operand, check_error := check_retained_expression(nested, report)
		if check_error != .None {return check_error}
		if operand.mode == .Map_Index || operand.mode == .Optional_Ok || operand.mode == .Optional_Ok_Pointer ||
		   operand.mode == .No_Value || operand.mode == .Type || operand.mode == .Builtin ||
		   operand.mode == .Procedure_Group || operand.mode == .Generic_Record {return retained_uncovered_node(nested, report)}
		if operand.mode != .Invalid {
			base, base_error := retained_underlying_type(data.artifact, operand.type)
			if base_error != .None {return base_error}
			_, operand_tuple_error := tuple_count(data.artifact, base)
			if operand_tuple_error == .None {return retained_uncovered_node(nested, report)}
			if operand_tuple_error != .Invalid_Kind {return operand_tuple_error}
		}
		operands[i] = operand
		next, next_error := syntax.next_sibling(input.tree, expression)
		if next_error != .None {return .Invalid_Value}
		expression = next
	}
	expression = first
	for i in 0..<count {
		destination, destination_error := tuple_element(data.artifact, result_type, i)
		if destination_error != .None {return destination_error}
		nested.node, nested.expected_type = expression, destination
		_, assignment_error := retained_check_assignment(nested, operands[i], destination, "return statement", false, report)
		if assignment_error != .None {return assignment_error}
		next, next_error := syntax.next_sibling(input.tree, expression)
		if next_error != .None {return .Invalid_Value}
		expression = next
	}
	return .None
}

@(private="package")
retained_stmt_return_count_mismatch :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, first: syntax.Node_ID, result_count, count: int) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	result_type := Type_ID(0)
	if result_count > 0 {
		result_error: Error
		result_type, result_error = procedure_result_type(data.artifact, input.enclosing_procedure)
		if result_error != .None {return result_error}
	}
	nested := input
	expression := first
	for index in 0..<count {
		nested.node, nested.expected_type = expression, 0
		if index < result_count {
			if result_count == 1 {
				nested.expected_type = result_type
			} else {
				element, element_error := tuple_element(data.artifact, result_type, index)
				if element_error != .None {return element_error}
				nested.expected_type = element
			}
		}
		previous_messages := input.diagnostics.message_count
		previous_errors := input.diagnostics.error_count
		previous_stopped := input.diagnostics.budget_stopped
		operand, check_error := check_retained_expression(nested, report)
		if check_error != .None {return check_error}
		if input.diagnostics.message_count != previous_messages ||
		   input.diagnostics.error_count != previous_errors ||
		   input.diagnostics.budget_stopped != previous_stopped {
			return retained_uncovered_node(nested, report)
		}
		if operand.mode != .Value && operand.mode != .Variable && operand.mode != .Constant {
			return retained_uncovered_node(nested, report)
		}
		base, base_error := retained_underlying_type(data.artifact, operand.type)
		if base_error != .None {return base_error}
		_, tuple_error := tuple_count(data.artifact, base)
		if tuple_error == .None {return retained_uncovered_node(nested, report)}
		if tuple_error != .Invalid_Kind {return tuple_error}
		next, next_error := syntax.next_sibling(input.tree, expression)
		if next_error != .None {return .Invalid_Value}
		expression = next
	}
	return retained_stmt_return_count_diagnostic(input, report, first, result_count, count)
}

@(private="package")
retained_stmt_return_count_diagnostic :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, first: syntax.Node_ID, result_count, count: int) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	statement, statement_error := syntax.node(input.tree, input.node)
	if statement_error != .None {return .Invalid_Value}
	if result_count == 0 {
		first_node, node_error := syntax.node(input.tree, first)
		if node_error != .None {return .Invalid_Value}
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = first_node.span, message = "No return values expected",
		})
	}
	message: [96]u8
	size := copy(message[:], "Expected ")
	for number, index in ([2]int{result_count, count}) {
		digits: [20]u8
		at := len(digits)
		remaining := number
		if remaining == 0 {at -= 1; digits[at] = '0'}
		for remaining > 0 {
			at -= 1
			digits[at] = u8('0') + u8(remaining % 10)
			remaining /= 10
		}
		size += copy(message[size:], digits[at:])
		if index == 0 {size += copy(message[size:], " return values, got ")}
	}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = statement.span, message = string(message[:size]),
	})
}
