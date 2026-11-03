package parser

import "../syntax"

@(private="package", require_results)
descent_optional_type :: proc(state: ^Descent) -> int {
	level := state.expression_level
	allow_empty := state.allow_empty_operand
	state.expression_level = -1
	state.allow_empty_operand = true
	kind := state.tokens[state.position].kind
	result := 0
	if kind != .Open_Brace && kind != .Increment && kind != .Decrement &&
	   kind != .Kw_Cast && kind != .Kw_Transmute && kind != .Dot &&
	   (!expression_unary(kind) || kind == .Multiply) {
		result = descent_operand(state)
	}
	state.expression_level = level
	state.allow_empty_operand = allow_empty
	return result
}

@(private="package", require_results)
descent_type :: proc(state: ^Descent) -> int {
	previous_messages := state.message_count
	result := descent_optional_type(state)
	if result == 0 && !state.halted && !state.capacity_exceeded {
		start := state.position
		token := state.tokens[start]
		parts := [?]string{"Syntax Error: Expected a type, got '", descent_token_text(state, start), "'"}
		if token.synthetic {parts = [?]string{"Syntax Error: Expected a type, got newline", "", ""}}
		descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
		if token.kind != .Open_Brace {descent_advance(state)}
		result = descent_node(state, .Invalid, start, state.position)
	} else if result != 0 && state.nodes[result - 1].kind == .Parenthesized_Expression {
		inner := result
		for inner != 0 && state.nodes[inner - 1].kind == .Parenthesized_Expression {inner = state.nodes[inner - 1].first}
		if inner == 0 && state.message_count == previous_messages {
			node := state.nodes[result - 1]
			span := state.tokens[node.start].span
			if node.end > node.start {span.end = state.tokens[node.end - 1].span.end}
			parts := [?]string{"Syntax Error: Expected a type within the parentheses"}
			descent_message(state, span, parts[:])
		}
	}
	return result
}

@(private="package", require_results)
descent_cast :: proc(state: ^Descent, lhs := false) -> int {
	start := state.position
	operator := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	type_start := state.position
	descent_expect(state, .Open_Paren, "(")
	type_node := 0
	if !state.halted {type_node = descent_type(state)}
	descent_expect(state, .Close_Paren, ")")
	type_children := [?]int{type_node}
	argument := descent_node(state, .Type_Argument, type_start, state.position, type_children[:])
	value := descent_expression(state, 8, lhs)
	children := [?]int{operator, argument, value}
	return descent_node(state, .Cast_Expression, start, state.position, children[:])
}

@(private="package", require_results)
descent_polymorphic :: proc(state: ^Descent) -> int {
	start := state.position
	operator := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	name := 0
	if state.tokens[state.position].kind == .Identifier {
		name = descent_node(state, .Name, state.position, state.position + 1)
		if descent_spelling(state, state.position) == "_" {
			parts := [?]string{"Syntax Error: Invalid polymorphic type definition with a blank identifier"}
			descent_message(state, state.tokens[state.position].span, parts[:])
		}
	}
	descent_expect(state, .Identifier, "identifier")
	slash, specialization := 0, 0
	if state.tokens[state.position].kind == .Divide {
		slash = descent_node(state, .Operator, state.position, state.position + 1)
		descent_advance(state)
		specialization = descent_type(state)
	}
	children := [?]int{operator, name, slash, specialization}
	return descent_node(state, .Polymorphic_Type, start, state.position, children[:])
}

