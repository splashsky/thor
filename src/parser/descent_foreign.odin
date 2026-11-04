package parser

import "../source"

@(private="package", require_results)
descent_foreign :: proc(state: ^Descent, file_scope, in_procedure: bool) -> int {
	start := state.position
	operator := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	if state.tokens[state.position].kind == .Kw_Import {
		import_operator := descent_node(state, .Operator, state.position, state.position + 1)
		descent_advance(state)
		name_position := start
		name := 0
		if state.tokens[state.position].kind == .Identifier {
			name_position = state.position
			name = descent_node(state, .Name, state.position, state.position + 1)
			if descent_spelling(state, state.position) == "_" {descent_error(state, state.position, "Syntax Error: Illegal foreign import name: '_'")}
			descent_advance(state)
		}
		list_start := state.position
		first, last, count := 0, 0, 0
		if state.tokens[state.position].kind == .Open_Brace {
			descent_advance(state)
			for state.tokens[state.position].kind != .Close_Brace && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
				before := state.position
				path := descent_expression(state, 1)
				descent_append(state, &first, &last, path)
				count += 1
				if !descent_list_separator(state) {break}
				if state.position == before {descent_advance(state)}
			}
			descent_expect(state, .Close_Brace, "}")
		} else {
			path := 0
			path_position := state.position
			has_path := is_import_string(state.tokens[state.position].kind)
			if has_path {
				path = descent_node(state, .Literal_Expression, state.position, state.position + 1)
				descent_advance(state)
				descent_literal_finding(state, path_position)
			} else {
				descent_expect(state, .String, "string")
			}
			if !in_procedure {
				descent_import_path(state, start, path_position + int(has_path), path_position, has_path, true)
			}
			descent_append(state, &first, &last, path)
			count = 1
		}
		if count == 0 {descent_error(state, name_position, "Syntax Error: foreign import without any paths")}
		if in_procedure {descent_error(state, name_position, "Syntax Error: You cannot use foreign import within a procedure. This must be done at the file scope")}
		paths := descent_list(state, .Foreign_Path_List, list_start, state.position, first)
		children := [?]int{operator, import_operator, name, paths}
		declaration := descent_node(state, .Foreign_Import_Declaration, start, state.position, children[:])
		if file_scope {
			region_children := [?]int{declaration}
			declaration = descent_node(state, .Region, start, state.position, region_children[:])
		}
		descent_separator(state)
		return declaration
	}
	if state.tokens[state.position].kind != .Identifier && state.tokens[state.position].kind != .Open_Brace {
		descent_error(state, start, "Syntax Error: Invalid foreign declaration")
		children := [?]int{operator}
		return descent_node(state, .Invalid, start, state.position, children[:])
	}
	name := 0
	if state.tokens[state.position].kind == .Identifier {
		name = descent_node(state, .Name, state.position, state.position + 1)
		descent_advance(state)
	}
	if state.tokens[state.position].synthetic && state.tokens[state.position + 1].kind == .Open_Brace {descent_literal_newline(state)}
	body_start := state.position
	previous_foreign := state.foreign_scope
	state.foreign_scope = true
	block := descent_block(state, true, in_procedure)
	state.foreign_scope = previous_foreign
	if block != 0 {
		state.nodes[block - 1].kind = .Foreign_Declaration_Block
		for child := state.nodes[block - 1].first; child != 0; child = state.nodes[child - 1].next {
			actual, _, _ := descent_policy_target(state, child, "")
			if actual == 0 {continue}
			node := state.nodes[actual - 1]
			if node.kind != .Foreign_Value_Declaration && node.kind != .When_Statement && node.kind != .Attributed_Declaration && node.kind != .Empty_Statement && node.kind != .Invalid {
				token := state.tokens[node.start]
				span := token.span
				if node.end > node.start {span.end = state.tokens[node.end - 1].span.end}
				start_location, start_error := source.locate(state.snapshot, span.start)
				end_location, end_error := source.locate(state.snapshot, span.end)
				if start_error == .None && end_error == .None && start_location.line != end_location.line {span.end = span.start + 1}
				parts := [?]string{"Syntax Error: Foreign blocks only allow procedure and variable declarations"}
				descent_message(state, span, parts[:])
			}
		}
	}
	body_children := [?]int{block}
	body := descent_node(state, .Foreign_Body_Region, body_start, state.position, body_children[:])
	children := [?]int{operator, name, body}
	declaration := descent_node(state, .Foreign_Block_Declaration, start, state.position, children[:])
	if file_scope {
		region_children := [?]int{declaration}
		declaration = descent_node(state, .Region, start, state.position, region_children[:])
	}
	descent_separator(state)
	return declaration
}

