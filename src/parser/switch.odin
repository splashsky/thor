package parser

import "../lexer"

@(private="package")
Switch_Frame :: struct {
	operator, initializer, separator, value, body_start, first, last: int,
	case_start, case_operator, values_start, values_first, values_last, colon: int,
	statements_start, statements_first, statements_last, binding_start, in_operator: int,
	is_type, opened: bool,
}

@(private="package", require_results)
switch_value :: proc(data: ^Expression_Data, node: int) -> int {
	if node == 0 {return 0}
	if data.nodes[node - 1].node.kind != .Expression_Statement {
		expression_message(data, "PAR066", "The switch value must be an expression.", "Separate an initializer from the switch value with ';'.")
		return node
	}
	value := data.nodes[node - 1].first
	data.used -= 1
	if value != 0 {
		data.nodes[value - 1].node.kind = .Switch_Value
		data.nodes[value - 1].parent = 0
	}
	return value
}

@(private="package")
switch_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	s := &frame.switch_statement
	s.operator = expression_node(data, .Operator, data.position, data.position + 1)
	data.position += 1
	frame.phase = .Switch_Initial
	data.returned = 0
	kind := expression_peek(data)
	if kind == .Kw_In {
		expression_message(data, "PAR067", "The type switch needs a binding before 'in'.", "Write a binding name, or '_' to discard the value.")
		s.binding_start = data.position
		s.in_operator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		frame.phase = .Switch_Binding_Value
		expression_push(data, 1, false, false, header_context = true, stop_in = true)
	} else if kind == .Semicolon {
		expression_message(data, "PAR066", "The switch initializer cannot be empty before ';'.", "Write an initializer, or remove the leading ';'.")
	} else if kind != .Open_Brace && kind != .Close_Brace && kind != .EOF {
		statement_push(data, true, true, true, frame.statement.scope)
	}
}

@(private="package")
switch_body_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	s := &frame.switch_statement
	if data.position < data.end && data.tokens[data.position].synthetic {data.position += 1}
	s.body_start = data.position
	s.opened = expression_peek(data) == .Open_Brace
	if s.opened {
		data.position += 1
	} else {
		expression_message(data, "PAR069", "The switch needs a body in braces.", "Write '{' followed by case clauses and a closing '}'.")
	}
	frame.phase = .Switch_Next
}

@(private="package")
switch_append :: proc(data: ^Expression_Data, frame: ^Expression_Frame, node: int) {
	if node == 0 {return}
	s := &frame.switch_statement
	if s.last == 0 {s.first = node} else {data.nodes[s.last - 1].next = node}
	s.last = node
}

@(private="package")
switch_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	s := &frame.switch_statement
	body := 0
	if s.opened || s.first != 0 {body = expression_list_node(data, .Switch_Body, s.body_start, data.position, s.first)}
	children := [?]int{s.operator, s.initializer, s.separator, s.value, body}
	node := expression_node(data, .Type_Switch_Statement if s.is_type else .Switch_Statement, frame.start, data.position, children[:])
	expression_finish(data, node)
}

@(private="package")
switch_case_body_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	s := &frame.switch_statement
	if expression_peek(data) != .Colon {
		expression_message(data, "PAR068", "The case clause needs ':' before its statements.", "Write ':' after the case values, or immediately after 'case' for a default clause.")
		if expression_peek(data) == .Range_Half || expression_peek(data) == .Range_Full {
			start := data.position
			depth := 0
			for data.position < data.end {
				kind := expression_peek(data)
				if kind == .Kw_Case || kind == .Close_Brace || (kind == .Colon && depth == 0) {break}
				if kind == .Open_Paren || kind == .Open_Bracket {depth += 1}
				if (kind == .Close_Paren || kind == .Close_Bracket) && depth > 0 {depth -= 1}
				data.position += 1
			}
			invalid := expression_node(data, .Invalid, start, data.position)
			if s.values_last == 0 {s.values_first = invalid} else {data.nodes[s.values_last - 1].next = invalid}
			s.values_last = invalid
		}
	}
	if expression_peek(data) == .Colon {
		s.colon = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
	}
	s.statements_start = data.position
	frame.phase = .Switch_Body_Next
}