@(private="package", require_results)
descent_type_constructor :: proc(state: ^Descent) -> int {
	start := state.position
	kind := state.tokens[start].kind
	if kind == .Pointer || kind == .Kw_Distinct {
		operator := descent_node(state, .Operator, start, start + 1)
		descent_advance(state)
		element := descent_type(state)
		children := [?]int{operator, element}
		node_kind := syntax.Kind.Pointer_Type if kind == .Pointer else syntax.Kind.Distinct_Type
		return descent_node(state, node_kind, start, state.position, children[:])
	}
	keyword := 0
	if kind != .Open_Bracket {
		keyword = descent_node(state, .Operator, start, start + 1)
		descent_advance(state)
	}
	bracket := state.position
	descent_expect(state, .Open_Bracket, "[")
	if kind != .Kw_Matrix && kind != .Kw_Bit_Set {state.expression_level += 1}
	first, last := 0, 0
	node_kind := syntax.Kind.Array_Type
	if kind == .Kw_Map {node_kind = .Map_Type}
	if kind == .Kw_Matrix {node_kind = .Matrix_Type}
	if kind == .Kw_Bit_Set {node_kind = .Bit_Set_Type}
	if kind == .Open_Bracket && state.tokens[state.position].kind == .Close_Bracket {
		node_kind = .Slice_Type
	} else if kind == .Open_Bracket && state.tokens[state.position].kind == .Pointer {
		node_kind = .Multi_Pointer_Type
		marker := descent_node(state, .Operator, state.position, state.position + 1)
		descent_append(state, &first, &last, marker)
		descent_advance(state)
	} else if kind == .Open_Bracket && state.tokens[state.position].kind == .Kw_Dynamic {
		node_kind = .Dynamic_Array_Type
		marker := descent_node(state, .Operator, state.position, state.position + 1)
		descent_append(state, &first, &last, marker)
		descent_advance(state)
	} else if kind == .Open_Bracket && state.tokens[state.position].kind == .Question {
		marker := descent_node(state, .Operator, state.position, state.position + 1)
		descent_append(state, &first, &last, marker)
		descent_advance(state)
	} else if kind == .Kw_Matrix || kind == .Kw_Bit_Set ||
	          state.tokens[state.position].kind != .Close_Bracket && state.tokens[state.position].kind != .EOF {
		range := state.allow_range
		state.allow_range = kind == .Kw_Bit_Set
		value := descent_expression(state, 1, kind == .Kw_Matrix || kind == .Kw_Bit_Set)
		state.allow_range = range
		descent_append(state, &first, &last, value)
	}
	if (kind == .Kw_Bit_Set || node_kind == .Dynamic_Array_Type) &&
	   (state.tokens[state.position].kind == .Semicolon || state.tokens[state.position].kind == .Comma) {
		separator_kind := state.tokens[state.position].kind
		if separator_kind == .Comma || state.tokens[state.position].synthetic {
			parts := [?]string{"Syntax Error: Expected a semicolon, got a ", descent_token_text(state, state.position)}
			token := state.tokens[state.position]
			descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
		}
		separator := descent_node(state, .Operator, state.position, state.position + 1)
		descent_append(state, &first, &last, separator)
		descent_advance(state)
		if node_kind == .Dynamic_Array_Type {node_kind = .Fixed_Dynamic_Array_Type}
		if state.tokens[state.position].kind != .Close_Bracket && state.tokens[state.position].kind != .EOF {
			value := 0
			if kind == .Kw_Bit_Set {value = descent_type(state)} else {value = descent_expression(state, 1)}
			descent_append(state, &first, &last, value)
		}
	} else if kind == .Kw_Matrix {
		separator := 0
		if state.tokens[state.position].kind == .Comma {separator = descent_node(state, .Operator, state.position, state.position + 1)}
		descent_expect(state, .Comma, ",")
		descent_append(state, &first, &last, separator)
		value := descent_expression(state, 1, true)
		descent_append(state, &first, &last, value)
	}
	if kind != .Kw_Matrix && kind != .Kw_Bit_Set {state.expression_level -= 1}
	descent_expect(state, .Close_Bracket, "]")
	parameters := descent_list(state, .Type_Parameters, bracket, state.position, first)
	element := 0
	if kind != .Kw_Bit_Set && !state.halted {element = descent_type(state)}
	children := [?]int{keyword, parameters, element}
	return descent_node(state, node_kind, start, state.position, children[:])
}

