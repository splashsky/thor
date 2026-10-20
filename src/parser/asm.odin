package parser

import "../lexer"

// Inline assembly template and group grammar. A template is `asm` followed
// by a parenthesized parameter list, an optional `->` result list, and a
// brace body of target instructions; a group is `asm` followed directly by
// a brace list of operand expressions. Instruction text is never parsed as
// Odin: the body is retained as a token-only `Asm_Body_Region` whose
// mnemonic and encoding validation belongs to checking against the explicit
// target description. Placement (declarations versus calls) and legality of
// groups are checking obligations as well; the parser reports only
// structure: `PAR142` for template shape and signature restrictions,
// `PAR143` for group shape.

@(private="package")
Asm_Frame :: struct {
	operator, first, last: int,
}

@(private="package", require_results)
asm_after_keyword :: proc(data: ^Expression_Data) -> lexer.Kind {
	next := data.position + 1
	for next < data.end && data.tokens[next].synthetic {next += 1}
	if next >= data.end {return .EOF}
	return data.tokens[next].kind
}

@(private="package", require_results)
expression_asm_operand :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	if kind != .Kw_Asm || frame.type_context {return false}
	after := asm_after_keyword(data)
	if after == .Open_Paren {
		p := &frame.procedure
		p.operator = expression_node(data, .Operator, data.position, data.position + 1)
		for data.position < data.end && (data.tokens[data.position].kind == .Kw_Asm || data.tokens[data.position].synthetic) {data.position += 1}
		p.asm_template = true
		procedure_list_start(data, frame, false)
		return true
	}
	if after == .Open_Brace {
		a := &frame.assembly
		a.operator = expression_node(data, .Operator, data.position, data.position + 1)
		for data.position < data.end && (data.tokens[data.position].kind == .Kw_Asm || data.tokens[data.position].synthetic) {data.position += 1}
		data.position += 1
		a.first, a.last = 0, 0
		frame.phase = .Asm_Group_Next
		return true
	}
	expression_message(data, "PAR142", "An 'asm' template needs a parameter list in parentheses.", "Write 'asm(parameters) -> results' followed by a body in braces, or 'asm { operands }' for a group.")
	expression_finish(data, 0)
	return true
}

@(private="package")
asm_group_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	a := &frame.assembly
	if expression_peek(data) == .Close_Brace {
		data.position += 1
	} else {
		expression_message(data, "PAR143", "The 'asm' group needs a closing '}'.", "Close the operand list with '}'.")
	}
	if a.first == 0 {
		expression_message(data, "PAR143", "An 'asm' group needs at least one operand.", "Write an operand between '{' and '}'.")
	}
	children := [?]int{a.operator}
	group := expression_node(data, .Asm_Group, frame.start, data.position, children[:])
	if a.first != 0 {
		tail := a.operator
		for child := a.first; child != 0; child = data.nodes[child - 1].next {
			data.nodes[child - 1].parent = group
		}
		data.nodes[tail - 1].next = a.first
	}
	frame.left = group
	frame.phase = .Tail
	frame.postfix = true
}

@(private="package")
asm_group_append :: proc(data: ^Expression_Data, frame: ^Expression_Frame, entry: int) {
	a := &frame.assembly
	if entry != 0 {
		if a.first == 0 {a.first = entry} else {data.nodes[a.last - 1].next = entry}
		data.nodes[entry - 1].next = 0
		a.last = entry
	}
	kind := expression_peek(data)
	if kind == .Comma {
		data.position += 1
		frame.phase = .Asm_Group_Next
	} else if kind == .Close_Brace || kind == .EOF || kind == .Close_Bracket || kind == .Close_Paren || kind == .Kw_Case {
		asm_group_complete(data, frame)
	} else if kind == .Semicolon {
		point := data.position
		data.position += 1
		if data.tokens[point].synthetic && expression_peek(data) == .Close_Brace {
			asm_group_complete(data, frame)
		} else {
			expression_message(data, "PAR143", "Operands in an 'asm' group need a comma between them.", "Add a comma after the preceding operand.", point)
			frame.phase = .Asm_Group_Next
		}
	} else {
		expression_message(data, "PAR143", "The 'asm' group needs a comma between operands.", "Separate operands with a comma.")
		if kind == .Semicolon {data.position += 1}
		frame.phase = .Asm_Group_Next
	}
}

@(private="package", require_results)
expression_asm_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	if frame.procedure.asm_template {
		#partial switch frame.phase {
		case .Procedure_Parameter_Type:
			if kind == .Assign && frame.procedure.named {
				expression_message(data, "PAR142", "An 'asm' template parameter cannot have a default value.", "Remove the default value; only procedures allow default parameters.")
			}
		case .Procedure_After_Results:
			if kind == .Kw_Where {
				expression_message(data, "PAR142", "An 'asm' template cannot have 'where' constraints.", "Remove the constraints; the body follows the signature directly.")
			}
		}
	}
	#partial switch frame.phase {
	case .Asm_Group_Next:
		if kind == .Close_Brace || kind == .EOF || kind == .Close_Bracket || kind == .Close_Paren || kind == .Kw_Case {
			asm_group_complete(data, frame)
		} else if kind == .Comma || kind == .Semicolon || kind == .Colon || kind == .Kw_Else {
			expression_message(data, "PAR143", "An 'asm' group entry is needed here.", "Write an operand between separators.")
			data.position += 1
		} else {
			frame.phase = .Asm_Group_Value
			expression_push(data, 1, false, false)
		}
		return true
	case .Asm_Group_Value:
		asm_group_append(data, frame, data.returned)
		return true
	}
	return false
}

// Completes an `asm` template header parsed through the shared procedure
// list machinery. Defaults and `where` clauses already carry findings from
// the phase intercepts; prefixes, polymorphic names, tags, and variadic
// markers parse permissively and stay visible for checking, since the body
// region below keeps every template out of semantic input for now.
@(private="package")
asm_signature_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	p := &frame.procedure
	if data.position + 1 < data.end && data.tokens[data.position].synthetic && data.tokens[data.position + 1].kind == .Open_Brace {
		data.position += 1
	}
	body := 0
	if expression_peek(data) == .Open_Brace {
		start := data.position
		depth := 0
		for data.position < data.end {
			kind := data.tokens[data.position].kind
			if kind == .Open_Brace {depth += 1}
			if kind == .Close_Brace {depth -= 1}
			data.position += 1
			if depth == 0 {break}
		}
		if depth != 0 {
			expression_message(data, "PAR142", "The 'asm' template body needs a closing '}'.", "Close the body with '}'.")
		}
		body = expression_node(data, .Asm_Body_Region, start, data.position)
		data.result.region_count += 1
	} else {
		expression_message(data, "PAR142", "An 'asm' template needs a body in braces.", "Write the instructions in '{' and '}'.")
	}
	parts := [?]int{p.operator, p.parameters, p.arrow, p.results, p.where_clause, p.tags.list, body}
	frame.left = expression_node(data, .Asm_Template, frame.start, data.position, parts[:])
	frame.phase = .Tail
	frame.postfix = true
}
