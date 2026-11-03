package parser

import "../source"
import "../syntax"

@(private="package", require_results)
descent_statement_expression :: proc(state: ^Descent, statement: int) -> int {
	if statement == 0 {return 0}
	node := state.nodes[statement - 1]
	if node.kind != .Expression_Statement || node.first == 0 {return 0}
	list := state.nodes[node.first - 1]
	if list.first == 0 {return 0}
	expression := list.first
	state.nodes[expression - 1].next = 0
	return expression
}

@(private="package", require_results)
descent_condition :: proc(state: ^Descent, expression: int, file_scope: bool) -> int {
	if expression == 0 {return 0}
	node := state.nodes[expression - 1]
	child := expression
	if file_scope {
		children := [?]int{expression}
		child = descent_node(state, .Value_Region, node.start, node.end, children[:])
	}
	children := [?]int{child}
	return descent_node(state, .Condition, node.start, node.end, children[:])
}

@(private="package", require_results)
descent_control_body :: proc(state: ^Descent, file_scope, in_procedure: bool, anchor: int, body_context: string, when_body := false) -> int {
	descent_literal_newline(state)
	if state.tokens[state.position].kind != .Kw_Do {
		if !in_procedure && !when_body {
			descent_error(state, state.position, "Syntax Error: You cannot use a block statement in the file scope")
			state.halted = true
			return descent_node(state, .Invalid, state.position, state.position)
		}
		return descent_block(state, file_scope, in_procedure)
	}
	start := state.position
	operator := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	body_start := state.position
	body := descent_statement(state, file_scope, in_procedure)
	actual := body
	for actual != 0 && (state.nodes[actual - 1].kind == .Checking_Statement || state.nodes[actual - 1].kind == .Control_Directive_Statement || state.nodes[actual - 1].kind == .Call_Policy_Statement) {
		child := state.nodes[actual - 1].first
		for child != 0 && state.nodes[child - 1].next != 0 {child = state.nodes[child - 1].next}
		actual = child
	}
	span := state.tokens[body_start].span
	if actual != 0 {
		body_node := state.nodes[actual - 1]
		span = state.tokens[body_node.start].span
		if body_node.kind == .Assignment_Statement {
			child := body_node.first
			for child != 0 && state.nodes[child - 1].kind != .Operator {child = state.nodes[child - 1].next}
			if child != 0 {span = state.tokens[state.nodes[child - 1].start].span}
		}
		if body_node.kind == .Block_Statement {
			if body_node.end > body_node.start {span.end = state.tokens[body_node.end - 1].span.end}
			parts := [?]string{"Syntax Error: Expected a normal statement rather than a block statement"}
			descent_message(state, span, parts[:])
		} else if body_node.kind == .Empty_Statement {
			parts := [?]string{"Syntax Error: Expected a non-empty statement"}
			descent_message(state, span, parts[:])
		}
	}
	location, location_error := source.locate(state.snapshot, span.start)
	anchor_location, anchor_error := source.locate(state.snapshot, state.tokens[anchor].span.start)
	if location_error == .None && anchor_error == .None && location.line != anchor_location.line {
		parts := [?]string{"Syntax Error: The body of a 'do' must be on the same line as ", body_context}
		descent_message(state, span, parts[:])
	}
	children := [?]int{operator, body}
	return descent_node(state, .Do_Body, start, state.position, children[:])
}