@(private="package", require_results)
descent_using :: proc(state: ^Descent, file_scope, in_procedure: bool) -> int {
	start := state.position
	operator := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	if state.tokens[state.position].kind == .Kw_Import {
		name_position := state.position + 1
		declaration := descent_import(state, in_procedure)
		descent_error(state, name_position, "Syntax Error: 'using import' is not allowed, please use the import name explicitly")
		children := [?]int{operator, declaration}
		return descent_node(state, .Using_Statement, start, state.position, children[:])
	}
	bad_declaration := false
	value := descent_simple_statement(state, file_scope, &bad_declaration, in_procedure)
	if bad_declaration {
		descent_error(state, start, "Syntax Error: Illegal use of 'using' statement")
		return descent_node(state, .Invalid, start, state.position)
	}
	if value != 0 && (state.nodes[value - 1].kind == .Local_Declaration || state.nodes[value - 1].kind == .Foreign_Value_Declaration ||
	                  state.nodes[value - 1].kind == .Value_Declaration) {
		first := state.nodes[value - 1].first
		state.nodes[operator - 1].next = first
		state.nodes[value - 1].first = operator
		state.nodes[value - 1].start = start
		return value
	}
	list := 0
	if value != 0 && state.nodes[value - 1].kind == .Expression_Statement {list = state.nodes[value - 1].first}
	children := [?]int{operator, list}
	result := descent_node(state, .Using_Statement, start, state.position, children[:])
	descent_separator(state)
	return result
}

@(private="package", require_results)
descent_label :: proc(state: ^Descent, file_scope, in_procedure: bool, start, name: int) -> int {
	colon_position := state.position
	colon := descent_node(state, .Operator, state.position, state.position + 1)
	descent_expect_after(state, .Colon, ":", "identifier list")
	label_children := [?]int{name, colon}
	label := descent_node(state, .Label_Declaration, start, state.position, label_children[:])
	body_position, body_previous := state.position, state.previous
	value := descent_statement(state, file_scope, in_procedure)
	target, _, _ := descent_policy_target(state, value, "")
	if target == 0 || state.nodes[target - 1].kind == .Invalid {
		descent_error(state, colon_position, "Syntax Error: Labels can only be applied to a loop or switch statement")
	}

	if !in_procedure && state.halted {
		position, previous := state.position, state.previous
		state.position, state.previous, state.halted = body_position, body_previous, false
		descent_separator(state)
		state.position, state.previous, state.halted = position, previous, true
	}
	children := [?]int{label, value}
	result := descent_node(state, .Labeled_Statement, start, state.position, children[:])
	descent_separator(state)
	return result
}

@(private="package", require_results)
descent_label_attachment :: proc(state: ^Descent) -> bool {
	if state.tokens[state.position].kind != .Colon || state.position + 1 >= len(state.tokens) {return false}
	after := state.tokens[state.position + 1].kind
	if after == .Open_Brace || after == .Kw_If || after == .Kw_For || after == .Kw_Switch {return true}
	if after != .Hash || state.position + 3 >= len(state.tokens) ||
	   state.tokens[state.position + 2].kind != .Identifier {return false}
	directive := descent_spelling(state, state.position + 2)
	following := state.tokens[state.position + 3].kind
	return directive == "partial" && following == .Kw_Switch || directive == "reverse" && following == .Kw_For
}