@(private="package", require_results)
descent_parameter_names :: proc(state: ^Descent) -> bool {
	index := state.position
	if state.tokens[index].kind == .Dollar {index += 1}
	if state.tokens[index].kind != .Identifier {return false}
	for {
		index += 1
		kind := state.tokens[index].kind
		if kind == .Colon {return true}
		if kind != .Comma {return false}
		index += 1
		if state.tokens[index].kind == .Colon {return true}
		for state.tokens[index].kind == .Kw_Using || state.tokens[index].kind == .Hash {
			if state.tokens[index].kind == .Hash {
				index += 1
				if state.tokens[index].kind != .Identifier {return false}
			}
			index += 1
		}
		if state.tokens[index].kind == .Dollar {index += 1}
		if state.tokens[index].kind != .Identifier {return false}
	}
}

@(private="package", require_results)
descent_prefix_index :: proc "contextless" (name: string) -> int {
	switch name {
	case "using": return 0
	case "no_alias": return 1
	case "no_capture": return 2
	case "c_vararg": return 3
	case "const": return 4
	case "any_int": return 5
	case "subtype": return 6
	case "by_ptr": return 7
	case "no_broadcast": return 8
	}
	return -1
}

@(private="package", require_results)
descent_parameter_prefixes :: proc(state: ^Descent) -> int {
	start := state.position
	first, last := 0, 0
	counts: [9]int
	for state.tokens[state.position].kind == .Kw_Using || state.tokens[state.position].kind == .Hash {
		if state.tokens[state.position].kind == .Hash && state.tokens[state.position + 1].kind == .Identifier &&
		   type_directive_kind(descent_spelling(state, state.position + 1)) != .Unknown {break}
		prefix_start := state.position
		kind := state.tokens[prefix_start].kind
		operator := descent_node(state, .Operator, prefix_start, prefix_start + 1)
		descent_advance(state)
		name := 0
		spelling := "using"
		valid := true
		if kind == .Hash {
			spelling = descent_spelling(state, state.position)
			if state.tokens[state.position].kind == .Identifier {name = descent_node(state, .Name, state.position, state.position + 1)}
			valid = state.tokens[state.position].kind == .Identifier && descent_prefix_index(spelling) > 0
			if !valid {
				token := state.tokens[state.position]
				parts := [?]string{"Syntax Error: Unknown prefix kind '#", spelling, "'"}
				descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
			}
			descent_advance(state)
		}
		index := descent_prefix_index(spelling)
		if valid && index >= 0 {counts[index] += 1}
		children := [?]int{operator, name}
		prefix := descent_node(state, .Parameter_Prefix, prefix_start, state.position, children[:])
		descent_append(state, &first, &last, prefix)
	}
	if first == 0 {return 0}
	names := [?]string{"using", "#no_alias", "#no_capture", "#c_vararg", "#const", "#any_int", "#subtype", "#by_ptr", "#no_broadcast"}
	for count, index in counts {
		if count > 1 {
			token := state.tokens[state.position]
			parts := [?]string{"Syntax Error: Multiple '", names[index], "' in this field list"}
			descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
		}
	}
	return descent_list(state, .Parameter_Prefix_List, start, state.position, first)
}

@(private="package")
descent_validate_prefixes :: proc(state: ^Descent, prefixes, name_count: int, mode: string) {
	if prefixes == 0 {return}
	set: [9]bool
	for prefix := state.nodes[prefixes - 1].first; prefix != 0; prefix = state.nodes[prefix - 1].next {
		node := state.nodes[prefix - 1]
		kind := state.tokens[node.start].kind
		spelling := "using"
		if kind == .Hash {
			if node.end <= node.start + 1 || state.tokens[node.start + 1].kind != .Identifier {continue}
			spelling = descent_spelling(state, node.start + 1)
			if spelling == "using" {continue}
		}
		index := descent_prefix_index(spelling)
		if index >= 0 {set[index] = true}
	}
	names := [?]string{"using", "#no_alias", "#no_capture", "#c_vararg", "#const", "#any_int", "#subtype", "#by_ptr", "#no_broadcast"}
	for present, index in set {
		if !present {continue}
		if index == 0 && name_count > 1 {descent_error(state, state.position, "Syntax Error: Cannot apply 'using' to more than one of the same type")}
		allowed := mode == "signature" && index != 6 || mode == "struct" && (index == 0 || index == 6)
		if !allowed {
			token := state.tokens[state.position]
			parts := [?]string{"Syntax Error: '", names[index], "' is not allowed within this field list"}
			descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
		}
	}
}