@(private="package", require_results)
descent_conditional :: proc(state: ^Descent, file_scope, in_procedure: bool) -> int {
	start := state.position
	kind := state.tokens[start].kind
	operator := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	if kind == .Kw_If && !in_procedure {
		descent_error(state, start, "Syntax Error: You cannot use an if statement in the file scope")
		state.halted = true
		return descent_node(state, .Invalid, start, state.position)
	}
	level := state.expression_level
	state.expression_level = -1
	initializer, separator := 0, 0
	condition_start := state.position
	expression := 0
	if kind == .Kw_If {
		if state.tokens[state.position].kind == .Semicolon {
			separator = descent_node(state, .Operator, state.position, state.position + 1)
			descent_advance(state)
			condition_start = state.position
			expression = descent_expression(state, 1)
		} else {
			statement := descent_simple_statement(state, false)
			if state.tokens[state.position].kind == .Semicolon &&
			   (!state.tokens[state.position].synthetic || state.tokens[state.position + 1].kind != .Open_Brace) {
				if state.tokens[state.position].synthetic {
					previous := state.tokens[state.previous].span
					parts := [?]string{"Syntax Error: Expected ';', got newline"}
					descent_message(state, {previous.file, previous.end, previous.end}, parts[:])
				}
				initializer = statement
				separator = descent_node(state, .Operator, state.position, state.position + 1)
				descent_advance(state)
				condition_start = state.position
				expression = descent_expression(state, 1)
			} else {
				expression = descent_statement_expression(state, statement)
				if statement != 0 && expression == 0 {
					descent_error(state, state.position, "Syntax Error: Expected 'boolean expression', found a simple statement.")
				}
			}
		}
	} else {
		expression = descent_expression(state, 1)
	}
	state.expression_level = level
	condition := descent_condition(state, expression, file_scope)
	body_context := "the if statement" if kind == .Kw_If else "then when statement"
	if kind == .Kw_When {state.when_depth += 1}
	defer if kind == .Kw_When {state.when_depth -= 1}
	body := descent_control_body(state, file_scope, in_procedure, condition_start, body_context, kind == .Kw_When)
	ignore_style := false
	if body != 0 && state.nodes[body - 1].end > state.nodes[body - 1].start {
		first, first_error := source.locate(state.snapshot, state.tokens[start].span.start)
		last, last_error := source.locate(state.snapshot, state.tokens[state.nodes[body - 1].end - 1].span.start)
		ignore_style = first_error == .None && last_error == .None && first.line == last.line
	}
	descent_literal_newline(state, ignore_style)
	alternative_operator, alternative := 0, 0
	if state.tokens[state.position].kind == .Kw_Else {
		else_start := state.position
		alternative_operator = descent_node(state, .Operator, else_start, else_start + 1)
		descent_advance(state)
		if state.tokens[state.position].kind == kind {
			alternative = descent_conditional(state, file_scope, in_procedure)
		} else if state.tokens[state.position].kind == .Open_Brace || state.tokens[state.position].kind == .Kw_Do {
			alternative = descent_control_body(state, file_scope, in_procedure, else_start, "'else'", kind == .Kw_When)
		} else {
			if kind == .Kw_If {
				descent_error(state, state.position, "Syntax Error: Expected if statement block statement")
			} else {
				descent_error(state, state.position, "Syntax Error: Expected when statement block statement")
			}
		}
	}
	children := [?]int{operator, initializer, separator, condition, body, alternative_operator, alternative}
	node_kind := syntax.Kind.If_Statement if kind == .Kw_If else syntax.Kind.When_Statement
	return descent_node(state, node_kind, start, state.position, children[:])
}

