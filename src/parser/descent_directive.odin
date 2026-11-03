package parser

import "../syntax"

@(private="package", require_results)
descent_directive_prefix :: proc(state: ^Descent) -> (int, int, string) {
	start := state.position
	hash := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	name := 0
	spelling := ""
	if state.tokens[state.position].kind == .Identifier {
		spelling = descent_spelling(state, state.position)
		name = descent_node(state, .Name, state.position, state.position + 1)
	}
	descent_expect(state, .Identifier, "identifier")
	return hash, name, spelling
}

@(private="package", require_results)
descent_directive_expression :: proc(state: ^Descent) -> int {
	start := state.position
	hash, name, spelling := descent_directive_prefix(state)
	value := 0
	node_kind := syntax.Kind.Basic_Directive
	if type_directive_kind(spelling) != .Unknown {
		value = descent_type(state)
		node_kind = .Helper_Type if spelling == "type" else .Type_Directive
	} else if checking_kind(spelling) != .Unknown {
		value = descent_expression(state, 1)
		node_kind = .Checking_Expression
	} else if spelling == "partial" {
		value = descent_expression(state, 1)
		node_kind = .Partial_Expression
	} else if call_policy_kind(spelling) != .Unknown {
		value = descent_expression(state, 8)
		node_kind = .Call_Policy_Expression
	}
	children := [?]int{hash, name, value}
	return descent_node(state, node_kind, start, state.position, children[:])
}

@(private="package", require_results)
descent_unroll :: proc(state: ^Descent, start, hash, name: int, file_scope, in_procedure: bool) -> int {
	arguments := 0
	if state.tokens[state.position].kind == .Open_Paren {
		argument_start := state.position
		level := state.expression_level
		state.expression_level = 0
		descent_advance(state)
		first, last := 0, 0
		if state.tokens[state.position].kind == .Close_Paren {descent_error(state, state.position, "Syntax Error: #unroll expected at least 1 argument, got 0")}
		for state.tokens[state.position].kind != .Close_Paren && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
			entry_start := state.position
			value := descent_expression(state, 1)
			if state.tokens[state.position].kind == .Assign {
				operator := descent_node(state, .Operator, state.position, state.position + 1)
				descent_advance(state)
				if value != 0 && state.nodes[value - 1].kind != .Identifier_Expression {
					node := state.nodes[value - 1]
					span := state.tokens[node.start].span
					if node.end > node.start {span.end = state.tokens[node.end - 1].span.end}
					parts := [?]string{"Syntax Error: Expected an identifier for 'key=value'"}
					descent_message(state, span, parts[:])
				}
				right := descent_expression(state, 1)
				children := [?]int{value, operator, right}
				value = descent_node(state, .Named_Argument, entry_start, state.position, children[:])
			}
			descent_append(state, &first, &last, value)
			if !descent_list_separator(state) {break}
			if state.position == entry_start {descent_advance(state)}
		}
		state.expression_level = level
		descent_expect_after(state, .Close_Paren, ")", "#unroll")
		arguments = descent_list(state, .Argument_List, argument_start, state.position, first)
	}
	for_start := state.position
	for_operator := 0
	if state.tokens[state.position].kind == .Kw_For {for_operator = descent_node(state, .Operator, state.position, state.position + 1)}
	descent_expect(state, .Kw_For, "for")
	names_start := state.position
	first, last, count := 0, 0, 0
	if state.tokens[state.position].kind != .Kw_In {
		for !state.halted && !state.capacity_exceeded {
			if state.tokens[state.position].kind != .Identifier {break}
			binding := descent_node(state, .Name, state.position, state.position + 1)
			descent_append(state, &first, &last, binding)
			count += 1
			descent_advance(state)
			if state.tokens[state.position].kind != .Comma {break}
			descent_advance(state)
		}
		if count != 1 && count != 2 {descent_error(state, for_start, "Syntax Error: Expected either 1 or 2 identifiers")}
	}
	names := 0
	if first != 0 {names = descent_list(state, .Name_List, names_start, state.position, first)}
	in_operator := 0
	if state.tokens[state.position].kind == .Kw_In {in_operator = descent_node(state, .Operator, state.position, state.position + 1)}
	descent_expect(state, .Kw_In, "in")
	level, allow_range := state.expression_level, state.allow_range
	state.expression_level, state.allow_range = -1, true
	value := descent_expression(state, 1)
	state.expression_level, state.allow_range = level, allow_range
	body := descent_control_body(state, file_scope, in_procedure, for_start, "the for statement")
	children := [?]int{hash, name, arguments, for_operator, names, in_operator, value, body}
	return descent_node(state, .Unroll_For_Statement, start, state.position, children[:])
}

