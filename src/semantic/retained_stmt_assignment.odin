package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_stmt_assignment :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	left, left_error := syntax.first_child(input.tree, input.node)
	if left_error != .None || left == 0 {return .Invalid_Value}
	left_node, left_node_error := syntax.node(input.tree, left)
	if left_node_error != .None || left_node.kind != .Expression_List {return .Invalid_Value}
	target, target_error := syntax.first_child(input.tree, left)
	if target_error != .None || target == 0 {return .Invalid_Value}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	target_count := 0
	variable_target := syntax.Node_ID(0)
	for target != 0 {
		_, target_node, target_node_error := retained_builtin_unparen(input.tree, target)
		if target_node_error != .None {return target_node_error}
		if target_node.span.end < target_node.span.start || target_node.span.end > u64(len(view.text)) {
			return .Invalid_Value
		}
		if target_node.kind != .Identifier_Expression ||
		   view.text[int(target_node.span.start):int(target_node.span.end)] != "_" {
			variable_target = target
		}
		target_count += 1
		target, target_error = syntax.next_sibling(input.tree, target)
		if target_error != .None {return .Invalid_Value}
	}
	operator_id, operator_error := syntax.next_sibling(input.tree, left)
	if operator_error != .None || operator_id == 0 {return .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator_id)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return .Invalid_Value}
	operator, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None {return .Invalid_Value}
	compound := operator.kind != .Assign
	if !compound {
		current, current_error := syntax.first_child(input.tree, left)
		if current_error != .None {return .Invalid_Value}
		for current != 0 {
			_, current_node, unparen_error := retained_builtin_unparen(input.tree, current)
			if unparen_error != .None {return unparen_error}
			if current_node.tokens.end == current_node.tokens.start + 1 {
				token, current_token_error := syntax.token(input.tree, current_node.tokens.start)
				if current_token_error != .None {return .Invalid_Value}
				if token.kind == .Kw_Context && !retained_body_define_context(input) {
					return retained_uncovered_node(input, report)
				}
			}
			current, current_error = syntax.next_sibling(input.tree, current)
			if current_error != .None {return .Invalid_Value}
		}
	}
	right, right_error := syntax.next_sibling(input.tree, operator_id)
	if right_error != .None || right == 0 {return .Invalid_Value}
	right_node, right_node_error := syntax.node(input.tree, right)
	if right_node_error != .None || right_node.kind != .Expression_List {return .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, right)
	if next_error != .None || next != 0 {return .Invalid_Value}
	expression, expression_error := syntax.first_child(input.tree, right)
	if expression_error != .None || expression == 0 {return .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, expression)
	if next_error != .None {return .Invalid_Value}
	if compound {
		if target_count != 1 || variable_target == 0 || next != 0 {return retained_uncovered_node(input, report)}
		return retained_stmt_compound(input, report, variable_target, expression, operator)
	}
	if next != 0 {
		first_target, first_error := syntax.first_child(input.tree, left)
		if first_error != .None || first_target == 0 {return .Invalid_Value}
		return retained_stmt_scalar_assignments(input, report, first_target, expression, target_count)
	}
	if target_count > 1 {
		first_target, first_error := syntax.first_child(input.tree, left)
		if first_error != .None || first_target == 0 {return .Invalid_Value}
		return retained_stmt_tuple_assignment(input, report, first_target, expression, target_count)
	}
	nested := input
	destination := Type_ID(0)
	immutable_using := Symbol_ID(0)
	context_name := "assignment to '_' identifier"
	if variable_target != 0 {
		target_error: Error
		destination, immutable_using, target_error = retained_stmt_local_assignment_destination(input, report, variable_target)
		if target_error != .None {return target_error}
		context_name = "assignment"
	}
	nested.node, nested.expected_type = expression, destination
	before := 0
	if input.diagnostics != nil {before = input.diagnostics.message_count}
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return check_error}
	if immutable_using != 0 {
		if input.diagnostics == nil || input.diagnostics.message_count != before || operand.mode == .Invalid {
			return retained_uncovered_node(nested, report)
		}
		silent := nested
		silent.diagnostics = nil
		_, assignment_error := retained_check_assignment(silent, operand, destination, context_name, false, report)
		if assignment_error != .None {return assignment_error}
		return retained_stmt_immutable_using_diagnostic(input, variable_target, immutable_using, report)
	}
	if operand.mode == .Map_Index || operand.mode == .Optional_Ok || operand.mode == .Optional_Ok_Pointer {
		return retained_uncovered_node(nested, report)
	}
	if variable_target != 0 && operand.mode != .Invalid {
		if readonly_error := retained_stmt_readonly_assignment(input, report, variable_target); readonly_error != .None {
			return readonly_error
		}
	}
	_, assignment_error := retained_check_assignment(nested, operand, destination, context_name, false, report)
	return assignment_error
}