@(private="package", require_results)
descent_for :: proc(state: ^Descent, file_scope, in_procedure: bool) -> int {
	start := state.position
	operator := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	if !in_procedure {
		descent_error(state, start, "Syntax Error: You cannot use a for statement in the file scope")
		state.halted = true
		return descent_node(state, .Invalid, start, state.position)
	}
	level := state.expression_level
	state.expression_level = -1
	first, first_separator, second, second_separator, post := 0, 0, 0, 0, 0
	iteration := 0
	if state.tokens[state.position].kind != .Open_Brace && state.tokens[state.position].kind != .Kw_Do {
		if state.tokens[state.position].kind != .Semicolon && state.tokens[state.position].kind != .Kw_In {
			stop_in := state.stop_in
			state.stop_in = true
			first = descent_simple_statement(state, false)
			state.stop_in = stop_in
		}
		if state.tokens[state.position].kind == .Kw_In {
			iteration_start := state.nodes[first - 1].start if first != 0 else state.position
			if first == 0 {descent_error(state, state.position, "Syntax Error: Prefer 'for _ in' over 'for in'")}
			bindings := 0
			if first != 0 {bindings = state.nodes[first - 1].first}
			in_operator := descent_node(state, .Operator, state.position, state.position + 1)
			descent_advance(state)
			range := state.allow_range
			state.allow_range = true
			value := descent_expression(state, 1)
			state.allow_range = range
			children := [?]int{bindings, in_operator, value}
			iteration = descent_node(state, .Iteration_Clause, iteration_start, state.position, children[:])
			first = 0
		} else if state.tokens[state.position].kind == .Semicolon &&
		          (!state.tokens[state.position].synthetic || state.tokens[state.position + 1].kind != .Open_Brace) {
			if state.tokens[state.position].synthetic {
				previous := state.tokens[state.previous].span
				parts := [?]string{"Syntax Error: Expected ';', got newline"}
				descent_message(state, {previous.file, previous.end, previous.end}, parts[:])
			}
			first_separator = descent_node(state, .Operator, state.position, state.position + 1)
			descent_advance(state)
			if state.tokens[state.position].kind != .Semicolon && state.tokens[state.position].kind != .Open_Brace && state.tokens[state.position].kind != .Kw_Do {
				stop_in := state.stop_in
				state.stop_in = true
				second = descent_simple_statement(state, false)
				state.stop_in = stop_in
			}
			if state.tokens[state.position].kind == .Kw_In {
				iteration_start := state.nodes[second - 1].start if second != 0 else state.position
				bindings := 0
				if second != 0 {bindings = state.nodes[second - 1].first}
				in_operator := descent_node(state, .Operator, state.position, state.position + 1)
				descent_advance(state)
				range := state.allow_range
				state.allow_range = true
				value := descent_expression(state, 1)
				state.allow_range = range
				children := [?]int{bindings, in_operator, value}
				iteration = descent_node(state, .Iteration_Clause, iteration_start, state.position, children[:])
				second = 0
			} else if state.tokens[state.position].kind == .Semicolon && !state.tokens[state.position].synthetic {
				second_separator = descent_node(state, .Operator, state.position, state.position + 1)
				descent_advance(state)
			} else {
				token := state.tokens[state.position]
				parts := [?]string{"Syntax Error: Expected ';', got ", descent_token_text(state, state.position)}
				descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
			}
			if iteration == 0 && state.tokens[state.position].kind != .Open_Brace && state.tokens[state.position].kind != .Kw_Do && state.tokens[state.position].kind != .EOF {
				post = descent_simple_statement(state, false)
			}
		} else {
			second = first
			first = 0
		}
	}
	state.expression_level = level
	condition := descent_condition(state, descent_statement_expression(state, second), false)
	body := descent_control_body(state, file_scope, in_procedure, start, "the for statement")
	if second != 0 && condition == 0 {
		descent_error(state, state.position, "Syntax Error: Expected 'boolean expression', found a simple statement.")
	}
	if iteration != 0 {
		children := [?]int{operator, first, first_separator, iteration, body}
		return descent_node(state, .Range_For_Statement, start, state.position, children[:])
	}
	if first != 0 && condition == 0 && post == 0 {
		node := state.nodes[first - 1]
		span := state.tokens[node.start].span
		if node.end > node.start {span.end = state.tokens[node.end - 1].span.end}
		parts := [?]string{"Syntax Error: 'for init; ; {' without an explicit condition nor post statement is not allowed, please prefer something like 'for init; true; /**/{'"}
		descent_message(state, span, parts[:])
	}
	children := [?]int{operator, first, first_separator, condition, second_separator, post, body}
	return descent_node(state, .For_Statement, start, state.position, children[:])
}

