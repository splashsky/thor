package parser

@(private="package")
descent_asm_register :: proc(state: ^Descent) {
	descent_expect(state, .Remainder, "%")
	descent_expect(state, .Identifier, "identifier")
	if state.tokens[state.position].kind == .Dot {
		descent_advance(state)
		descent_expect_after(state, .Identifier, "identifier", "register name and period for the flag")
	}
}

@(private="package", require_results)
descent_asm_operand :: proc(state: ^Descent, allow_memory: bool) -> bool {
	if state.halted || state.capacity_exceeded {return false}
	kind := state.tokens[state.position].kind
	memory := false
	shiftable := false
	valid := true
	#partial switch kind {
	case .Dot:
		descent_advance(state)
		descent_expect(state, .Identifier, "identifier")
		return false
	case .Identifier:
		shiftable = true
		descent_advance(state)
	case .Remainder:
		shiftable = true
		descent_asm_register(state)
	case .Integer, .Float, .Rune:
		descent_advance(state)
		return false
	case .Add, .Subtract, .Xor:
		descent_advance(state)
		_ = descent_asm_operand(state, false)
		return false
	case .Open_Paren:
		_ = descent_expression(state, 1)
		return false
	case .Hash:
		descent_advance(state)
		name := state.position
		spelling := descent_spelling(state, name)
		descent_expect(state, .Identifier, "identifier")
		if spelling == "pre" || spelling == "post" {
			memory = descent_asm_operand(state, allow_memory)
			if !memory {
				parts := [?]string{"Error: Expected an asm memory operand after #", spelling}
				token := state.tokens[name]
				descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
			}
		} else {valid = false}
	case .Open_Bracket:
		if allow_memory {
			memory = true
			descent_advance(state)
			base_start := state.position
			_ = descent_asm_operand(state, false)
			if state.tokens[state.position].kind == .Colon {
				if state.tokens[base_start].kind != .Remainder {
					parts := [?]string{"Error: Expected an asm register as the segment override"}
					descent_message(state, state.tokens[base_start].span, parts[:])
				} else {valid = false}
				descent_advance(state)
				_ = descent_asm_operand(state, false)
			}
			for !state.halted && !state.capacity_exceeded {
				kind = state.tokens[state.position].kind
				if kind == .Multiply || kind == .Shift_Left || kind == .Shift_Right {
					descent_advance(state)
					_ = descent_asm_operand(state, false)
				}
				kind = state.tokens[state.position].kind
				if kind != .Add && kind != .Subtract {break}
				descent_advance(state)
				_ = descent_asm_operand(state, false)
			}
			descent_expect(state, .Close_Bracket, "]")
			if state.tokens[state.position].kind == .Colon {
				descent_advance(state)
				_ = descent_type(state)
			}
			return memory
		}
	case .Open_Brace:
		if allow_memory {
			descent_advance(state)
			_ = descent_asm_operand(state, false)
			if state.tokens[state.position].kind == .Range_Half || state.tokens[state.position].kind == .Range_Full {
				descent_advance(state)
				_ = descent_asm_operand(state, false)
				if state.tokens[state.position].kind == .Comma {descent_advance(state)}
			} else {
				if state.tokens[state.position].kind == .Comma {descent_advance(state)}
				for state.tokens[state.position].kind != .Close_Brace && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
					_ = descent_asm_operand(state, false)
					if state.tokens[state.position].kind != .Comma {break}
					descent_advance(state)
				}
			}
			descent_expect(state, .Close_Brace, "}")
			if state.tokens[state.position].kind == .Colon {
				descent_advance(state)
				_ = descent_type(state)
			}
			return false
		} else {valid = false}
	case:
		valid = false
	}
	if !valid {
		token := state.tokens[state.position]
		parts := [?]string{"Syntax Error: Invalid asm operand, found '", descent_spelling(state, state.position), "'"}
		descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
		if token.kind == .EOF {state.halted = true} else {descent_advance(state)}
		return false
	}
	if state.tokens[state.position].kind == .Open_Bracket {
		state.expression_level += 1
		descent_advance(state)
		_ = descent_asm_operand(state, false)
		descent_expect(state, .Close_Bracket, "]")
		state.expression_level -= 1
	}
	if allow_memory && shiftable {
		kind = state.tokens[state.position].kind
		if kind == .Multiply || kind == .Shift_Left || kind == .Shift_Right {
			descent_advance(state)
			_ = descent_asm_operand(state, false)
		}
	}
	return memory
}

@(private="package")
descent_asm_operands :: proc(state: ^Descent) {
	for state.tokens[state.position].kind != .Semicolon && state.tokens[state.position].kind != .Close_Brace &&
	    state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
		_ = descent_asm_operand(state, true)
		if state.tokens[state.position].kind != .Comma {break}
		descent_advance(state)
	}
	if state.tokens[state.position].kind == .Semicolon {descent_advance(state)}
}

