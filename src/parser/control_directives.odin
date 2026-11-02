package parser

import "../source"
import "../lexer"

@(private="package")
Control_Directive_Kind :: enum {Unknown, Partial, Reverse}

@(private="package")
Control_Directive_Frame :: struct {kind: Control_Directive_Kind, hash, name: int}

@(private="package", require_results)
control_directive_kind :: proc "contextless" (name: string) -> Control_Directive_Kind {
	switch name {
	case "partial": return .Partial
	case "reverse": return .Reverse
	}
	return .Unknown
}

@(private="package", require_results)
control_directive_label :: proc "contextless" (data: ^Expression_Data, snapshot: source.Snapshot, start: int) -> lexer.Kind {
	if start + 2 >= data.end || data.tokens[start + 1].kind != .Identifier {return .Hash}
	view, _ := source.view(snapshot)
	span := data.tokens[start + 1].span
	policy := control_directive_kind(view.text[int(span.start):int(span.end)])
	target := data.tokens[start + 2].kind
	if (policy == .Partial && target == .Kw_Switch) || (policy == .Reverse && target == .Kw_For) {return target}
	return .Hash
}

@(private="package")
control_directive_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: Control_Directive_Kind) {
	frame.control.kind = kind
	frame.control.hash = expression_node(data, .Operator, data.position, data.position + 1)
	frame.control.name = expression_node(data, .Name, data.position + 1, data.position + 2)
	data.position += 2
}

@(private="package", require_results)
control_directive_repeated :: proc "contextless" (data: ^Expression_Data, node: int, policy: Control_Directive_Kind, snapshot: source.Snapshot) -> bool {
	view, _ := source.view(snapshot)
	current := node
	for current != 0 {
		if data.nodes[current - 1].node.kind == .Control_Directive_Statement {
			hash := data.nodes[current - 1].first
			name := data.nodes[hash - 1].next
			span := data.nodes[name - 1].node.span
			if control_directive_kind(view.text[int(span.start):int(span.end)]) == policy {return true}
		}
		child := statement_policy_child(data, current)
		if child == current {break}
		current = child
	}
	return false
}

@(private="package", require_results)
partial_expression_target :: proc "contextless" (data: ^Expression_Data, node: int) -> int {
	current := node
	for current != 0 {
		#partial switch data.nodes[current - 1].node.kind {
		case .Parenthesized_Expression: current = data.nodes[current - 1].first
		case .Partial_Expression, .Checking_Expression: current = directive_value(data, current)
		case: return current
		}
	}
	return 0
}

@(private="package", require_results)
expression_control_directive_operand :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	if kind != .Hash || control_directive_kind(basic_directive_name(data, snapshot)) != .Partial {return false}
	control_directive_start(data, frame, .Partial)
	frame.phase = .Partial_Value
	expression_push(data, 1, frame.allow_newlines, frame.allow_ranges, header_context = frame.header_context, stop_in = frame.stop_in, constraint_operand = frame.constraint_operand, stop_hash = frame.stop_hash)
	return true
}

@(private="package", require_results)
expression_control_directive_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	if frame.phase == .Statement_Start && !frame.statement.header && kind == .Hash {
		policy := control_directive_kind(basic_directive_name(data, snapshot))
		if policy == .Unknown {return false}
		control_directive_start(data, frame, policy)
		frame.phase = .Control_Statement
		if expression_peek(data) == .EOF || expression_peek(data) == .Close_Brace || expression_peek(data) == .Kw_Case {
			data.returned = 0
		} else {statement_push(data, scope = frame.statement.scope)}
		return true
	}
	if frame.phase != .Control_Statement && frame.phase != .Partial_Value {return false}
	statement := frame.phase == .Control_Statement
	d := &frame.control
	value := data.returned
	point := int(data.nodes[d.hash - 1].node.tokens.start)
	if statement {
		target := statement_policy_target(data, value)
		valid := false
		message := "Syntax Error: #partial can only be applied to a switch statement"
		help := "Write '#partial switch' followed by the switch header and cases."
		if d.kind == .Reverse {
			message = "Syntax Error: #reverse can only be applied to a 'for in' statement"
			help = "Write '#reverse for' followed by the iteration bindings, 'in', and collection."
		}
		if target != 0 {
			node := data.nodes[target - 1].node
			valid = node.kind == .Range_For_Statement if d.kind == .Reverse else node.kind == .Switch_Statement || node.kind == .Type_Switch_Statement
			if d.kind == .Partial && node.kind == .Empty_Statement {
				point = int(data.nodes[d.name - 1].node.tokens.start)
				message = "Syntax Error: #partial cannot be applied to an empty statement ';'"
				if data.tokens[int(node.tokens.start)].synthetic {message = "Syntax Error: #partial cannot be followed by a newline"}
			}
		}
		if !valid {
			expression_message(data, "PAR125", message, help, point)
			data.messages[data.result.diagnostic_count - 1].primary.end = data.messages[data.result.diagnostic_count - 1].primary.start
		}
		if valid && control_directive_repeated(data, value, d.kind, snapshot) {
			repeated := "Syntax Error: #partial already applied to a switch statement"
			if d.kind == .Reverse {repeated = "Syntax Error: #reverse already applied to a 'for in' statement"}
			expression_message(data, "PAR126", repeated, "Remove the repeated directive.", point)
			data.messages[data.result.diagnostic_count - 1].primary.end = data.messages[data.result.diagnostic_count - 1].primary.start
		}
		children := [?]int{d.hash, d.name, value}
		expression_finish(data, expression_node(data, .Control_Directive_Statement, frame.start, data.position, children[:]))
	} else {
		target := partial_expression_target(data, value)
		if target == 0 || data.nodes[target - 1].node.kind != .Composite_Expression {
			expression_message(data, "PAR127", "The '#partial' directive needs a composite literal.", "Write a composite literal after '#partial'; group it before applying an operator or selector.", point)
		}
		children := [?]int{d.hash, d.name, value}
		frame.left = expression_node(data, .Partial_Expression, frame.start, data.position, children[:])
		frame.phase = .Tail
		frame.postfix = false
	}
	return true
}
