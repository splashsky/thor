package parser

import "../lexer"

@(private="package")
procedure_group_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	p := &frame.procedure
	if expression_peek(data) == .Close_Brace {
		data.position += 1
	} else {
		expression_message(data, "PAR135", "The procedure group needs a closing '}'.", "Close the entry list with '}'.")
	}
	if p.first == 0 {
		expression_message(data, "PAR135", "The procedure group needs at least one entry.", "Write a procedure name between '{' and '}'.")
	}
	children := [?]int{p.operator}
	group := expression_node(data, .Procedure_Group, frame.start, data.position, children[:])
	if p.first != 0 {
		tail := p.operator
		for child := p.first; child != 0; child = data.nodes[child - 1].next {
			data.nodes[child - 1].parent = group
		}
		data.nodes[tail - 1].next = p.first
	}
	frame.left = group
	frame.phase = .Tail
	frame.postfix = true
}

@(private="package")
procedure_group_append :: proc(data: ^Expression_Data, frame: ^Expression_Frame, entry: int) {
	p := &frame.procedure
	if entry != 0 {
		target := entry
		for data.nodes[target - 1].node.kind == .Parenthesized_Expression {
			target = data.nodes[target - 1].first
			if target == 0 {break}
		}
		if target == 0 {
			expression_message(data, "PAR136", "The procedure group entry needs a procedure name.", "Write a procedure name or qualified name.")
		} else {
			#partial switch data.nodes[target - 1].node.kind {
			case .Identifier_Expression, .Selector_Expression:
			case:
				expression_message(data, "PAR136", "The procedure group needs procedure names, not this expression.", "Write a procedure name or qualified name.")
			}
		}
		if p.last == 0 {p.first = entry} else {data.nodes[p.last - 1].next = entry}
		data.nodes[entry - 1].next = 0
		p.last = entry
	}
	kind := expression_peek(data)
	if kind == .Comma {
		data.position += 1
		frame.phase = .Procedure_Group_Next
	} else if kind == .Close_Brace || kind == .EOF || kind == .Close_Bracket || kind == .Close_Paren || kind == .Kw_Case {
		procedure_group_complete(data, frame)
	} else if kind == .Semicolon && data.tokens[data.position].synthetic {
		point := data.position
		data.position += 1
		if expression_peek(data) != .Close_Brace {
			data.position = point
			expression_message(data, "PAR135", "Entries on separate lines need a comma between them.", "Add a comma after the preceding entry.")
			data.position += 1
			frame.phase = .Procedure_Group_Next
		} else {
			procedure_group_complete(data, frame)
		}
	} else {
		expression_message(data, "PAR135", "The procedure group needs a comma between entries.", "Separate entries with a comma.")
		if kind == .Semicolon {data.position += 1}
		frame.phase = .Procedure_Group_Next
	}
}

@(private="package", require_results)
expression_procedure_group_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	#partial switch frame.phase {
	case .Procedure_Group_Next:
		if kind == .Close_Brace || kind == .EOF || kind == .Close_Bracket || kind == .Close_Paren || kind == .Kw_Case {
			procedure_group_complete(data, frame)
		} else if kind == .Comma || kind == .Semicolon || kind == .Colon || kind == .Kw_Else {
			expression_message(data, "PAR135", "A procedure group entry is needed here.", "Write a procedure name between separators.")
			data.position += 1
		} else {
			frame.phase = .Procedure_Group_Entry
			expression_push(data, 1, false, false)
		}
		return true
	case .Procedure_Group_Entry:
		procedure_group_append(data, frame, data.returned)
		return true
	}
	return false
}