@(private="package", require_results)
descent_switch :: proc(state: ^Descent, file_scope, in_procedure: bool) -> int {
	start := state.position
	operator := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	if !in_procedure {
		descent_error(state, start, "Syntax Error: You cannot use a switch statement in the file scope")
		state.halted = true
		return descent_node(state, .Invalid, start, state.position)
	}
	level := state.expression_level
	state.expression_level = -1
	initializer, separator, selector, type_clause := 0, 0, 0, 0
	if state.tokens[state.position].kind != .Open_Brace {
		if state.tokens[state.position].kind != .Kw_In {
			stop_in := state.stop_in
			state.stop_in = true
			selector = descent_simple_statement(state, false)
			state.stop_in = stop_in
		}
		if state.tokens[state.position].kind == .Kw_In {
			clause_start := state.nodes[selector - 1].start if selector != 0 else state.position
			if selector == 0 {descent_error(state, state.position, "Syntax Error: Prefer 'switch _ in' over 'switch in'")}
			bindings := 0
			if selector != 0 {bindings = state.nodes[selector - 1].first}
			in_operator := descent_node(state, .Operator, state.position, state.position + 1)
			descent_advance(state)
			value := descent_expression(state, 1)
			children := [?]int{bindings, in_operator, value}
			type_clause = descent_node(state, .Type_Switch_Clause, clause_start, state.position, children[:])
			selector = 0
		} else if state.tokens[state.position].kind == .Semicolon &&
		          (!state.tokens[state.position].synthetic || state.tokens[state.position + 1].kind != .Open_Brace) {
			if state.tokens[state.position].synthetic {
				previous := state.tokens[state.previous].span
				parts := [?]string{"Syntax Error: Expected ';', got newline"}
				descent_message(state, {previous.file, previous.end, previous.end}, parts[:])
			}
			initializer = selector
			separator = descent_node(state, .Operator, state.position, state.position + 1)
			descent_advance(state)
			selector = 0
			if state.tokens[state.position].kind != .Open_Brace {
				stop_in := state.stop_in
				state.stop_in = true
				selector = descent_simple_statement(state, false)
				state.stop_in = stop_in
			}
		}
	}
	state.expression_level = level
	if state.tokens[state.position].synthetic {descent_advance(state)}
	body_start := state.position
	descent_expect(state, .Open_Brace, "{")
	first, last := 0, 0
	for state.tokens[state.position].kind == .Kw_Case && !state.halted && !state.capacity_exceeded {
		case_start := state.position
		case_operator := descent_node(state, .Operator, case_start, case_start + 1)
		descent_advance(state)
		range := state.allow_range
		state.allow_range = type_clause == 0
		values := 0
		if state.tokens[state.position].kind != .Colon {values, _ = descent_expression_list(state, true)}
		state.allow_range = range
		colon := 0
		if state.tokens[state.position].kind == .Colon {colon = descent_node(state, .Operator, state.position, state.position + 1)}
		descent_expect(state, .Colon, ":")
		statements_start := state.position
		stmt_first, stmt_last := 0, 0
		for state.tokens[state.position].kind != .Kw_Case && state.tokens[state.position].kind != .Close_Brace && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
			before := state.position
			descent_enforce_tabs(state)
			statement := descent_statement(state, file_scope, in_procedure)
			descent_append(state, &stmt_first, &stmt_last, statement)
			if before == state.position && !descent_recovery_starter(state.tokens[state.position].kind) {descent_advance(state)}
		}
		case_body := 0
		if stmt_first != 0 {case_body = descent_list(state, .Case_Body, statements_start, state.position, stmt_first)}
		children := [?]int{case_operator, values, colon, case_body}
		clause := descent_node(state, .Case_Clause, case_start, state.position, children[:])
		descent_append(state, &first, &last, clause)
	}
	descent_expect(state, .Close_Brace, "}")
	body := descent_list(state, .Switch_Body, body_start, state.position, first)
	expression := descent_statement_expression(state, selector)
	switch_value := 0
	if expression != 0 {
		expr_node := state.nodes[expression - 1]
		children := [?]int{expression}
		switch_value = descent_node(state, .Switch_Value, expr_node.start, expr_node.end, children[:])
	}
	if type_clause != 0 {
		children := [?]int{operator, type_clause, body}
		return descent_node(state, .Type_Switch_Statement, start, state.position, children[:])
	}
	if selector != 0 && expression == 0 {descent_error(state, state.position, "Syntax Error: Expected 'switch expression', found a simple statement.")}
	children := [?]int{operator, initializer, separator, switch_value, body}
	return descent_node(state, .Switch_Statement, start, state.position, children[:])
}
