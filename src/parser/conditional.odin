package parser

import "../source"
import "../lexer"

@(private="package")
Conditional_Frame :: struct {
	operator, initializer, separator, condition, then_branch, else_operator: int,
	condition_start, do_start, do_operator, anchor: int,
	is_when: bool,
}

@(private="package", require_results)
conditional_value_missing :: proc "contextless" (kind: lexer.Kind) -> bool {
	return kind == .Open_Brace || kind == .Close_Brace || kind == .EOF || kind == .Kw_Do || kind == .Semicolon
}

@(private="package")
conditional_value_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	c := &frame.conditional
	c.condition_start = data.position
	frame.phase = .Conditional_Value
	data.returned = 0
	if conditional_value_missing(expression_peek(data)) {
		expression_message(data, "PAR055", "The conditional statement needs a condition.", "Write a boolean expression before the branch body.")
	} else {
		expression_push(data, 1, false, false, header_context = true)
	}
}

@(private="package")
conditional_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) {
	c := &frame.conditional
	c.is_when = kind == .Kw_When
	c.operator = expression_node(data, .Operator, data.position, data.position + 1)
	data.position += 1
	if c.is_when {
		conditional_value_start(data, frame)
	} else if expression_peek(data) == .Semicolon {
		c.separator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		conditional_value_start(data, frame)
	} else if conditional_value_missing(expression_peek(data)) {
		conditional_value_start(data, frame)
	} else {
		frame.phase = .Conditional_Initial
		statement_push(data, true, scope = frame.statement.scope)
	}
}

@(private="package")
conditional_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame, alternative: int) {
	c := &frame.conditional
	children := [?]int{c.operator, c.initializer, c.separator, c.condition, c.then_branch, c.else_operator, alternative}
	node := expression_node(data, .When_Statement if c.is_when else .If_Statement, frame.start, data.position, children[:])
	expression_finish(data, node)
}

@(private="package")
conditional_body_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, snapshot: source.Snapshot, alternative: bool) {
	c := &frame.conditional
	c.do_operator = 0
	if data.position + 1 < data.end && data.tokens[data.position].synthetic && data.tokens[data.position + 1].kind == .Open_Brace {data.position += 1}
	kind := expression_peek(data)
	scope := foreign_when_context(frame.statement.scope)
	frame.phase = .Conditional_Else if alternative else .Conditional_Then
	if alternative && (kind == .Kw_If || kind == .Kw_When) {
		if (kind == .Kw_When) != c.is_when {
			expression_message(data, "PAR058", "The alternative needs the same conditional keyword as its preceding branch.", "Use 'else if' after 'if', or 'else when' after 'when'.")
		}
		statement_push(data, scope = scope)
	} else if kind == .Open_Brace {
		statement_block_push(data, scope)
	} else if kind == .Kw_Do {
		c.do_start = data.position
		c.do_operator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		anchor := int(data.nodes[c.else_operator - 1].node.tokens.start) if alternative else frame.start
		if !alternative && c.condition != 0 {anchor = int(data.nodes[c.condition - 1].node.tokens.start)}
		c.anchor = data.position
		body_position, _ := source.locate(snapshot, data.tokens[data.position].span.start)
		anchor_position, _ := source.locate(snapshot, data.tokens[anchor].span.start)
		if body_position.line != anchor_position.line {
			expression_message(data, "PAR059", "A 'do' body must start on the same line as its condition or 'else'.", "Move the statement to that line, or use a body in braces.")
		}
		if expression_peek(data) == .EOF || expression_peek(data) == .Close_Brace {
			expression_message(data, "PAR060", "A 'do' body needs a statement.", "Write one non-empty statement after 'do'.")
			data.returned = 0
		} else {
			statement_push(data, scope = scope)
		}
	} else {
		code := "PAR058" if alternative else "PAR056"
		expression_message(data, code, "The conditional branch needs a body.", "Write a body in braces, or use 'do' followed by one statement.")
		data.returned = 0
		if kind != .Close_Brace && kind != .EOF && kind != .Kw_Else {
			statement_push(data, scope = scope)
		}
	}
}

@(private="package", require_results)
conditional_body_result :: proc(data: ^Expression_Data, frame: ^Expression_Frame) -> int {
	c := &frame.conditional
	child := data.returned
	if c.do_operator == 0 {return child}
	target := statement_policy_target(data, child)
	if target != 0 {
		kind := data.nodes[target - 1].node.kind
		if kind == .Block_Statement || kind == .Empty_Statement {
			expression_message(data, "PAR060", "A 'do' body needs one non-empty statement rather than a block.", "Remove 'do' before a block, or write a statement after it.", c.anchor)
		}
	}
	children := [?]int{c.do_operator, child}
	return expression_node(data, .Do_Body, c.do_start, data.position, children[:])
}

@(private="package", require_results)
expression_conditional_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	c := &frame.conditional
	#partial switch frame.phase {
	case .Conditional_Initial:
		initial := data.returned
		separator := kind == .Semicolon
		if separator && data.tokens[data.position].synthetic && data.position + 1 < data.end && data.tokens[data.position + 1].kind == .Open_Brace {separator = false}
		if separator {
			c.initializer = initial
			if data.tokens[data.position].synthetic {
				expression_message(data, "PAR057", "An initializer and condition need an explicit ';' between them.", "Write ';' after the initializer.")
			}
			c.separator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			conditional_value_start(data, frame)
		} else {
			if initial != 0 && data.nodes[initial - 1].node.kind == .Expression_Statement {
				c.condition = data.nodes[initial - 1].first
				data.used -= 1
				if c.condition != 0 {
					data.nodes[c.condition - 1].node.kind = .Condition
					data.nodes[c.condition - 1].parent = 0
				}
			} else {
				c.condition = initial
				expression_message(data, "PAR055", "The condition must be a value expression.", "Separate an initializer from its condition with ';'.")
			}
			conditional_body_start(data, frame, snapshot, false)
		}
		return true
	case .Conditional_Value:
		if c.condition_start < data.position {
			children := [?]int{data.returned}
			c.condition = expression_node(data, .Condition, c.condition_start, data.position, children[:])
		}
		conditional_body_start(data, frame, snapshot, false)
		return true
	case .Conditional_Then:
		c.then_branch = conditional_body_result(data, frame)
		if data.position + 1 < data.end && data.tokens[data.position].synthetic && data.tokens[data.position + 1].kind == .Kw_Else {data.position += 1}
		if expression_peek(data) == .Kw_Else {
			c.else_operator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			conditional_body_start(data, frame, snapshot, true)
		} else {
			conditional_complete(data, frame, 0)
		}
		return true
	case .Conditional_Else:
		conditional_complete(data, frame, conditional_body_result(data, frame))
		return true
	}
	return false
}
