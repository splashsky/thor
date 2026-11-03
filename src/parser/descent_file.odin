package parser

import "../syntax"

import "../lexer"
import "../source"

@(private="package", require_results)
descent_spelling :: proc(state: ^Descent, index: int) -> string {
	view, error := source.view(state.snapshot)
	if error != .None {return ""}
	span := state.tokens[index].span
	return view.text[int(span.start):int(span.end)]
}

@(private="package")
vet_tag_trim :: proc(text: string) -> string {
	start, end := 0, len(text)
	for end > 0 && (text[end - 1] == ' ' || text[end - 1] == '\t' || text[end - 1] == '\r' || text[end - 1] == '\n') {end -= 1}
	for end > 0 && text[end - 1] == 0 {end -= 1}
	for start < end && (text[start] == ' ' || text[start] == '\t' || text[start] == '\r' || text[start] == '\n') {start += 1}
	return text[start:end]
}

@(private="package")
descent_vet_tag :: proc(state: ^Descent, index: int) {
	text := descent_spelling(state, index)
	if len(text) < 2 || text[:2] != "#+" {return}
	text = vet_tag_trim(text[2:])
	if len(text) < len("vet") || text[:len("vet")] != "vet" {return}
	rest := text[len("vet"):]
	span := state.tokens[index].span
	span.end = span.start
	if len(rest) > 0 && rest[0] != ' ' && vet_tag_trim(rest) != "" {
		descent_message(state, span, []string{"Syntax Error: Expected a space after #+vet"})
		return
	}
	rest = vet_tag_trim(rest)
	if rest == "" {state.options.vet_deprecated = true; return}
	for rest != "" {
		count := lexer.vet_tag_token_length(rest)
		word := vet_tag_trim(rest[:count])
		rest = vet_tag_trim(rest[count:])
		if word == "" {return}
		enabled := true
		if word[0] == '!' {
			enabled = false
			word = word[1:]
			if word == "" {
				descent_message(state, span, []string{"Syntax Error: Expected a vet flag name after '!'"})
				return
			}
		}
		switch word {
		case "style": state.options.vet_style = enabled
		case "semicolon": state.options.vet_semicolon = enabled
		case "tabs": state.options.vet_tabs = enabled
		case "deprecated": state.options.vet_deprecated = enabled
		case "unused", "unused-variables", "unused-imports", "unused-procedures",
		     "shadowing", "using-stmt", "using-param", "cast", "explicit-allocators", "when-shadowing":
		case:
			descent_message(state, span, []string{"Syntax Error: Invalid vet flag name: ", word})
			for note in ([?]string{
				"\tExpected one of the following", "\tunused", "\tunused-variables", "\tunused-imports",
				"\tunused-procedures", "\tshadowing", "\tusing-stmt", "\tusing-param", "\tstyle",
				"\textra", "\tsemicolon", "\tdeprecated", "\tcast", "\ttabs",
				"\texplicit-allocators", "\twhen-shadowing",
			}) {
				descent_note(state, []string{note})
			}
			return
		}
	}
}

@(private="package")
descent_expect_after :: proc(state: ^Descent, expected: lexer.Kind, spelling, after: string, code := "PAR147") {
	if state.halted || state.capacity_exceeded {return}
	token := state.tokens[state.position]
	previous := state.tokens[state.previous]
	if token.kind != expected {
		point := source.Span{token.span.file, token.span.start, token.span.start}
		parts := [?]string{"Syntax Error: Expected '", spelling, "' after ", after, ", got '", descent_token_text(state, state.position), "'"}
		descent_message(state, point, parts[:])
		if state.last_published {state.messages[state.message_count - 1].code = "PAR148" if token.synthetic else code}
		if token.synthetic {
			descent_advance(state)
			if state.tokens[state.position].kind == .EOF {
				eof := state.tokens[state.position].span
				descent_message(state, eof, []string{"Syntax Error: Token is EOF"})
			}
		}
	}
	descent_advance(state)
	if state.options.vet_style && previous.kind == .Comma {
		before, before_error := source.locate(state.snapshot, previous.span.start)
		current, current_error := source.locate(state.snapshot, token.span.start)
		if before_error == .None && current_error == .None && before.line == current.line {
			comma_point := source.Span{previous.span.file, previous.span.start, previous.span.start}
			parts := [?]string{"Syntax Error: No need for a trailing comma followed by a ", spelling, " on the same line"}
			descent_message(state, comma_point, parts[:])
		}
	}
}

