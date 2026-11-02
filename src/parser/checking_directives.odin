package parser

import "../source"
import "../lexer"

@(private="package")
Checking_Kind :: enum {Unknown, Bounds_Check, No_Bounds_Check, Type_Assert, No_Type_Assert}

@(private="package")
Checking_Frame :: struct {kind: Checking_Kind, hash, name: int}

@(private="package", require_results)
checking_kind :: proc "contextless" (name: string) -> Checking_Kind {
	switch name {
	case "bounds_check": return .Bounds_Check
	case "no_bounds_check": return .No_Bounds_Check
	case "type_assert": return .Type_Assert
	case "no_type_assert": return .No_Type_Assert
	}
	return .Unknown
}

@(private="package", require_results)
directive_value :: proc "contextless" (data: ^Expression_Data, node: int) -> int {
	hash := data.nodes[node - 1].first
	if hash == 0 {return 0}
	name := data.nodes[hash - 1].next
	return data.nodes[name - 1].next if name != 0 else 0
}

@(private="package", require_results)
statement_policy_child :: proc "contextless" (data: ^Expression_Data, node: int) -> int {
	#partial switch data.nodes[node - 1].node.kind {
	case .Checking_Statement, .Checking_Expression, .Control_Directive_Statement: return directive_value(data, node)
	case .Attributed_Declaration, .Labeled_Statement:
		first := data.nodes[node - 1].first
		return data.nodes[first - 1].next if first != 0 else 0
	}
	return node
}

@(private="package", require_results)
statement_policy_target :: proc "contextless" (data: ^Expression_Data, node: int) -> int {
	current := node
	for current != 0 {
		child := statement_policy_child(data, current)
		if child == current {return current}
		current = child
	}
	return 0
}

@(private="package", require_results)
checking_inner_policies :: proc "contextless" (data: ^Expression_Data, node: int, snapshot: source.Snapshot) -> bit_set[Checking_Kind] {
	seen: bit_set[Checking_Kind]
	view, _ := source.view(snapshot)
	current := node
	for current != 0 {
		kind := data.nodes[current - 1].node.kind
		if kind == .Checking_Statement || kind == .Checking_Expression {
			hash := data.nodes[current - 1].first
			name := data.nodes[hash - 1].next
			span := data.nodes[name - 1].node.span
			seen += {checking_kind(view.text[int(span.start):int(span.end)])}
		}
		child := statement_policy_child(data, current)
		if child == current {break}
		current = child
	}
	return seen
}

@(private="package", require_results)
checking_mutable_declaration :: proc "contextless" (data: ^Expression_Data, node: int) -> bool {
	colons := 0
	for child := data.nodes[node - 1].first; child != 0; child = data.nodes[child - 1].next {
		entry := data.nodes[child - 1].node
		if entry.kind == .Operator && data.tokens[int(entry.tokens.start)].kind == .Colon {colons += 1}
	}
	return colons < 2
}

@(private="package")
checking_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: Checking_Kind) {
	frame.checking.kind = kind
	frame.checking.hash = expression_node(data, .Operator, data.position, data.position + 1)
	frame.checking.name = expression_node(data, .Name, data.position + 1, data.position + 2)
	data.position += 2
}

@(private="package", require_results)
expression_checking_operand :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	if kind != .Hash {return false}
	policy := checking_kind(basic_directive_name(data, snapshot))
	if policy == .Unknown {return false}
	checking_start(data, frame, policy)
	frame.phase = .Checking_Value
	expression_push(data, 1, frame.allow_newlines, frame.allow_ranges, header_context = frame.header_context, stop_in = frame.stop_in, constraint_operand = frame.constraint_operand, stop_hash = frame.stop_hash)
	return true
}

@(private="package", require_results)
expression_checking_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	if frame.phase == .Statement_Start && !frame.statement.header && kind == .Hash {
		policy := checking_kind(basic_directive_name(data, snapshot))
		if policy == .Unknown {return false}
		checking_start(data, frame, policy)
		frame.phase = .Checking_Statement
		if expression_peek(data) == .EOF || expression_peek(data) == .Close_Brace || expression_peek(data) == .Kw_Case {
			data.returned = 0
		} else {statement_push(data, scope = frame.statement.scope)}
		return true
	}
	if frame.phase != .Checking_Value && frame.phase != .Checking_Statement {return false}
	statement := frame.phase == .Checking_Statement
	d := &frame.checking
	value := data.returned
	seen := checking_inner_policies(data, value, snapshot)
	point := int(data.nodes[d.name - 1].node.tokens.start)
	if d.kind in seen {
		repeated := ""
		switch d.kind {
		case .Bounds_Check: repeated = "Syntax Error: #bounds_check has been applied multiple times"
		case .No_Bounds_Check: repeated = "Syntax Error: #no_bounds_check has been applied multiple times"
		case .Type_Assert: repeated = "Syntax Error: #type_assert has been applied multiple times"
		case .No_Type_Assert: repeated = "Syntax Error: #no_type_assert has been applied multiple times"
		case .Unknown:
		}
		expression_message(data, "PAR123", repeated, "Remove the repeated checking directive.", point)
		data.messages[data.result.diagnostic_count - 1].primary.end = data.messages[data.result.diagnostic_count - 1].primary.start
	}
	opposite: Checking_Kind
	switch d.kind {
	case .Bounds_Check: opposite = .No_Bounds_Check
	case .No_Bounds_Check: opposite = .Bounds_Check
	case .Type_Assert: opposite = .No_Type_Assert
	case .No_Type_Assert: opposite = .Type_Assert
	case .Unknown:
	}
	if opposite in seen {
		message := "Syntax Error: #bounds_check and #no_bounds_check cannot be applied together"
		if d.kind == .Type_Assert || d.kind == .No_Type_Assert {message = "Syntax Error: #type_assert and #no_type_assert cannot be applied together"}
		expression_message(data, "PAR124", message, "Choose one policy for each kind of check.", point)
		data.messages[data.result.diagnostic_count - 1].primary.end = data.messages[data.result.diagnostic_count - 1].primary.start
	}
	target := statement_policy_target(data, value)
	valid := false
	message := "This checking directive needs a block, 'if', 'when', 'for', 'switch', 'return', 'defer', assignment, or variable declaration."
	help := "Put the directive directly before a permitted statement or block."
	if target != 0 {
		node := data.nodes[target - 1].node
		#partial switch node.kind {
		case .Block_Statement, .If_Statement, .When_Statement, .For_Statement, .Range_For_Statement, .Unroll_For_Statement,
		     .Switch_Statement, .Type_Switch_Statement, .Return_Statement, .Defer_Statement, .Assignment_Statement:
			valid = statement
		case .Local_Declaration, .Foreign_Value_Declaration:
			valid = statement && checking_mutable_declaration(data, target)
			message = "A checking directive can apply to a variable declaration, but not a constant declaration."
			help = "Remove the directive from the constant declaration."
		case .Empty_Statement:
			message = "A checking directive cannot apply to an empty statement."
			help = "Write a permitted statement directly after the directive."
			if data.tokens[int(node.tokens.start)].synthetic {
				message = "A checking directive cannot be followed by a newline."
				help = "Put the directive and its statement on the same line."
			}
		}
	}
	if !valid {expression_message(data, "PAR122", message, help, point)}
	children := [?]int{d.hash, d.name, value}
	node := expression_node(data, .Checking_Statement if statement else .Checking_Expression, frame.start, data.position, children[:])
	if statement {expression_finish(data, node)} else {
		frame.left = node
		frame.phase = .Tail
		frame.postfix = false
	}
	return true
}