@(private="package")
switch_case_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	s := &frame.switch_statement
	values, body := 0, 0
	if s.values_first != 0 {
		end := s.statements_start
		if s.colon != 0 {end = int(data.nodes[s.colon - 1].node.tokens.start)}
		values = expression_list_node(data, .Expression_List, s.values_start, end, s.values_first)
	}
	if s.statements_first != 0 {
		body = expression_list_node(data, .Case_Body, s.statements_start, data.position, s.statements_first)
	}
	children := [?]int{s.case_operator, values, s.colon, body}
	node := expression_node(data, .Case_Clause, s.case_start, data.position, children[:])
	switch_append(data, frame, node)
	frame.phase = .Switch_Next
}

@(private="package", require_results)
expression_switch_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	s := &frame.switch_statement
	#partial switch frame.phase {
	case .Switch_Initial:
		initial := data.returned
		if initial != 0 && data.nodes[initial - 1].node.kind == .Iteration_Clause {
			s.is_type, s.value = true, initial
			data.nodes[initial - 1].node.kind = .Type_Switch_Clause
			switch_body_start(data, frame)
		} else if statement_header_separator(data) {
			s.initializer = initial
			if data.tokens[data.position].synthetic {
				expression_message(data, "PAR057", "A switch initializer and value need an explicit ';' between them.", "Write ';' after the initializer.")
			}
			s.separator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			if expression_peek(data) == .Open_Brace {
				switch_body_start(data, frame)
			} else {
				frame.phase = .Switch_Value
				statement_push(data, true, false, true, frame.statement.scope)
			}
		} else {
			s.value = switch_value(data, initial)
			switch_body_start(data, frame)
		}
		return true
	case .Switch_Value:
		s.value = switch_value(data, data.returned)
		switch_body_start(data, frame)
		return true
	case .Switch_Binding_Value:
		children := [?]int{s.in_operator, data.returned}
		s.value = expression_node(data, .Type_Switch_Clause, s.binding_start, data.position, children[:])
		s.is_type = true
		switch_body_start(data, frame)
		return true
	case .Switch_Next:
		if kind == .Close_Brace || kind == .EOF {
			if s.opened {
				if kind == .Close_Brace {data.position += 1} else {
					expression_message(data, "PAR071", "The switch body needs a closing '}'.", "Close the switch after its final case clause.")
				}
			}
			switch_complete(data, frame)
		} else if data.tokens[data.position].synthetic {
			data.position += 1
		} else if kind == .Kw_Case {
			s.case_start = data.position
			s.case_operator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			s.values_start = data.position
			s.values_first, s.values_last, s.colon = 0, 0, 0
			s.statements_first, s.statements_last = 0, 0
			if expression_peek(data) == .Colon {
				switch_case_body_start(data, frame)
			} else {
				frame.phase = .Switch_Case_Value
				expression_push(data, 1, false, !s.is_type)
			}
		} else {
			expression_message(data, "PAR070", "Only case clauses can appear directly inside a switch body.", "Start a clause with 'case', or move the statement into a case body.")
			frame.phase = .Switch_Recovery
			statement_push(data, scope = frame.statement.scope)
		}
		return true
	case .Switch_Case_Value:
		item := data.returned
		if item != 0 {
			if s.values_last == 0 {s.values_first = item} else {data.nodes[s.values_last - 1].next = item}
			s.values_last = item
		}
		if kind == .Comma {
			data.position += 1
			expression_push(data, 1, false, !s.is_type)
		} else {
			switch_case_body_start(data, frame)
		}
		return true
	case .Switch_Body_Next:
		if kind == .Kw_Case || kind == .Close_Brace || kind == .EOF {
			switch_case_complete(data, frame)
		} else if data.tokens[data.position].synthetic {
			data.position += 1
		} else {
			frame.phase = .Switch_Body_Append
			statement_push(data, scope = frame.statement.scope)
		}
		return true
	case .Switch_Body_Append:
		item := data.returned
		if item != 0 {
			if s.statements_last == 0 {s.statements_first = item} else {data.nodes[s.statements_last - 1].next = item}
			s.statements_last = item
		}
		frame.phase = .Switch_Body_Next
		return true
	case .Switch_Recovery:
		switch_append(data, frame, data.returned)
		frame.phase = .Switch_Next
		return true
	}
	return false
}