@(private="package")
retained_stmt_compound :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, target, expression: syntax.Node_ID, operator: syntax.Token) -> Error {
	destination, immutable_using, target_error := retained_stmt_local_assignment_destination(input, report, target)
	if target_error != .None {return target_error}
	if immutable_using != 0 {return retained_uncovered_node(input, report)}
	nested := input
	nested.node, nested.expected_type = target, 0
	left, left_error := check_retained_expression(nested, report)
	if left_error != .None {return left_error}
	if left.mode != .Variable || left.type != destination {return retained_uncovered_node(nested, report)}
	before := 0
	if input.diagnostics != nil {before = input.diagnostics.message_count}
	result, _, binary_error := retained_compound_binary(input, report, left, target, expression, operator)
	if binary_error != .None {return binary_error}
	if result.mode == .Invalid {
		if input.diagnostics != nil && input.diagnostics.message_count > before {return .None}
		return retained_uncovered_node(input, report)
	}
	nested.node, nested.expected_type = expression, destination
	if readonly_error := retained_stmt_readonly_assignment(input, report, target); readonly_error != .None {return readonly_error}
	_, assignment_error := retained_check_assignment(nested, result, destination, "assignment operation", false, report)
	return assignment_error
}

@(private="package", require_results)
retained_stmt_readonly_assignment :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, target: syntax.Node_ID) -> Error {
	unwrapped, node, node_error := retained_builtin_unparen(input.tree, target)
	if node_error != .None {return node_error}
	name_node := node
	if node.kind == .Index_Expression {
		base, base_error := syntax.first_child(input.tree, unwrapped)
		if base_error != .None || base == 0 {return .Invalid_Value}
		name_node, base_error = syntax.node(input.tree, base)
		if base_error != .None {return .Invalid_Value}
	}
	if name_node.kind != .Identifier_Expression {return .None}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || name_node.span.end < name_node.span.start ||
	   name_node.span.end > u64(len(view.text)) {return .Invalid_Value}
	name := view.text[int(name_node.span.start):int(name_node.span.end)]
	symbol, lookup_error := retained_lookup_checked(input, name, report)
	if lookup_error == .Unresolved {return .None}
	if lookup_error != .None {return lookup_error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return .Invalid_Symbol}
	if !artifact.symbols[int(symbol) - 1].readonly_storage {return .None}
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	original, original_error := syntax.node(input.tree, target)
	if original_error != .None {return .Invalid_Value}
	prefix, suffix := "Assignment to variable '", "' marked as @(rodata) is not allowed"
	if len(name) > max(int) - len(prefix) - len(suffix) {return .Too_Large}
	message := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], name)
	at += copy(message[at:], suffix)
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = original.span, message = string(message[:at]),
	})
}

@(private="package")
retained_stmt_local_assignment_destination :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, target: syntax.Node_ID) -> (Type_ID, Symbol_ID, Error) {
	known, known_error := retained_block_local_options_known(input)
	if known_error != .None {return 0, 0, known_error}
	if !known {return 0, 0, retained_uncovered_node(input, report)}
	statement, statement_error := syntax.node(input.tree, input.node)
	if statement_error != .None {return 0, 0, .Invalid_Value}
	for parent := statement.parent; parent != 0; {
		node, node_error := syntax.node(input.tree, parent)
		if node_error != .None {return 0, 0, .Invalid_Value}
		if node.kind == .Defer_Statement {return 0, 0, retained_uncovered_node(input, report)}
		if node.kind == .Procedure_Expression {break}
		parent = node.parent
	}
	nested := input
	nested.node, nested.expected_type = target, 0
	operand, target_error := check_retained_expression(nested, report)
	if target_error != .None {return 0, 0, target_error}
	if operand.mode == .Context && operand.type != 0 {return operand.type, 0, .None}
	if operand.mode == .Variable && operand.type != 0 && operand.writable_indirect {
		return operand.type, 0, .None
	}
	if operand.mode == .Value && operand.symbol != 0 && input.lexical_body != nil {
		body := (^Retained_Lexical_Body_Data)(input.lexical_body)
		for field in body.using_fields {
			if field.symbol == operand.symbol {return operand.type, operand.symbol, .None}
		}
	}
	if operand.mode != .Variable || operand.symbol == 0 {
		return 0, 0, retained_uncovered_node(nested, report)
	}
	registered, registered_error := retained_lexical_operand(input.checker, input.scope, operand.symbol)
	if registered_error == .Unresolved {return 0, 0, retained_uncovered_node(nested, report)}
	if registered_error != .None {return 0, 0, registered_error}
	if registered.mode != .Variable || registered.type != operand.type {
		return 0, 0, retained_uncovered_node(nested, report)
	}
	return registered.type, 0, .None
}

