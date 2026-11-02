package parser

import "../source"
import "../lexer"

@(private="package")
Call_Policy_Kind :: enum {Unknown, Force_Inline, Force_No_Inline, Must_Tail}

@(private="package")
Call_Policy_Frame :: struct {kind: Call_Policy_Kind, hash, name: int}

@(private="package", require_results)
call_policy_kind :: proc "contextless" (name: string) -> Call_Policy_Kind {
	switch name {
	case "force_inline": return .Force_Inline
	case "force_no_inline": return .Force_No_Inline
	case "must_tail": return .Must_Tail
	}
	return .Unknown
}

@(private="package")
call_policy_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: Call_Policy_Kind) {
	frame.call_policy.kind = kind
	frame.call_policy.hash = expression_node(data, .Operator, data.position, data.position + 1)
	frame.call_policy.name = expression_node(data, .Name, data.position + 1, data.position + 2)
	data.position += 2
}

@(private="package", require_results)
call_policy_wrapper_kind :: proc(data: ^Expression_Data, node: int, snapshot: source.Snapshot) -> Call_Policy_Kind {
	if node == 0 {return .Unknown}
	hash := data.nodes[node - 1].first
	if hash == 0 {return .Unknown}
	name := data.nodes[hash - 1].next
	if name == 0 {return .Unknown}
	view, _ := source.view(snapshot)
	span := data.nodes[name - 1].node.span
	return call_policy_kind(view.text[int(span.start):int(span.end)])
}

@(private="package", require_results)
call_policy_call_target :: proc "contextless" (data: ^Expression_Data, node: int) -> int {
	current := node
	for current != 0 {
		#partial switch data.nodes[current - 1].node.kind {
		case .Parenthesized_Expression:
			current = data.nodes[current - 1].first
		case .Call_Policy_Expression, .Checking_Expression, .Partial_Expression:
			current = directive_value(data, current)
		case .Binary_Expression, .Or_Else_Expression, .Range_Expression,
		     .Or_Return_Expression, .Or_Branch_Expression, .Dereference_Expression,
		     .Selector_Expression, .Index_Expression, .Slice_Expression,
		     .Matrix_Index_Expression, .Type_Assertion_Expression:
			current = data.nodes[current - 1].first
		case:
			return current
		}
	}
	return 0
}

@(private="package", require_results)
call_policy_statement_expression :: proc "contextless" (data: ^Expression_Data, node: int) -> int {
	if node == 0 {return 0}
	list := data.nodes[node - 1].first
	for list != 0 {
		if data.nodes[list - 1].node.kind == .Expression_List {
			return data.nodes[list - 1].first
		}
		list = data.nodes[list - 1].next
	}
	return 0
}

@(private="package", require_results)
call_policy_inner_policies :: proc(data: ^Expression_Data, node: int, snapshot: source.Snapshot) -> bit_set[Call_Policy_Kind] {
	seen: bit_set[Call_Policy_Kind]
	current := node
	for current != 0 {
		kind := data.nodes[current - 1].node.kind
		if kind == .Call_Policy_Statement || kind == .Call_Policy_Expression {
			seen += {call_policy_wrapper_kind(data, current, snapshot)}
			current = directive_value(data, current)
			continue
		}
		if kind == .Parenthesized_Expression {
			current = data.nodes[current - 1].first
			continue
		}
		if kind == .Expression_Statement {
			current = call_policy_statement_expression(data, current)
			continue
		}
		if kind == .Checking_Expression || kind == .Partial_Expression {
			current = directive_value(data, current)
			continue
		}
		if kind == .Binary_Expression || kind == .Or_Else_Expression || kind == .Range_Expression ||
		   kind == .Or_Return_Expression || kind == .Or_Branch_Expression || kind == .Dereference_Expression ||
		   kind == .Selector_Expression || kind == .Index_Expression || kind == .Slice_Expression ||
		   kind == .Matrix_Index_Expression || kind == .Type_Assertion_Expression {
			current = data.nodes[current - 1].first
			continue
		}
		if kind == .Labeled_Statement || kind == .Attributed_Declaration {
			current = statement_policy_child(data, current)
			if current == node {break}
			continue
		}
		break
	}
	return seen
}