@(private="package")
descent_asm_spec :: proc(state: ^Descent) {
	descent_expect(state, .Identifier, "identifier")
	tied, typed, valued := false, false, false
	if state.tokens[state.position].kind == .Arrow {
		tied = true
		descent_advance(state)
		descent_expect(state, .Identifier, "identifier")
	}
	if state.tokens[state.position].kind == .Colon {
		typed = true
		descent_advance(state)
		_ = descent_type(state)
	}
	if state.tokens[state.position].kind == .Assign {
		valued = true
		descent_advance(state)
		if state.tokens[state.position].kind == .Identifier {
			descent_advance(state)
		} else if state.tokens[state.position].kind == .Remainder {
			descent_asm_register(state)
		} else {
			descent_error(state, state.position, "Error: Expected a register or scratch parameter")
			_ = descent_expression(state, 1)
		}
	}
	if tied && typed {
		descent_error(state, state.position, "Syntax Error: An asm specification for tied values cannot declare a type")
	} else if !tied && !typed && !valued {
		descent_error(state, state.position, "Syntax Error: An asm specification must specify at least either a type or a value if the value is not tied")
	}
	for state.tokens[state.position].kind == .Hash && !state.halted && !state.capacity_exceeded {
		descent_advance(state)
		descent_expect_after(state, .Identifier, "identifier", "hash for directive")
	}
}

@(private="package")
descent_asm_specifications :: proc(state: ^Descent) {
	descent_advance(state)
	for state.tokens[state.position].kind != .Close_Bracket && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
		if state.tokens[state.position].kind == .Identifier {
			descent_asm_spec(state)
		} else if state.tokens[state.position].kind == .Hash {
			descent_advance(state)
			name := state.position
			spelling := descent_spelling(state, name)
			descent_expect(state, .Identifier, "identifier")
			if spelling == "clobber" || spelling == "preserve" {
				_ = descent_asm_operand(state, false)
			} else if spelling != "volatile" && spelling != "align_stack" && spelling != "pure" {
				parts := [?]string{"Syntax Error: Expected #clobber, #preserve, #volatile, #align_stack, or #pure, got '", spelling, "'"}
				token := state.tokens[name]
				descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
			}
		} else {
			token := state.tokens[state.position]
			parts := [?]string{"Syntax Error: Expected am asm specification which begins with a identifier, got '", descent_spelling(state, state.position), "'"}
			descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
			descent_advance(state)
		}
		if state.tokens[state.position].kind != .Comma {break}
		descent_advance(state)
	}
	descent_expect(state, .Close_Bracket, "]")
}

@(private="package")
descent_asm_instructions :: proc(state: ^Descent) {
	for state.tokens[state.position].kind != .Close_Brace && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
		kind := state.tokens[state.position].kind
		if kind == .Semicolon {
			descent_advance(state)
		} else if kind == .Identifier || kind >= .Kw_Import && kind <= .Kw_Matrix {
			descent_advance(state)
			descent_asm_operands(state)
		} else if kind == .Dot {
			descent_advance(state)
			descent_expect(state, .Identifier, "identifier")
			descent_expect(state, .Colon, ":")
		} else if kind == .Hash {
			descent_advance(state)
			descent_expect(state, .Identifier, "identifier")
			descent_asm_operands(state)
		} else {
			token := state.tokens[state.position]
			parts := [?]string{"Syntax Error: Expected an asm instruction, got '", descent_spelling(state, state.position), "'"}
			descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
			descent_advance(state)
		}
	}
}

@(private="package", require_results)
descent_asm :: proc(state: ^Descent) -> int {
	start := state.position
	operator := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	if state.tokens[state.position].kind == .Open_Brace {
		return descent_group(state, start, operator, .Asm_Group)
	}
	parameters := descent_parameters(state, false, "asm template parameter list", false)
	arrow, results := 0, 0
	if state.tokens[state.position].kind == .Arrow {
		arrow = descent_node(state, .Operator, state.position, state.position + 1)
		descent_advance(state)
		result_start := state.position
		if state.tokens[state.position].kind == .Open_Paren {
			results = descent_parameters(state, true)
		} else if state.tokens[state.position].kind == .Not {
			marker := descent_node(state, .Operator, result_start, result_start + 1)
			descent_advance(state)
			children := [?]int{marker}
			results = descent_node(state, .Result_List, result_start, state.position, children[:])
		} else {
			result := descent_type(state)
			children := [?]int{result}
			results = descent_node(state, .Result_List, result_start, state.position, children[:])
		}
	}
	if state.tokens[state.position].synthetic {descent_advance(state)}
	body_start := state.position
	if state.tokens[state.position].kind == .Open_Bracket {
		descent_asm_specifications(state)
		if state.tokens[state.position].synthetic {descent_advance(state)}
	}
	if state.tokens[state.position].kind != .Open_Brace {
		descent_error(state, state.position, "Syntax Error: Expected a body for an asm template")
		if state.tokens[state.position].kind != .EOF {descent_advance(state)} else {state.halted = true}
	} else {
		descent_advance(state)
		descent_asm_instructions(state)
		descent_expect(state, .Close_Brace, "}")
	}
	body := descent_node(state, .Asm_Body_Region, body_start, state.position)
	children := [?]int{operator, parameters, arrow, results, body}
	return descent_node(state, .Asm_Template, start, state.position, children[:])
}