@(private="package", require_results)
retained_stmt_immutable_using_diagnostic :: proc(input: Retained_Check_Input, target: syntax.Node_ID, symbol: Symbol_ID, report: ^Uncovered_Report) -> Error {
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	field := Retained_Lexical_Using_Field{}
	for entry in body.using_fields {
		if entry.symbol == symbol {field = entry; break}
	}
	if field.symbol == 0 || field.carrier == 0 || u64(field.carrier) > u64(len(artifact.symbols)) {
		return retained_uncovered_node(input, report)
	}
	carrier := artifact.symbols[int(field.carrier) - 1]
	signature := artifact.types[int(body.signature) - 1]
	is_parameter := false
	for parameter in artifact.symbols {
		if parameter.scope == signature.params && parameter.type == carrier.type &&
		   parameter.span == carrier.span && member_name(artifact, parameter) == member_name(artifact, carrier) {
			is_parameter = true
			break
		}
	}
	if !is_parameter || carrier.scope != body.procedure_scope {return retained_uncovered_node(input, report)}
	node, node_error := syntax.node(input.tree, target)
	view, view_error := source.view(input.snapshot)
	if node_error != .None || view_error != .None || node.kind != .Identifier_Expression ||
	   node.span.end < node.span.start || node.span.end > u64(len(view.text)) {return .Invalid_Value}
	name := view.text[int(node.span.start):int(node.span.end)]
	parameter_using := artifact.symbols[int(symbol) - 1].scope == body.procedure_scope
	prefix, suffix := "Cannot assign to '", "'"
	if !parameter_using {suffix = "' which is from a 'using' procedure parameter"}
	if len(name) > max(int) - len(prefix) - len(suffix) {return .Too_Large}
	message := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], name)
	copy(message[at:], suffix)
	primary := node.span
	notes: [1]string
	note: []u8
	if !parameter_using {
		primary.end = primary.start
		note_prefix, note_suffix := "\tSuggestion: Did you mean to pass '", "' by pointer?"
		if len(name) > max(int) - len(note_prefix) - len(note_suffix) {return .Too_Large}
		note = make([]u8, len(note_prefix) + len(name) + len(note_suffix), input.scratch)
		if note == nil {return .Allocation_Failed}
		at = copy(note, note_prefix)
		at += copy(note[at:], name)
		copy(note[at:], note_suffix)
		notes[0] = string(note)
	}
	defer delete(note, input.scratch)
	message_notes := notes[:]
	if parameter_using {message_notes = nil}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = primary,
		message = string(message), notes = message_notes,
	})
}

@(private="package")
retained_stmt_assignment_destinations :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, first: syntax.Node_ID, destinations: []Type_ID) -> Error {
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	target := first
	for i in 0..<len(destinations) {
		_, node, node_error := retained_builtin_unparen(input.tree, target)
		if node_error != .None || node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
			return .Invalid_Value
		}
		if node.kind != .Identifier_Expression || view.text[int(node.span.start):int(node.span.end)] != "_" {
			destination, immutable_using, target_error := retained_stmt_local_assignment_destination(input, report, target)
			if target_error != .None {return target_error}
			if immutable_using != 0 {return retained_uncovered_node(input, report)}
			destinations[i] = destination
		}
		next, next_error := syntax.next_sibling(input.tree, target)
		if next_error != .None {return .Invalid_Value}
		target = next
	}
	return .None
}