@(private="package", require_results)
descent_directive_statement :: proc(state: ^Descent, file_scope, in_procedure: bool) -> int {
	start := state.position
	hash, name, spelling := descent_directive_prefix(state)
	if spelling == "unroll" {return descent_unroll(state, start, hash, name, file_scope, in_procedure)}
	if spelling == "assert" || spelling == "panic" {
		children := [?]int{hash, name}
		directive := descent_node(state, .Basic_Directive, start, state.position, children[:])
		call := descent_call(state, directive)
		list_children := [?]int{call}
		list := descent_node(state, .Expression_List, start, state.position, list_children[:])
		statement_children := [?]int{list}
		statement := descent_node(state, .Expression_Statement, start, state.position, statement_children[:])
		descent_separator(state)
		return statement
	}
	if checking_kind(spelling) != .Unknown || control_directive_kind(spelling) != .Unknown ||
	   call_policy_kind(spelling) != .Unknown {
		value := descent_statement(state, file_scope, in_procedure)
		node_kind := syntax.Kind.Checking_Statement
		if control_directive_kind(spelling) != .Unknown {node_kind = .Control_Directive_Statement}
		if call_policy_kind(spelling) != .Unknown {node_kind = .Call_Policy_Statement}
		if spelling == "partial" && value != 0 && state.nodes[value - 1].kind != .Switch_Statement && state.nodes[value - 1].kind != .Type_Switch_Statement {
			descent_error(state, start, "Syntax Error: #partial can only be applied to a switch statement")
		}
		if spelling == "reverse" && value != 0 && state.nodes[value - 1].kind != .Range_For_Statement {
			descent_error(state, start, "Syntax Error: #reverse can only be applied to a 'for in' statement")
		}
		children := [?]int{hash, name, value}
		return descent_node(state, node_kind, start, state.position, children[:])
	}
	token := state.tokens[start]
	parts := [?]string{"Syntax Error: Unknown tag directive used: '", spelling, "'"}
	descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
	descent_next_statement(state)
	children := [?]int{hash, name}
	return descent_node(state, .Invalid, start, state.position, children[:])
}

@(private="package", require_results)
descent_attributes :: proc(state: ^Descent, file_scope, in_procedure: bool) -> int {
	start := state.position
	first, last := 0, 0
	list_end := start
	for state.tokens[state.position].kind == .At && !state.halted && !state.capacity_exceeded {
		group_start := state.position
		operator := descent_node(state, .Operator, group_start, group_start + 1)
		descent_advance(state)
		attribute := 0
		if state.tokens[state.position].kind == .Identifier {
			attribute = descent_node(state, .Name, state.position, state.position + 1)
			descent_advance(state)
		} else {
			list_start := state.position
			descent_expect(state, .Open_Paren, "(")
			level := state.expression_level
			state.expression_level += 1
			entry_first, entry_last := 0, 0
			for state.tokens[state.position].kind != .Close_Paren && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
				entry_start := state.position
				name := 0
				if state.tokens[state.position].kind == .Identifier {name = descent_node(state, .Name, state.position, state.position + 1)}
				descent_expect(state, .Identifier, "identifier")
				equals, value := 0, 0
				if state.tokens[state.position].kind == .Assign {
					equals = descent_node(state, .Operator, state.position, state.position + 1)
					descent_advance(state)
					value_start := state.position
					range := state.allow_range
					state.allow_range = true
					value = descent_expression(state, 1)
					state.allow_range = range
					if file_scope && value != 0 {
						children := [?]int{value}
						value = descent_node(state, .Value_Region, value_start, state.position, children[:])
					}
				}
				children := [?]int{name, equals, value}
				entry := descent_node(state, .Attribute_Entry, entry_start, state.position, children[:])
				descent_append(state, &entry_first, &entry_last, entry)
				if !descent_list_separator(state) {break}
				if entry_start == state.position {descent_advance(state)}
			}
			state.expression_level = level
			descent_expect(state, .Close_Paren, ")")
			attribute = descent_list(state, .Attribute_Argument_List, list_start, state.position, entry_first)
		}
		children := [?]int{operator, attribute}
		group := descent_node(state, .Attribute_Group, group_start, state.position, children[:])
		descent_append(state, &first, &last, group)
		list_end = state.position
		if state.tokens[state.position].synthetic {descent_advance(state)}
	}
	list := descent_list(state, .Attribute_List, start, list_end, first)
	declaration := descent_statement(state, file_scope, in_procedure)
	children := [?]int{list, declaration}
	return descent_node(state, .Attributed_Declaration, start, state.position, children[:])
}