@(private="package", require_results)
descent_starts_expression :: proc "contextless" (kind: lexer.Kind) -> bool {
	if expression_literal(kind) || expression_unary(kind) {return true}
	#partial switch kind {
	case .Identifier, .Kw_Context, .Kw_Typeid, .Open_Paren, .Open_Bracket, .Open_Brace, .Dot, .Pointer, .Dollar, .Increment, .Decrement,
	     .Kw_Proc, .Kw_Struct, .Kw_Union, .Kw_Enum, .Kw_Bit_Set, .Kw_Bit_Field,
	     .Kw_Map, .Kw_Matrix, .Kw_Distinct, .Kw_Cast, .Kw_Transmute, .Kw_Asm, .Hash:
		return true
	}
	return false
}

@(private="package", require_results)
descent_expression_list :: proc(state: ^Descent, required := false, allow_trailing := false, lhs := false) -> (int, int) {
	start := state.position
	first, last, count := 0, 0, 0
	need := required
	for (need || descent_starts_expression(state.tokens[state.position].kind)) && !state.halted && !state.capacity_exceeded {
		item_start := state.position
		node := descent_expression(state, 1, lhs)
		if node == 0 {node = descent_node(state, .Invalid, item_start, state.position)}
		descent_append(state, &first, &last, node)
		count += 1
		if state.tokens[state.position].kind != .Comma {break}
		descent_advance(state)
		if allow_trailing && (state.tokens[state.position].kind == .Close_Brace || state.tokens[state.position].kind == .Semicolon) {break}
		need = true
	}
	if count == 0 {return 0, 0}
	return descent_list(state, .Expression_List, start, state.position, first), count
}

@(private="package", require_results)
descent_import :: proc(state: ^Descent, in_procedure: bool) -> int {
	start := state.position
	descent_advance(state)
	name := 0
	name_position := state.position
	if state.tokens[state.position].kind == .Identifier {
		name = descent_node(state, .Name, state.position, state.position + 1)
		descent_advance(state)
	}
	path_start := state.position
	path := 0
	has_path := is_import_string(state.tokens[state.position].kind)
	if has_path {
		path = descent_node(state, .Literal_Expression, state.position, state.position + 1)
		descent_advance(state)
		origin := int(state.tokens[path_start].origin)
		if origin < len(state.raw) && state.raw[origin].malformed {descent_literal_finding(state, path_start)}
	} else {
		descent_expect_after(state, .String, "string", "import")
	}
	if in_procedure {
		descent_error(state, name_position, "Syntax Error: Cannot use 'import' within a procedure. This must be done at the file scope")
	}
	if state.when_depth > 0 {
		descent_error(state, name_position, "Syntax Error: Cannot use 'import' within a 'when' statement. Prefer using the file suffixes (e.g. foo_windows.odin) or '#+build' tags")
	}
	path_children := [?]int{path}
	region := descent_node(state, .Value_Region, path_start, state.position, path_children[:])
	children := [?]int{name, region}
	node := descent_node(state, .Import_Declaration, start, state.position, children[:])
	descent_separator(state)
	if !in_procedure && !state.halted {
		descent_import_path(state, start, path_start + int(has_path), path_start, has_path, state.when_depth > 0)
	}
	return node
}

@(private="package", require_results)
descent_assignment :: proc "contextless" (kind: lexer.Kind) -> bool {
	#partial switch kind {
	case .Assign, .Add_Assign, .Subtract_Assign, .Multiply_Assign, .Divide_Assign,
	     .Remainder_Assign, .Modulo_Assign, .And_Assign, .Or_Assign, .Xor_Assign,
	     .And_Not_Assign, .Shift_Left_Assign, .Shift_Right_Assign, .Logical_And_Assign, .Logical_Or_Assign:
		return true
	}
	return false
}

