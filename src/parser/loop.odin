package parser

import "../source"
import "../lexer"

@(private="package")
Loop_Frame :: struct {
	operator, initializer, first_separator, condition, second_separator, post, iteration: int,
	in_operator, iteration_start, do_operator, do_start, body_start: int,
}

@(private="package", require_results)
loop_body_token :: proc "contextless" (kind: lexer.Kind) -> bool {
	return kind == .Open_Brace || kind == .Kw_Do || kind == .EOF || kind == .Close_Brace
}

@(private="package", require_results)
loop_condition :: proc(data: ^Expression_Data, node: int) -> int {
	if node == 0 {return 0}
	if data.nodes[node - 1].node.kind != .Expression_Statement {
		expression_message(data, "PAR063", "The loop condition must be a value expression.", "Separate an initializer, condition, and post statement with ';'.")
		return node
	}
	condition := data.nodes[node - 1].first
	data.used -= 1
	if condition != 0 {
		data.nodes[condition - 1].node.kind = .Condition
		data.nodes[condition - 1].parent = 0
	}
	return condition
}

@(private="package")
loop_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	l := &frame.loop
	l.operator = expression_node(data, .Operator, data.position, data.position + 1)
	data.position += 1
	frame.phase = .Loop_Initial
	data.returned = 0
	if expression_peek(data) == .Kw_In {
		expression_message(data, "PAR061", "The iteration loop needs a binding before 'in'.", "Write a binding name, or '_' to discard the value.")
		l.iteration_start = data.position
		l.in_operator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		frame.phase = .Loop_Iteration
		expression_push(data, 1, false, true, header_context = true, stop_in = true)
	} else if !loop_body_token(expression_peek(data)) && expression_peek(data) != .Semicolon {
		statement_push(data, true, true, true, frame.statement.scope)
	}
}

@(private="package")
loop_body_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, snapshot: source.Snapshot) {
	l := &frame.loop
	if l.initializer != 0 && l.iteration == 0 && l.condition == 0 && l.post == 0 {
		expression_message(data, "PAR064", "A loop with an initializer needs a condition or post statement.", "Write an explicit condition such as 'true', or add a post statement.")
	}
	if data.position + 1 < data.end && data.tokens[data.position].synthetic && data.tokens[data.position + 1].kind == .Open_Brace {data.position += 1}
	frame.phase = .Loop_Body
	kind := expression_peek(data)
	if kind == .Open_Brace {
		statement_block_push(data, frame.statement.scope)
	} else if kind == .Kw_Do {
		l.do_start = data.position
		l.do_operator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		l.body_start = data.position
		anchor_token := frame.start
		if l.operator != 0 {anchor_token = int(data.nodes[l.operator - 1].node.tokens.start)}
		anchor, _ := source.locate(snapshot, data.tokens[anchor_token].span.start)
		body, _ := source.locate(snapshot, data.tokens[data.position].span.start)
		if anchor.line != body.line {
			expression_message(data, "PAR059", "A loop's 'do' body must start on the same line as 'for'.", "Move the statement to that line, or use a body in braces.")
		}
		data.returned = 0
		if expression_peek(data) == .EOF || expression_peek(data) == .Close_Brace {
			expression_message(data, "PAR060", "A 'do' body needs a statement.", "Write one non-empty statement after 'do'.")
		} else {
			statement_push(data, scope = frame.statement.scope)
		}
	} else {
		expression_message(data, "PAR065", "The loop needs a body.", "Write a body in braces, or use 'do' followed by one statement.")
		data.returned = 0
		if kind != .EOF && kind != .Close_Brace {statement_push(data, scope = frame.statement.scope)}
	}
}

@(private="package")
loop_after_condition :: proc(data: ^Expression_Data, frame: ^Expression_Frame, snapshot: source.Snapshot) {
	l := &frame.loop
	if expression_peek(data) == .Semicolon {
		if data.tokens[data.position].synthetic {
			expression_message(data, "PAR062", "The loop header needs an explicit ';' before its post statement.", "Write ';' after the condition, even when the post statement is empty.")
		}
		l.second_separator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
	} else {
		expression_message(data, "PAR062", "The loop header needs a second ';'.", "Separate the condition and post statement with ';', even when either is empty.")
	}
	if loop_body_token(expression_peek(data)) {
		loop_body_start(data, frame, snapshot)
	} else {
		frame.phase = .Loop_Post
		statement_push(data, true, false, true, frame.statement.scope)
	}
}

@(private="package", require_results)
loop_body_node :: proc(data: ^Expression_Data, frame: ^Expression_Frame) -> int {
	l := &frame.loop
	body := data.returned
	if l.do_operator != 0 {
		target := statement_policy_target(data, body)
		if target != 0 && (data.nodes[target - 1].node.kind == .Block_Statement || data.nodes[target - 1].node.kind == .Empty_Statement) {
			expression_message(data, "PAR060", "A 'do' body needs one non-empty statement rather than a block.", "Remove 'do' before a block, or write a statement after it.", l.body_start)
		}
		children := [?]int{l.do_operator, body}
		body = expression_node(data, .Do_Body, l.do_start, data.position, children[:])
	}
	return body
}

@(private="package", require_results)
expression_loop_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	l := &frame.loop
	#partial switch frame.phase {
	case .Loop_Initial:
		initial := data.returned
		if initial != 0 && data.nodes[initial - 1].node.kind == .Iteration_Clause {
			l.iteration = initial
			loop_body_start(data, frame, snapshot)
		} else if statement_header_separator(data) {
			l.initializer = initial
			if data.tokens[data.position].synthetic {
				expression_message(data, "PAR062", "The loop initializer needs an explicit ';' after it.", "Write ';' between the initializer and condition.")
			}
			l.first_separator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			if loop_body_token(expression_peek(data)) {
				expression_message(data, "PAR062", "The loop header needs a condition and second ';', or an iteration clause.", "Write a three-part header, or a binding followed by 'in' and a value.")
				loop_body_start(data, frame, snapshot)
			} else if expression_peek(data) == .Semicolon {
				loop_after_condition(data, frame, snapshot)
			} else {
				frame.phase = .Loop_Condition
				iteration := expression_peek(data) == .Identifier && data.position + 1 < data.end && (data.tokens[data.position + 1].kind == .Kw_In || data.tokens[data.position + 1].kind == .Comma)
				statement_push(data, true, iteration, true, frame.statement.scope)
			}
		} else {
			l.condition = loop_condition(data, initial)
			loop_body_start(data, frame, snapshot)
		}
		return true
	case .Loop_Condition:
		if data.returned != 0 && data.nodes[data.returned - 1].node.kind == .Iteration_Clause {
			l.iteration = data.returned
			loop_body_start(data, frame, snapshot)
		} else {
			l.condition = loop_condition(data, data.returned)
			loop_after_condition(data, frame, snapshot)
		}
		return true
	case .Loop_Post:
		l.post = data.returned
		loop_body_start(data, frame, snapshot)
		return true
	case .Loop_Iteration:
		children := [?]int{l.in_operator, data.returned}
		l.iteration = expression_node(data, .Iteration_Clause, l.iteration_start, data.position, children[:])
		loop_body_start(data, frame, snapshot)
		return true
	case .Loop_Body:
		body := loop_body_node(data, frame)
		children := [?]int{l.operator, l.initializer, l.first_separator, l.condition, l.second_separator, l.post, l.iteration, body}
		node := expression_node(data, .Range_For_Statement if l.iteration != 0 else .For_Statement, frame.start, data.position, children[:])
		expression_finish(data, node)
		return true
	}
	return false
}