@(private="package", require_results)
descent_parameter_type :: proc(state: ^Descent, allow_variadic: bool) -> int {
	start := state.position
	if allow_variadic && state.tokens[start].kind == .Range {
		operator := descent_node(state, .Operator, start, start + 1)
		descent_advance(state)
		element := descent_optional_type(state)
		if element == 0 && !state.halted && !state.capacity_exceeded {
			descent_error(state, start, "Syntax Error: variadic field missing type after '..'")
			element = descent_node(state, .Invalid, state.position, state.position)
		}
		children := [?]int{operator, element}
		return descent_node(state, .Variadic_Type, start, state.position, children[:])
	}
	value := descent_type(state)
	if state.tokens[start].kind == .Kw_Typeid && state.tokens[state.position].kind == .Divide {
		operator := descent_node(state, .Operator, state.position, state.position + 1)
		descent_advance(state)
		specialization := descent_type(state)
		children := [?]int{value, operator, specialization}
		return descent_node(state, .Typeid_Specialization, start, state.position, children[:])
	}
	return value
}

@(private="package", require_results)
descent_parameter_name :: proc(state: ^Descent) -> int {
	if state.tokens[state.position].kind != .Dollar {
		name := descent_node(state, .Name, state.position, state.position + 1)
		descent_expect(state, .Identifier, "identifier")
		return name
	}
	start := state.position
	operator := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	name := 0
	if state.tokens[state.position].kind == .Identifier {
		name = descent_node(state, .Name, state.position, state.position + 1)
		if descent_spelling(state, state.position) == "_" {
			parts := [?]string{"Syntax Error: Invalid polymorphic type definition with a blank identifier"}
			descent_message(state, state.tokens[state.position].span, parts[:])
		}
	}
	descent_expect(state, .Identifier, "identifier")
	children := [?]int{operator, name}
	return descent_node(state, .Polymorphic_Name, start, state.position, children[:])
}

@(private="package", require_results)
descent_prior_parameter_names :: proc(state: ^Descent, first: int, result_list: bool) -> (int, bool, bool) {
	for field := first; field != 0; field = state.nodes[field - 1].next {
		child := state.nodes[field - 1].first
		if child != 0 && state.nodes[child - 1].kind == .Parameter_Prefix_List {child = state.nodes[child - 1].next}
		if child == 0 {continue}
		node := state.nodes[child - 1]
		span := descent_expression_span(state, child)
		if node.kind == .Identifier_Expression && state.tokens[node.start].kind == .Kw_Context {
			descent_message(state, span, []string{"Syntax Error: Expected an identifier, 'context' which is a keyword"})
			descent_note(state, []string{"\tSuggestion: Would 'ctx' suffice as an alternative name?"})
		} else if node.kind == .Polymorphic_Type {
			if result_list {
				descent_message(state, span, []string{"Syntax Error: Expected a non-polymorphic identifier"})
			} else if node.end > node.start + 2 {
				descent_message(state, span, []string{"Syntax Error: Expected a polymorphic identifier without any specialization"})
			}
		} else if node.kind != .Identifier_Expression && node.kind != .Invalid {
			descent_message(state, span, []string{"Syntax Error: Expected an identifier"})
		}
	}
	style, mixed := 0, false
	polymorphic := false
	for field := first; field != 0; field = state.nodes[field - 1].next {
		child := state.nodes[field - 1].first
		if child != 0 && state.nodes[child - 1].kind == .Parameter_Prefix_List {child = state.nodes[child - 1].next}
		if child == 0 {continue}
		node := state.nodes[child - 1]
		current := 1
		if node.kind == .Polymorphic_Type && !result_list && node.end == node.start + 2 {
			current, polymorphic = 2, true
		}
		if style != 0 && style != current && !mixed {
			descent_message(state, descent_expression_span(state, child), []string{"Syntax Error: Mixture of polymorphic and non-polymorphic identifiers"})
			mixed = true
		}
		if style == 0 {style = current}
	}
	return style, mixed, polymorphic
}