@(private="package", require_results)
descent_count_text :: proc "contextless" (value: int, storage: ^[24]u8) -> string {
	at := len(storage^)
	n := value
	for {
		at -= 1
		storage[at] = u8(n % 10) + '0'
		n /= 10
		if n == 0 {break}
	}
	return string(storage[at:])
}

@(private="package", require_results)
descent_simple_statement :: proc(state: ^Descent, file_scope: bool, bad_declaration: ^bool = nil) -> int {
	start := state.position
	left, left_count := descent_expression_list(state, true, lhs = true)
	if left == 0 {return 0}
	kind := state.tokens[state.position].kind
	if kind == .Colon {
		colon := descent_node(state, .Operator, state.position, state.position + 1)
		descent_advance(state)
		first := state.nodes[left - 1].first
		for child := first; child != 0; child = state.nodes[child - 1].next {
			node := &state.nodes[child - 1]
			if node.kind == .Identifier_Expression && state.tokens[node.start].kind == .Identifier {node.kind = .Name}
		}
		type_start := state.position
		type_node := 0
		type_kind := state.tokens[state.position].kind
		if type_kind != .Colon && type_kind != .Assign &&
		   (!expression_unary(type_kind) || type_kind == .Multiply) &&
		   descent_starts_expression(type_kind) {
			type_node = descent_optional_type(state)
		}
		initializer := 0
		value_start := state.position
		values, value_count := 0, 0
		if state.tokens[state.position].kind == .Colon || state.tokens[state.position].kind == .Assign {
			initializer_kind := state.tokens[state.position].kind
			initializer = descent_node(state, .Operator, state.position, state.position + 1)
			descent_advance(state)
			value_start = state.position
			values, value_count = descent_expression_list(state, true)
			if value_count > left_count {
				descent_error(state, state.position, "Syntax Error: Too many values on the right hand side of the declaration")
			} else if value_count < left_count && initializer_kind == .Colon {
				descent_error(state, state.position, "Syntax Error: All constant declarations must be defined")
			} else if value_count == 0 {
				descent_error(state, state.position, "Syntax Error: Expected an expression for this declaration")
			}
			if file_scope && values != 0 && value_count != left_count {
				first_value := state.nodes[values - 1].first
				if first_value != 0 {
					span := descent_expression_span(state, first_value)
					left_text, value_text: [24]u8
					parts := [?]string{
						"Syntax Error: Expected ", descent_count_text(left_count, &left_text),
						" expressions on the right hand side, got ", descent_count_text(value_count, &value_text),
						" \n\tNote: Global declarations do not allow for multi-valued expressions",
					}
					descent_message(state, span, parts[:])
				}
			}
		} else if type_node == 0 {
			descent_error(state, state.position, "Syntax Error: Missing variable type or initialization")
		}
		if bad_declaration != nil && type_node == 0 && value_count == 0 {bad_declaration^ = true}
		if file_scope && !state.foreign_scope {
			first_child := first
			last_child := first
			for last_child != 0 && state.nodes[last_child - 1].next != 0 {last_child = state.nodes[last_child - 1].next}
			if type_node != 0 {
				type_children := [?]int{type_node}
				region := descent_node(state, .Type_Region, type_start, state.nodes[type_node - 1].end, type_children[:])
				descent_append(state, &first_child, &last_child, region)
			}
			if values != 0 {
				value_children := [?]int{values}
				region := descent_node(state, .Value_Region, value_start, state.position, value_children[:])
				descent_append(state, &first_child, &last_child, region)
			}
			declaration := descent_list(state, .Value_Declaration, start, state.position, first_child)
			if state.expression_level >= 0 && (type_node != 0 || values != 0) {descent_separator(state)}
			return declaration
		}
		state.nodes[left - 1].kind = .Name_List
		type_child := type_node
		children := [?]int{left, colon, type_child, initializer, values}
		node_kind := syntax.Kind.Foreign_Value_Declaration if state.foreign_scope else syntax.Kind.Local_Declaration
		declaration := descent_node(state, node_kind, start, state.position, children[:])
		if state.expression_level >= 0 && (type_node != 0 || values != 0) {descent_separator(state)}
		return declaration
	}
	if descent_assignment(kind) {
		if file_scope {
			descent_error(state, state.position, "Syntax Error: You cannot use a simple statement in the file scope")
			return descent_node(state, .Invalid, start, state.position)
		}
		operator := descent_node(state, .Operator, state.position, state.position + 1)
		descent_advance(state)
		right, _ := descent_expression_list(state, true)
		children := [?]int{left, operator, right}
		return descent_node(state, .Assignment_Statement, start, state.position, children[:])
	}
	if left_count > 1 && !(state.stop_in && kind == .Kw_In && state.expression_level < 0) {
		descent_error(state, state.position, "Syntax Error: Expected 1 expression")
	}
	children := [?]int{left}
	return descent_node(state, .Expression_Statement, start, state.position, children[:])
}