@(private="package")
retained_stmt_scalar_assignments :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, first_target, first: syntax.Node_ID, target_count: int) -> Error {
	if target_count < 2 {return retained_uncovered_node(input, report)}
	count := 0
	for expression := first; expression != 0; {
		count += 1
		next, next_error := syntax.next_sibling(input.tree, expression)
		if next_error != .None {return .Invalid_Value}
		expression = next
	}
	if count != target_count {return retained_uncovered_node(input, report)}
	operands := make([]Retained_Operand, count, input.scratch)
	if operands == nil {return .Allocation_Failed}
	defer delete(operands, input.scratch)
	destinations := make([]Type_ID, count, input.scratch)
	if destinations == nil {return .Allocation_Failed}
	defer delete(destinations, input.scratch)
	if target_error := retained_stmt_assignment_destinations(input, report, first_target, destinations); target_error != .None {return target_error}
	data := (^Retained_Checker_Data)(input.checker)
	nested := input
	expression := first
	for i in 0..<count {
		nested.node, nested.expected_type = expression, destinations[i]
		operand, check_error := check_retained_expression(nested, report)
		if check_error != .None {return check_error}
		if operand.mode == .Map_Index || operand.mode == .Optional_Ok || operand.mode == .Optional_Ok_Pointer ||
		   operand.mode == .No_Value || operand.mode == .Type || operand.mode == .Builtin ||
		   operand.mode == .Procedure_Group || operand.mode == .Generic_Record {return retained_uncovered_node(nested, report)}
		if operand.mode != .Invalid {
			base, base_error := retained_underlying_type(data.artifact, operand.type)
			if base_error != .None {return base_error}
			_, tuple_error := tuple_count(data.artifact, base)
			if tuple_error == .None {return retained_uncovered_node(nested, report)}
			if tuple_error != .Invalid_Kind {return tuple_error}
		}
		operands[i] = operand
		next, next_error := syntax.next_sibling(input.tree, expression)
		if next_error != .None {return .Invalid_Value}
		expression = next
	}
	expression = first
	target := first_target
	for i in 0..<count {
		nested.node, nested.expected_type = expression, destinations[i]
		context_name := "assignment to '_' identifier" if destinations[i] == 0 else "assignment"
		if destinations[i] != 0 && operands[i].mode != .Invalid {
			if readonly_error := retained_stmt_readonly_assignment(input, report, target); readonly_error != .None {
				return readonly_error
			}
		}
		_, assignment_error := retained_check_assignment(nested, operands[i], destinations[i], context_name, false, report)
		if assignment_error != .None {return assignment_error}
		next, next_error := syntax.next_sibling(input.tree, expression)
		if next_error != .None {return .Invalid_Value}
		expression = next
		target, next_error = syntax.next_sibling(input.tree, target)
		if next_error != .None {return .Invalid_Value}
	}
	return .None
}

@(private="package")
retained_stmt_tuple_assignment :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, first_target, expression: syntax.Node_ID, target_count: int) -> Error {
	destinations := make([]Type_ID, target_count, input.scratch)
	if destinations == nil {return .Allocation_Failed}
	defer delete(destinations, input.scratch)
	if target_error := retained_stmt_assignment_destinations(input, report, first_target, destinations); target_error != .None {return target_error}
	nested := input
	nested.node, nested.expected_type = expression, destinations[0]
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return check_error}
	if operand.mode != .Value {return retained_uncovered_node(nested, report)}
	data := (^Retained_Checker_Data)(input.checker)
	count, count_error := tuple_count(data.artifact, operand.type)
	if count_error == .Invalid_Kind {return retained_uncovered_node(nested, report)}
	if count_error != .None {return count_error}
	if count != target_count {return retained_uncovered_node(input, report)}
	target := first_target
	for i in 0..<count {
		element, element_error := tuple_element(data.artifact, operand.type, i)
		if element_error != .None {return element_error}
		base, base_error := retained_underlying_type(data.artifact, element)
		if base_error != .None {return base_error}
		basic, basic_error := retained_basic_info(data.artifact, base)
		if basic_error != .None && basic_error != .Invalid_Kind {return basic_error}
		if basic_error == .None && basic.untyped != .Invalid {return retained_uncovered_node(nested, report)}
		_, tuple_error := tuple_count(data.artifact, base)
		if tuple_error == .None {return retained_uncovered_node(nested, report)}
		if tuple_error != .Invalid_Kind {return tuple_error}
		if destinations[i] != 0 {
			equal, equal_error := types_equal(data.artifact, element, destinations[i])
			if equal_error != .None {return equal_error}
			if !equal {return retained_uncovered_node(nested, report)}
		}
		value := operand
		value.type, value.exact, value.symbol, value.builtin = element, 0, 0, 0
		context_name := "assignment to '_' identifier" if destinations[i] == 0 else "assignment"
		if destinations[i] != 0 {
			if readonly_error := retained_stmt_readonly_assignment(input, report, target); readonly_error != .None {
				return readonly_error
			}
		}
		_, assignment_error := retained_check_assignment(nested, value, destinations[i], context_name, false, report)
		if assignment_error != .None {return assignment_error}
		next, next_error := syntax.next_sibling(input.tree, target)
		if next_error != .None {return .Invalid_Value}
		target = next
	}
	return .None
}