@(private="package", require_results)
descent_parameters :: proc(state: ^Descent, result_list: bool, subject := "parameter list", allow_default := true, record := false, record_union := false) -> int {
	start := state.position
	descent_expect(state, .Open_Paren, "(")
	level := state.expression_level
	state.expression_level += 1
	first, last := 0, 0
	named_fields, seen_ellipsis := false, false
	total_names, unnamed_fields := 0, 0
	for state.tokens[state.position].kind != .Close_Paren && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
		field_start := state.position
		prefixes := descent_parameter_prefixes(state)
		names, colon, name_count := 0, 0, 0
		polymorphic_names := false
		if !named_fields && unnamed_fields == 0 && prefixes == 0 && state.tokens[state.position].kind == .Colon {
			named_fields = true
			descent_error(state, state.position, "Syntax Error: Empty field declaration")
			names = descent_list(state, .Name_List, state.position, state.position, 0)
			colon = descent_node(state, .Operator, state.position, state.position + 1)
			descent_expect_after(state, .Colon, ":", "field list")
		} else if named_fields || descent_parameter_names(state) ||
		          unnamed_fields > 0 && prefixes == 0 && state.tokens[state.position].kind == .Colon {
			subsequent := named_fields
			named_fields = true
			name_start := state.position
			name_first, name_last, name_style := 0, 0, 0
			mixed := false
			trailing := !subsequent && unnamed_fields > 0 && state.tokens[state.position].kind == .Colon
			if trailing && state.tokens[state.previous].kind == .Comma {
				descent_error(state, state.previous, "Syntax Error: Trailing comma before a colon is not allowed")
			}
			if !subsequent && unnamed_fields > 0 {
				name_style, mixed, polymorphic_names = descent_prior_parameter_names(state, first, result_list)
			}
			for !trailing {
				prefixed_start := state.position
				name_prefix := 0
				if !subsequent {name_prefix = descent_parameter_prefixes(state)}
				polymorphic := state.tokens[state.position].kind == .Dollar
				if polymorphic {polymorphic_names = true}
				current_style := 2 if polymorphic else 1
				name := descent_parameter_name(state)
				if result_list && polymorphic && name != 0 {
					parts := [?]string{"Syntax Error: Expected a non-polymorphic identifier"}
					span := state.tokens[state.nodes[name - 1].start].span
					if state.nodes[name - 1].end > state.nodes[name - 1].start {
						span.end = state.tokens[state.nodes[name - 1].end - 1].span.end
					}
					descent_message(state, span, parts[:])
				}
				if name_style != 0 && name_style != current_style && name != 0 && !mixed {
					name_node := state.nodes[name - 1]
					span := state.tokens[name_node.start].span
					if name_node.end > name_node.start {span.end = state.tokens[name_node.end - 1].span.end}
					parts := [?]string{"Syntax Error: Mixture of polymorphic and non-polymorphic identifiers"}
					descent_message(state, span, parts[:])
					mixed = true
				}
				if name_style == 0 {name_style = current_style}
				if name_prefix != 0 {
					children := [?]int{name_prefix, name}
					name = descent_node(state, .Prefixed_Name, prefixed_start, state.position, children[:])
				}
				descent_append(state, &name_first, &name_last, name)
				name_count += 1
				if state.tokens[state.position].kind != .Comma {break}
				comma := state.position
				descent_advance(state)
				if state.tokens[state.position].kind == .Colon {
					descent_error(state, comma, "Syntax Error: Trailing comma before a colon is not allowed")
					break
				}
			}
			names = descent_list(state, .Name_List, name_start, state.position, name_first)
			colon = descent_node(state, .Operator, state.position, state.position + 1)
			mode := "signature" if !result_list && !record else "other"
			if !subsequent && unnamed_fields > 0 {
				name_count += unnamed_fields
				leading := state.nodes[first - 1].first
				if leading != 0 && state.nodes[leading - 1].kind == .Parameter_Prefix_List {
					descent_validate_prefixes(state, leading, name_count, mode)
				}
			} else {
				descent_validate_prefixes(state, prefixes, name_count, mode)
			}
			descent_expect_after(state, .Colon, ":", "field list")
		}
		type_node, equals, value, tag := 0, 0, 0, 0
		if names == 0 || state.tokens[state.position].kind != .Assign {
			type_node = descent_parameter_type(state, !result_list && !record)
		}
		if !result_list && !record && names != 0 && !polymorphic_names && type_node != 0 &&
		   state.nodes[type_node - 1].kind == .Typeid_Specialization {
			node := state.nodes[type_node - 1]
			span := state.tokens[node.start].span
			if node.end > node.start {span.end = state.tokens[node.end - 1].span.end}
			parts := [?]string{"Syntax Error: Specialization of typeid is not allowed without polymorphic names"}
			descent_message(state, span, parts[:])
		}
		if names != 0 && state.tokens[state.position].kind == .Assign {
			equals = descent_node(state, .Operator, state.position, state.position + 1)
			state.expression_level = 0
			descent_advance(state)
			value = descent_expression(state, 1)
			state.expression_level = level + 1
			if !allow_default {descent_error(state, state.position, "Syntax Error: Default parameters are only allowed for procedures")}
		}
		if names != 0 && value != 0 && name_count > 1 && allow_default {
			descent_error(state, state.position, "Syntax Error: Default parameters can only be applied to single values")
		}
		if type_node != 0 {
			node := state.nodes[type_node - 1]
			span := state.tokens[node.start].span
			if node.end > node.start {span.end = state.tokens[node.end - 1].span.end}
			if node.kind == .Variadic_Type {
				if seen_ellipsis {
					descent_message(state, span, []string{"Syntax Error: Extra variadic parameter after ellipsis"})
				}
				seen_ellipsis = true
				if names != 0 && name_count != 1 {
					descent_message(state, span, []string{"Syntax Error: Variadic parameters can only have one field name"})
				}
			} else if seen_ellipsis {
				if names == 0 {
					descent_message(state, span, []string{"Syntax Error: Extra parameter after ellipsis"})
				} else if value == 0 {
					descent_error(state, state.position, "Syntax Error: Extra parameter after ellipsis without a default value")
				}
			}
		}
		if is_import_string(state.tokens[state.position].kind) {
			descent_error(state, state.position, "Syntax Error: Field tags are only allowed within structures")
			tag = descent_node(state, .Literal_Expression, state.position, state.position + 1)
			descent_advance(state)
		}
		children := [?]int{prefixes, names, colon, type_node, equals, value, tag}
		field := descent_node(state, .Parameter_Declaration, field_start, state.position, children[:])
		descent_append(state, &first, &last, field)
		if !named_fields {unnamed_fields += 1}
		total_names += name_count
		if !descent_list_separator(state) {break}
		if state.position == field_start {descent_advance(state)}
	}
	if !named_fields {
		mode := "signature" if !result_list && !record else "other"
		for field := first; field != 0; field = state.nodes[field - 1].next {
			prefixes := state.nodes[field - 1].first
			if prefixes != 0 && state.nodes[prefixes - 1].kind == .Parameter_Prefix_List {
				descent_validate_prefixes(state, prefixes, unnamed_fields, mode)
			}
		}
	}
	state.expression_level = level
	if record && total_names == 0 {
		span := state.tokens[start + 1].span
		if last != 0 && state.nodes[last - 1].end > state.nodes[last - 1].start {
			span.end = state.tokens[state.nodes[last - 1].end - 1].span.end
		}
		message := "Syntax Error: Expected at least 1 polymorphic parameter"
		if record_union {message = "Syntax Error: Expected at least 1 polymorphic parametric"}
		descent_message(state, span, []string{message})
	}
	descent_expect_after(state, .Close_Paren, ")", subject)
	node_kind := syntax.Kind.Result_List if result_list else syntax.Kind.Parameter_List
	return descent_list(state, node_kind, start, state.position, first)
}