@(private="package", require_results)
descent_block :: proc(state: ^Descent, file_scope, in_procedure: bool) -> int {
	start := state.position
	descent_expect(state, .Open_Brace, "{")
	first, last := 0, 0
	for state.tokens[state.position].kind != .Kw_Case && state.tokens[state.position].kind != .Close_Brace && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
		before := state.position
		descent_enforce_tabs(state)
		child := descent_statement(state, file_scope, in_procedure)
		descent_append(state, &first, &last, child)
		if state.position == before && state.tokens[state.position].kind != .EOF && !descent_recovery_starter(state.tokens[state.position].kind) {
			descent_advance(state)
		}
	}
	descent_expect(state, .Close_Brace, "}")
	return descent_list(state, .Block_Statement, start, state.position, first)
}

@(private="package", require_results)
descent_statement :: proc(state: ^Descent, file_scope, in_procedure: bool) -> int {
	start := state.position
	kind := state.tokens[start].kind
	#partial switch kind {
	case .Kw_Import:
		return descent_import(state, in_procedure)
	case .Kw_Foreign:
		return descent_foreign(state, file_scope, in_procedure)
	case .Kw_Using:
		return descent_using(state, file_scope, in_procedure)
	case .At:
		return descent_attributes(state, file_scope, in_procedure)
	case .Hash:
		return descent_directive_statement(state, file_scope, in_procedure)
	case .Kw_If, .Kw_When:
		return descent_conditional(state, file_scope, in_procedure)
	case .Kw_For:
		return descent_for(state, file_scope, in_procedure)
	case .Kw_Switch:
		return descent_switch(state, file_scope, in_procedure)
	case .File_Tag:
		descent_error(state, start, "Syntax Error: Lines starting with #+ (file tags) are only allowed before the package line.")
		if state.last_published {state.messages[state.message_count - 1].code = "PAR141"}
		state.halted = true
		return descent_node(state, .Invalid, start, state.position)
	case .Kw_Else:
		descent_advance(state)
		descent_error(state, start, "Syntax Error: 'else' unattached to an 'if' statement")
		if state.tokens[state.position].kind == .Kw_If || state.tokens[state.position].kind == .Kw_When {
			return descent_conditional(state, file_scope, in_procedure)
		}
		if state.tokens[state.position].kind == .Open_Brace {return descent_block(state, file_scope, in_procedure)}
		if state.tokens[state.position].kind == .Kw_Do {
			return descent_control_body(state, file_scope, in_procedure, start, "the for statement")
		}
		descent_next_statement(state)
		return descent_node(state, .Invalid, start, state.position)
	case .Kw_Defer:
		operator := descent_node(state, .Operator, start, start + 1)
		descent_advance(state)
		if !in_procedure {
			descent_error(state, start, "Syntax Error: You cannot use a defer statement in the file scope")
			state.halted = true
			return descent_node(state, .Invalid, start, state.position)
		}
		child := descent_statement(state, file_scope, in_procedure)
		target, _, _ := descent_policy_target(state, child, "")
		if target != 0 && state.nodes[target - 1].kind == .Return_Statement {
			descent_error(state, start, "Syntax Error: You cannot defer a return statement")
		} else if target != 0 && state.nodes[target - 1].kind == .Defer_Statement {
			descent_error(state, start, "Syntax Error: You cannot defer a defer statement")
		} else if target != 0 && state.nodes[target - 1].kind == .Empty_Statement {
			descent_error(state, start, "Syntax Error: Empty statement after defer (e.g. ';')")
		}
		children := [?]int{operator, child}
		return descent_node(state, .Defer_Statement, start, state.position, children[:])
	case .Open_Brace:
		if !in_procedure {
			descent_error(state, start, "Syntax Error: You cannot use a block statement in the file scope")
			state.halted = true
			return descent_node(state, .Invalid, start, state.position)
		}
		return descent_block(state, file_scope, in_procedure)
	case .Semicolon:
		descent_advance(state)
		return descent_node(state, .Empty_Statement, start, state.position)
	case .Kw_Return:
		operator := descent_node(state, .Operator, start, start + 1)
		descent_advance(state)
		if !in_procedure {
			descent_error(state, state.position, "Syntax Error: You cannot use a return statement in the file scope")
			children := [?]int{operator}
			return descent_node(state, .Invalid, start, state.position, children[:])
		}
		values := 0
		if state.tokens[state.position].kind != .Semicolon && state.tokens[state.position].kind != .Close_Brace {
			values, _ = descent_expression_list(state, true, true)
		}
		children := [?]int{operator, values}
		node := descent_node(state, .Return_Statement, start, state.position, children[:])
		descent_separator(state)
		return node
	case .Kw_Break, .Kw_Continue, .Kw_Fallthrough:
		operator := descent_node(state, .Operator, start, start + 1)
		descent_advance(state)
		label := 0
		if kind != .Kw_Fallthrough && state.tokens[state.position].kind == .Identifier {
			label = descent_node(state, .Name, state.position, state.position + 1)
			descent_advance(state)
		}
		children := [?]int{operator, label}
		node := descent_node(state, .Branch_Statement, start, state.position, children[:])
		descent_separator(state)
		return node
	}
	statement_expression := false
	#partial switch kind {
	case .Identifier, .Kw_Context, .Kw_Proc, .Kw_Asm, .Integer, .Float, .Imaginary, .Rune,
	     .String, .Raw_String, .Multiline_String, .Multiline_Raw_String, .Open_Paren,
	     .Pointer, .Add, .Subtract, .Xor, .Not, .And, .Multiply, .Increment, .Decrement:
		statement_expression = true
	}
	if statement_expression {
		if kind == .Identifier && state.tokens[start + 1].kind == .Colon {
			after := state.tokens[start + 2].kind
			directed_label := false
			if after == .Hash && start + 4 < len(state.tokens) && state.tokens[start + 3].kind == .Identifier {
				directive := descent_spelling(state, start + 3)
				following := state.tokens[start + 4].kind
				directed_label = directive == "partial" && following == .Kw_Switch || directive == "reverse" && following == .Kw_For
			}
			if after == .Open_Brace || after == .Kw_If || after == .Kw_For || after == .Kw_Switch || directed_label {
				return descent_label(state, file_scope, in_procedure)
			}
		}
		node := descent_simple_statement(state, file_scope)
		descent_separator(state)
		return node
	}
	parts := [?]string{"Syntax Error: Expected a statement, got '", descent_token_text(state, start), "'"}
	token := state.tokens[start]
	descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
	descent_next_statement(state)
	return descent_node(state, .Invalid, start, state.position)
}

