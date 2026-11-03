package parser

import "../syntax"

@(private="package", require_results)
descent_literal_type :: proc(state: ^Descent, id: int) -> bool {
	if id == 0 {return false}
	node := state.nodes[id - 1]
	if node.kind == .Parenthesized_Expression {return descent_literal_type(state, node.first)}
	if node.kind == .Type_Directive {
		child := node.first
		for child != 0 && state.nodes[child - 1].next != 0 {child = state.nodes[child - 1].next}
		return descent_literal_type(state, child)
	}
	#partial switch node.kind {
	case .Invalid, .Identifier_Expression, .Selector_Expression, .Array_Type, .Slice_Type,
	     .Struct_Type, .Union_Type, .Enum_Type, .Fixed_Dynamic_Array_Type, .Dynamic_Array_Type,
	     .Map_Type, .Bit_Set_Type, .Matrix_Type, .Call_Expression, .Multi_Pointer_Type:
		return true
	}
	return false
}

@(private="package", require_results)
descent_composite :: proc(state: ^Descent, type_node: int) -> int {
	start := state.position
	if type_node != 0 {start = state.nodes[type_node - 1].start}
	list_start := state.position
	descent_expect(state, .Open_Brace, "{")
	level := state.expression_level
	state.expression_level = 0
	first, last := 0, 0
	for state.tokens[state.position].kind != .Close_Brace && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
		element_start := state.position
		previous_range := state.allow_range
		state.allow_range = true
		value := descent_expression(state, 1)
		state.allow_range = previous_range
		if state.tokens[state.position].kind == .Assign {
			operator := descent_node(state, .Operator, state.position, state.position + 1)
			descent_advance(state)
			state.allow_range = true
			right := descent_expression(state, 1)
			state.allow_range = previous_range
			children := [?]int{value, operator, right}
			value = descent_node(state, .Element_Value, element_start, state.position, children[:])
		}
		descent_append(state, &first, &last, value)
		if !descent_list_separator(state) {break}
		if state.position == element_start {descent_advance(state)}
	}
	state.expression_level = level
	descent_expect(state, .Close_Brace, "}")
	list := descent_list(state, .Element_List, list_start, state.position, first)
	children := [?]int{type_node, list}
	return descent_node(state, .Composite_Expression, start, state.position, children[:])
}

@(private="package", require_results)
descent_aggregate_fields :: proc(state: ^Descent, aggregate: syntax.Kind) -> int {
	start := state.position
	if aggregate == .Struct_Type {
		descent_expect_after(state, .Open_Brace, "{", "struct")
	} else if aggregate == .Union_Type {
		descent_expect_after(state, .Open_Brace, "{", "union")
	} else if aggregate == .Bit_Field_Type {
		descent_expect_after(state, .Open_Brace, "{", "bit_field")
	} else {
		descent_expect(state, .Open_Brace, "{")
	}
	level := state.expression_level
	state.expression_level = 0
	first, last := 0, 0
	named_fields, unnamed_using := false, false
	unnamed_count := 0
	for state.tokens[state.position].kind != .Close_Brace && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
		field_start := state.position
		field := 0
		if aggregate == .Union_Type {
			field = descent_type(state)
		} else if aggregate == .Enum_Type {
			name := descent_expression(state, 1)
			equals, value := 0, 0
			if state.tokens[state.position].kind == .Assign {
				equals = descent_node(state, .Operator, state.position, state.position + 1)
				descent_advance(state)
				value = descent_expression(state, 1)
			}
			children := [?]int{name, equals, value}
			field = descent_node(state, .Enum_Field, field_start, state.position, children[:])
		} else {
			using_operator, prefixes := 0, 0
			if state.tokens[state.position].kind == .Kw_Using {
				using_operator = descent_node(state, .Operator, state.position, state.position + 1)
				descent_advance(state)
			}
			if state.tokens[state.position].kind == .Hash {prefixes = descent_parameter_prefixes(state)}
			names, colon := 0, 0
			if named_fields || descent_parameter_names(state) {
				named_fields = true
				name_start := state.position
				name_first, name_last, name_count := 0, 0, 0
				for {
					name := descent_parameter_name(state)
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
				if using_operator != 0 && name_count > 1 {descent_error(state, state.position, "Syntax Error: Cannot apply 'using' to more than one of the same type")}
				descent_validate_prefixes(state, prefixes, name_count, "struct")
				names = descent_list(state, .Name_List, name_start, state.position, name_first)
				colon = descent_node(state, .Operator, state.position, state.position + 1)
				descent_expect_after(state, .Colon, ":", "field list")
			} else {
				unnamed_count += 1
				if using_operator != 0 {unnamed_using = true}
				descent_validate_prefixes(state, prefixes, 0, "struct")
			}
			type_node, bit_operator, width, equals, value, tag := 0, 0, 0, 0, 0, 0
			if state.tokens[state.position].kind != .Assign {
				type_node = descent_type(state)
			}
			if aggregate == .Bit_Field_Type {
				if state.tokens[state.position].kind == .Or {bit_operator = descent_node(state, .Operator, state.position, state.position + 1)}
				descent_expect(state, .Or, "|")
				width_start := state.position
				expression := descent_expression(state, 1)
				width_children := [?]int{expression}
				width = descent_node(state, .Bit_Width, width_start, state.position, width_children[:])
			}
			if state.tokens[state.position].kind == .Assign {
				equals = descent_node(state, .Operator, state.position, state.position + 1)
				descent_advance(state)
				value = descent_expression(state, 1)
				descent_error(state, state.position, "Syntax Error: Default parameters are only allowed for procedures")
			}
			if names != 0 && is_import_string(state.tokens[state.position].kind) {
				tag = descent_node(state, .Literal_Expression, state.position, state.position + 1)
				descent_advance(state)
			}
			children := [?]int{using_operator, prefixes, names, colon, type_node, bit_operator, width, equals, value, tag}
			node_kind := syntax.Kind.Bit_Field_Declaration if aggregate == .Bit_Field_Type else syntax.Kind.Field_Declaration
			field = descent_node(state, node_kind, field_start, state.position, children[:])
		}
		descent_append(state, &first, &last, field)
		if !descent_list_separator(state) {break}
		if state.position == field_start {descent_advance(state)}
	}
	if unnamed_using && unnamed_count > 1 {
		descent_error(state, state.position, "Syntax Error: Cannot apply 'using' to more than one of the same type")
	}
	state.expression_level = level
	descent_expect(state, .Close_Brace, "}")
	return descent_list(state, .Field_List, start, state.position, first)
}