@(private="package", require_results)
descent_group :: proc(state: ^Descent, start, operator: int, kind: syntax.Kind) -> int {
	descent_advance(state)
	level := state.expression_level
	state.expression_level = 0
	first, last, count := operator, operator, 0
	for state.tokens[state.position].kind != .Close_Brace && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
		entry_start := state.position
		entry := descent_expression(state, 1)
		if state.tokens[state.position].kind == .Kw_Where {
			where_operator := descent_node(state, .Operator, state.position, state.position + 1)
			descent_advance(state)
			condition := descent_expression(state, 1)
			children := [?]int{entry, where_operator, condition}
			entry = descent_node(state, .Binary_Expression, entry_start, state.position, children[:])
		}
		descent_append(state, &first, &last, entry)
		count += 1
		if !descent_list_separator(state) {break}
		if state.position == entry_start {descent_advance(state)}
	}
	state.expression_level = level
	descent_expect(state, .Close_Brace, "}")
	if count == 0 {
		message := "Syntax Error: Expected a least 1 argument in a procedure group"
		if kind == .Asm_Group {message = "Syntax Error: Expected a least 1 argument in an asm group"}
		descent_error(state, start, message)
	}
	return descent_list(state, kind, start, state.position, first)
}

@(private="package", require_results)
descent_procedure :: proc(state: ^Descent) -> int {
	start := state.position
	type_only := state.allow_empty_operand && state.expression_level < 0
	operator := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	if state.tokens[state.position].kind == .Open_Brace {
		return descent_group(state, start, operator, .Procedure_Group)
	}
	convention := 0
	if is_import_string(state.tokens[state.position].kind) {
		convention_start := state.position
		convention = descent_node(state, .Calling_Convention, convention_start, convention_start + 1)
		origin := int(state.tokens[convention_start].origin)
		if state.decode_text != nil && origin < len(state.raw) {
			decoded: [32]u8
			count, ok := state.decode_text(state.snapshot, state.raw[origin], decoded[:])
			if ok {
				valid := false
				if count >= 0 && count <= len(decoded) {
					value := string(decoded[:count])
					switch value {
					case "odin", "contextless", "cdecl", "c", "stdcall", "std", "fastcall", "fast",
					     "none", "naked", "win64", "sysv", "preserve/none", "preserve/most", "preserve/all", "system":
						valid = true
					}
				}
				if !valid {
					token := state.tokens[convention_start]
					parts := [?]string{"Syntax Error: Unknown procedure calling convention: '", descent_spelling(state, convention_start), "'"}
					descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
				}
			}
		}
		descent_advance(state)
	}
	parameters := descent_parameters(state, false)
	arrow, results := 0, 0
	if state.tokens[state.position].kind == .Arrow {
		arrow = descent_node(state, .Operator, state.position, state.position + 1)
		descent_advance(state)
		if state.tokens[state.position].kind == .Open_Paren {
			results = descent_parameters(state, true)
		} else if state.tokens[state.position].kind == .Not {
			result_start := state.position
			marker := descent_node(state, .Operator, result_start, result_start + 1)
			descent_advance(state)
			children := [?]int{marker}
			results = descent_node(state, .Result_List, result_start, state.position, children[:])
		} else {
			result_start := state.position
			result := descent_type(state)
			children := [?]int{result}
			results = descent_node(state, .Result_List, result_start, state.position, children[:])
		}
	}
	descent_literal_newline(state)
	constraint := 0
	if state.tokens[state.position].kind == .Kw_Where {
		where_start := state.position
		where_operator := descent_node(state, .Operator, where_start, where_start + 1)
		descent_advance(state)
		level := state.expression_level
		state.expression_level = -1
		constraints, _ := descent_expression_list(state, true)
		state.expression_level = level
		children := [?]int{where_operator, constraints}
		constraint = descent_node(state, .Where_Clause, where_start, state.position, children[:])
	}
	tags_start, tag_first, tag_last := state.position, 0, 0
	tag_seen: [7]bool
	for state.tokens[state.position].kind == .Hash && !state.halted && !state.capacity_exceeded {
		tag_start := state.position
		hash := descent_node(state, .Operator, tag_start, tag_start + 1)
		descent_advance(state)
		name := 0
		name_position := state.position
		spelling := descent_spelling(state, name_position)
		if state.tokens[state.position].kind == .Identifier {
			name = descent_node(state, .Name, state.position, state.position + 1)
		}
		descent_expect(state, .Identifier, "identifier")
		children := [?]int{hash, name}
		tag := descent_node(state, .Procedure_Tag, tag_start, state.position, children[:])
		descent_append(state, &tag_first, &tag_last, tag)
		index := -1
		switch spelling {
		case "optional_ok": index = 0
		case "optional_allocator_error": index = 1
		case "require_results": index = 2
		case "bounds_check": index = 3
		case "no_bounds_check": index = 4
		case "type_assert": index = 5
		case "no_type_assert": index = 6
		}
		if name != 0 || !state.halted {
			span := state.tokens[tag_start].span
			span.end = state.tokens[name_position].span.end
			if index < 0 {
				parts := [?]string{"Syntax Error: Unknown procedure type tag #", spelling}
				descent_message(state, span, parts[:])
			} else if tag_seen[index] {
				parts := [?]string{"Syntax Error: Procedure tag already used: ", spelling}
				descent_message(state, span, parts[:])
			}
		}
		if index >= 0 {tag_seen[index] = true}
	}
	if tag_seen[3] && tag_seen[4] {descent_error(state, state.position, "Syntax Error: You cannot apply both #bounds_check and #no_bounds_check to a procedure")}
	if tag_seen[5] && tag_seen[6] {descent_error(state, state.position, "Syntax Error: You cannot apply both #type_assert and #no_type_assert to a procedure")}
	if tag_seen[2] {
		descent_error(state, state.position, "Syntax Error: #require_results has now been replaced as an attribute @(require_results) on the declaration")
		tag_seen[2] = false
	}
	tags := 0
	if tag_first != 0 {tags = descent_list(state, .Procedure_Tag_List, tags_start, state.position, tag_first)}
	children := [?]int{operator, convention, parameters, arrow, results, constraint, tags}
	signature := descent_node(state, .Procedure_Type, start, state.position, children[:])
	if type_only {
		for seen in tag_seen {
			if seen {descent_error(state, start, "Syntax Error: A procedure type cannot have suffix tags"); break}
		}
		if constraint != 0 {descent_error(state, state.nodes[constraint - 1].start, "Syntax Error: 'where' clauses are not allowed on procedure types")}
		return signature
	}
	descent_literal_newline(state)
	body := 0
	if state.tokens[state.position].kind == .Open_Brace {
		body_start := state.position
		level := state.expression_level
		state.expression_level = 0
		block := descent_block(state, false, true)
		state.expression_level = level
		body_children := [?]int{block}
		body = descent_node(state, .Region, body_start, state.position, body_children[:])
	} else if state.tokens[state.position].kind == .Undefined {
		body = descent_node(state, .Operator, state.position, state.position + 1)
		descent_advance(state)
		if constraint != 0 {descent_error(state, state.nodes[constraint - 1].start, "Syntax Error: 'where' clauses are not allowed on procedure literals without a defined body (replaced with ---)")}
	}
	if body == 0 {
		for seen in tag_seen {
			if seen {descent_error(state, start, "Syntax Error: A procedure type cannot have suffix tags"); break}
		}
		if constraint != 0 {descent_error(state, state.nodes[constraint - 1].start, "Syntax Error: 'where' clauses are not allowed on procedure types")}
		return signature
	}
	procedure_children := [?]int{signature, body}
	return descent_node(state, .Procedure_Expression, start, state.position, procedure_children[:])
}