@(private="package")
descent_file_declaration_check :: proc(state: ^Descent, child: int) {
	if child == 0 {return}
	node := state.nodes[child - 1]
	if node.kind == .Expression_Statement {
		list := node.first
		if list != 0 {
			expression := state.nodes[list - 1].first
			if expression != 0 && state.nodes[expression - 1].kind == .Call_Expression {
				callee := state.nodes[expression - 1].first
				if callee != 0 && state.nodes[callee - 1].kind == .Basic_Directive {return}
			}
		}
		start := state.tokens[node.start].span
		if state.tokens[node.start].kind == .Hash && node.start + 1 < len(state.tokens) {
			start = state.tokens[node.start + 1].span
		}
		end := start.start
		if state.tokens[node.start].kind != .Hash && node.end > node.start {
			end = state.tokens[node.end - 1].span.end
		}
		parts := [?]string{"Syntax Error: Only declarations are allowed at file scope, got expression statement"}
		descent_message(state, {start.file, start.start, end}, parts[:])
	} else if node.kind == .When_Statement || node.kind == .Block_Statement || node.kind == .Do_Body {
		for nested := node.first; nested != 0; nested = state.nodes[nested - 1].next {
			descent_file_declaration_check(state, nested)
		}
	}
}

@(private="package", require_results)
descent_file :: proc(state: ^Descent) -> int {
	first, last := 0, 0
	invalid := -1
	for state.tokens[state.position].kind != .Kw_Package && state.tokens[state.position].kind != .EOF && !state.capacity_exceeded && !state.halted {
		if state.tokens[state.position].kind == .File_Tag {
			tag := descent_node(state, .File_Tag, state.position, state.position + 1)
			descent_append(state, &first, &last, tag)
		} else if invalid < 0 {
			invalid = state.position
		}
		descent_advance(state)
	}
	if state.tokens[state.position].kind == .EOF {
		header_start := state.message_count
		if invalid >= 0 {
			descent_error(state, invalid, "Syntax Error: Expected a package declaration at the beginning of the file")
		} else if first != 0 {
			descent_error(state, state.position, "Syntax Error: Expected a package declaration at the beginning of the file")
		}
		if state.message_count > header_start {state.messages[state.message_count - 1].code = "PAR002"}
		return descent_list(state, .File, 0, len(state.tokens), first)
	}
	if invalid >= 0 {
		descent_error(state, invalid, "Syntax Error: Expected only comments or lines starting with '#+' before the package declaration")
		if state.last_published {state.messages[state.message_count - 1].code = "PAR002"}
		return descent_list(state, .File, 0, len(state.tokens), first)
	}
	start := state.position
	descent_advance(state)
	name := 0
	name_position := state.position
	if state.tokens[state.position].kind == .Identifier {
		if descent_spelling(state, state.position) == "_" {
			descent_error(state, state.position, "Syntax Error: Invalid package name '_'")
			if state.last_published {state.messages[state.message_count - 1].code = "PAR003"}
		}
		name = descent_node(state, .Name, state.position, state.position + 1)
	}
	descent_expect_after(state, .Identifier, "identifier", "package", "PAR003")
	if !state.halted && name != 0 && state.reserved_name != nil {
		origin := int(state.tokens[name_position].origin)
		if state.reserved_name(state.snapshot, state.raw[origin], state.allow_runtime) {
			parts := [?]string{"Syntax Error: Use of reserved package name '", descent_spelling(state, name_position), "'"}
			span := state.tokens[name_position].span
			span.end = span.start
			descent_message(state, span, parts[:])
			if state.last_published {state.messages[state.message_count - 1].code = "PKGREF"}
		}
	}
	for i in 0..<start {
		if state.halted || state.capacity_exceeded || state.allocation_failed {break}
		if state.tokens[i].kind != .File_Tag {continue}
		if state.tag_findings != nil {
			findings, selected, ok := state.tag_findings(state.tag_context, state.snapshot, state.raw, state.tokens, i)
			if !ok {state.allocation_failed = true; break}
			for finding in findings {
				parts := [?]string{finding.message}
				descent_message(state, finding.primary, parts[:])
				if state.last_published {state.messages[state.message_count - 1].code = finding.code}
				if state.halted || state.capacity_exceeded {break}
			}
			if !selected {state.halted = true}
		}
		if !state.halted && !state.capacity_exceeded {descent_vet_tag(state, i)}
	}
	children := [?]int{name}
	clause := descent_node(state, .Package_Clause, start, state.position, children[:])
	descent_append(state, &first, &last, clause)
	descent_separator(state)
	for state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
		before := state.position
		child := descent_statement(state, true, false)
		descent_append(state, &first, &last, child)
		if state.position == before && state.tokens[state.position].kind != .EOF && !descent_recovery_starter(state.tokens[state.position].kind) {
			descent_advance(state)
		}
	}
	if !state.halted {
		for child := first; child != 0; child = state.nodes[child - 1].next {
			descent_file_declaration_check(state, child)
		}
	}
	return descent_list(state, .File, 0, len(state.tokens), first)
}