@(private="package", require_results)
expression_call_policy_operand :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	if kind != .Hash {return false}
	policy := call_policy_kind(basic_directive_name(data, snapshot))
	if policy == .Unknown {return false}
	call_policy_start(data, frame, policy)
	frame.phase = .Call_Policy_Value
	expression_push(data, 1, false, frame.allow_ranges, header_context = frame.header_context, stop_in = frame.stop_in, constraint_operand = frame.constraint_operand, stop_hash = frame.stop_hash)
	return true
}

@(private="package", require_results)
expression_call_policy_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	if frame.phase == .Statement_Start && !frame.statement.header && kind == .Hash {
		policy := call_policy_kind(basic_directive_name(data, snapshot))
		if policy == .Unknown {return false}
		call_policy_start(data, frame, policy)
		frame.phase = .Call_Policy_Statement
		if expression_peek(data) == .EOF || expression_peek(data) == .Close_Brace || expression_peek(data) == .Kw_Case {
			data.returned = 0
		} else {statement_push(data, scope = frame.statement.scope)}
		return true
	}
	if frame.phase != .Call_Policy_Value && frame.phase != .Call_Policy_Statement {return false}
	statement := frame.phase == .Call_Policy_Statement
	d := &frame.call_policy
	value := data.returned
	seen := call_policy_inner_policies(data, value, snapshot)
	seen += {d.kind}
	point := int(data.nodes[d.hash - 1].node.tokens.start)
	if .Force_Inline in seen && .Force_No_Inline in seen {
		expression_message(data, "PAR134", "Cannot apply both '#force_inline' and '#force_no_inline' to the same call.", "Choose one inlining policy for the call.", point)
	}
	if statement {
		target := value
		for target != 0 {
			node_kind := data.nodes[target - 1].node.kind
			if node_kind == .Call_Policy_Statement {
				target = directive_value(data, target)
				continue
			}
			if node_kind == .Labeled_Statement || node_kind == .Attributed_Declaration {
				next := statement_policy_child(data, target)
				if next == target {break}
				target = next
				continue
			}
			break
		}
		valid := false
		message := "This call-policy directive must be followed by a procedure call statement."
		help := "Write a procedure call on the same line as the directive."
		if target == 0 && value == 0 {
			message = "This call-policy directive needs a procedure call or literal after it."
			help = "Write a procedure call or literal on the same line as the directive."
		} else if target != 0 {
			node := data.nodes[target - 1].node
			#partial switch node.kind {
			case .Empty_Statement:
				message = "This call-policy directive cannot be followed by a newline."
				help = "Write the procedure call on the same line as the directive."
				if !data.tokens[int(node.tokens.start)].synthetic {
					message = "This call-policy directive cannot be applied to an empty statement."
					help = "Write a procedure call after the directive."
				}
			case .Expression_Statement:
				expression := call_policy_call_target(data, call_policy_statement_expression(data, target))
				if expression != 0 && (data.nodes[expression - 1].node.kind == .Call_Expression ||
				   data.nodes[expression - 1].node.kind == .Procedure_Expression ||
				   data.nodes[expression - 1].node.kind == .Procedure_Type) {
					valid = true
				} else {
					message = "This call-policy directive must be followed by a procedure literal or call."
					help = "Write a procedure call or literal directly after the directive on the same line."
				}
			}
		}
		if !valid {
			expression_message(data, "PAR133", message, help, point)
		}
		children := [?]int{d.hash, d.name, value}
		expression_finish(data, expression_node(data, .Call_Policy_Statement, frame.start, data.position, children[:]))
	} else {
		valid := false
		if value != 0 {
			target := call_policy_call_target(data, value)
			valid = target != 0 && (data.nodes[target - 1].node.kind == .Call_Expression ||
				data.nodes[target - 1].node.kind == .Procedure_Expression ||
				data.nodes[target - 1].node.kind == .Procedure_Type)
		}
		if !valid && value != 0 {
			expression_message(data, "PAR133", "This call-policy directive must be followed by a procedure literal or call.", "Write a procedure call or literal directly after the directive on the same line.", point)
		}
		children := [?]int{d.hash, d.name, value}
		frame.left = expression_node(data, .Call_Policy_Expression, frame.start, data.position, children[:])
		frame.phase = .Tail
		frame.postfix = false
	}
	return true
}