@(private="package", require_results)
descent_aggregate :: proc(state: ^Descent) -> int {
	start := state.position
	kind := state.tokens[start].kind
	operator := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	node_kind := syntax.Kind.Struct_Type
	if kind == .Kw_Union {node_kind = .Union_Type}
	if kind == .Kw_Enum {node_kind = .Enum_Type}
	if kind == .Kw_Bit_Field {node_kind = .Bit_Field_Type}
	parameters, backing := 0, 0
	if (kind == .Kw_Struct || kind == .Kw_Union) && state.tokens[state.position].kind == .Open_Paren {
		parameters = descent_parameters(state, false, record = true)
	}
	if (kind == .Kw_Enum || kind == .Kw_Bit_Field) && state.tokens[state.position].kind != .Open_Brace && !state.tokens[state.position].synthetic {
		backing = descent_type(state)
	}
	tags_start, tag_first, tag_last := state.position, 0, 0
	tag_seen: [8]bool
	for state.tokens[state.position].kind == .Hash && !state.halted && !state.capacity_exceeded {
		tag_start := state.position
		hash := descent_node(state, .Operator, tag_start, tag_start + 1)
		descent_advance(state)
		name := 0
		spelling := ""
		if state.tokens[state.position].kind == .Identifier {
			name = descent_node(state, .Name, state.position, state.position + 1)
			spelling = descent_spelling(state, state.position)
		}
		descent_expect_after(state, .Identifier, "identifier", "#")
		index := -1
		if kind == .Kw_Struct {
			switch spelling {
			case "packed": index = 0
			case "all_or_none": index = 1
			case "align": index = 2
			case "field_align", "min_field_align": index = 3
			case "max_field_align": index = 4
			case "raw_union": index = 5
			case "simple": index = 6
			}
		} else if kind == .Kw_Union {
			switch spelling {
			case "align": index = 2
			case "no_nil": index = 3
			case "shared_nil": index = 4
			case "maybe": index = 5
			}
		}
		if name != 0 && (kind == .Kw_Struct || kind == .Kw_Union) {
			category := "struct" if kind == .Kw_Struct else "union"
			point := state.tokens[state.nodes[name - 1].start].span
			if index < 0 {
				parts := [?]string{"Syntax Error: Invalid ", category, " tag '#", spelling, "'"}
				descent_message(state, {point.file, point.start, point.start}, parts[:])
			} else if tag_seen[index] {
				parts := [?]string{"Syntax Error: Duplicate ", category, " tag '#", spelling, "'"}
				descent_message(state, {point.file, point.start, point.start}, parts[:])
			}
		}
		if index >= 0 {tag_seen[index] = true}
		argument := 0
		if spelling == "align" || kind == .Kw_Struct && (spelling == "field_align" || spelling == "min_field_align" || spelling == "max_field_align") {
			level := state.expression_level
			state.expression_level = -1
			argument = descent_expression(state, 1)
			state.expression_level = level
		}
		children := [?]int{hash, name, argument}
		tag := descent_node(state, .Aggregate_Tag, tag_start, state.position, children[:])
		descent_append(state, &tag_first, &tag_last, tag)
	}
	if kind == .Kw_Struct && tag_seen[1] && tag_seen[5] {
		descent_error(state, start, "Syntax Error: '#raw_union' cannot also be '#all_or_none'")
	}
	if kind == .Kw_Union {
		if tag_seen[3] && tag_seen[4] {descent_error(state, state.position, "Syntax Error: #shared_nil and #no_nil cannot be applied together")}
		if tag_seen[5] {descent_error(state, state.position, "Syntax Error: #maybe functionality has now been merged with standard 'union' functionality")}
	}
	tags := 0
	if tag_first != 0 {tags = descent_list(state, .Aggregate_Tag_List, tags_start, state.position, tag_first)}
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
	descent_literal_newline(state)
	fields := descent_aggregate_fields(state, node_kind)
	children := [?]int{operator, parameters, backing, tags, constraint, fields}
	return descent_node(state, node_kind, start, state.position, children[:])
}
