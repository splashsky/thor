package parser

import "../source"
import "../syntax"

@(private="package", require_results)
descent_directive_prefix :: proc(state: ^Descent) -> (int, int, string) {
	start := state.position
	hash := descent_node(state, .Operator, start, start + 1)
	descent_advance(state)
	name := 0
	spelling := ""
	if state.tokens[state.position].kind == .Identifier {
		spelling = descent_spelling(state, state.position)
		name = descent_node(state, .Name, state.position, state.position + 1)
	}
	descent_expect(state, .Identifier, "identifier")
	return hash, name, spelling
}

@(private="package", require_results)
descent_expression_name :: proc "contextless" (state: ^Descent, id: int) -> string {
	node := state.nodes[id - 1]
	#partial switch node.kind {
	case .Identifier_Expression:
		if state.tokens[node.start].kind == .Kw_Context {return "implicit"}
		if state.tokens[node.start].kind == .Kw_Typeid {return "typeid"}
		return "identifier"
	case .Literal_Expression:
		if state.tokens[node.start].kind == .Undefined {return "uninitialized value"}
		return "basic literal"
	case .Selector_Expression: return "selector expression"
	case .Implicit_Selector_Expression: return "implicit selector expression"
	case .Call_Expression: return "call expression"
	case .Unary_Expression:
		if state.tokens[node.start].kind == .Kw_Auto_Cast {return "auto_cast"}
		return "unary expression"
	case .Binary_Expression, .Range_Expression: return "binary expression"
	case .Or_Else_Expression: return "or_else expression"
	case .Index_Expression: return "index expression"
	case .Slice_Expression: return "slice expression"
	case .Matrix_Index_Expression: return "matrix index expression"
	case .Dereference_Expression: return "dereference expression"
	case .Or_Return_Expression: return "or_return expression"
	case .Or_Branch_Expression: return "or branch expression"
	case .Type_Assertion_Expression: return "type assertion"
	case .Cast_Expression: return "type cast"
	case .Pointer_Type: return "pointer type"
	case .Multi_Pointer_Type: return "multi pointer type"
	case .Array_Type: return "array type"
	case .Slice_Type: return "array type"
	case .Dynamic_Array_Type: return "dynamic array type"
	case .Fixed_Dynamic_Array_Type: return "fixed capacity dynamic array type"
	case .Map_Type: return "map type"
	case .Matrix_Type: return "matrix type"
	case .Distinct_Type: return "distinct type"
	case .Struct_Type: return "struct type"
	case .Union_Type: return "union type"
	case .Enum_Type: return "enum type"
	case .Bit_Set_Type: return "bit set type"
	case .Bit_Field_Type: return "bit field type"
	case .Procedure_Type: return "procedure type"
	case .Procedure_Expression: return "procedure literal"
	case .Procedure_Group: return "procedure group"
	case .Asm_Template: return "asm template"
	case .Asm_Group: return "asm group"
	case .Composite_Expression: return "compound literal"
	case .Polymorphic_Type: return "polymorphic type"
	case .Basic_Directive: return "basic directive"
	case .Helper_Type: return "helper type"
	}
	return "bad expression"
}

@(private="package")
descent_check_type_directive :: proc(state: ^Descent, spelling: string, value: int) {
	target := value
	for target != 0 {
		node := state.nodes[target - 1]
		if node.kind == .Parenthesized_Expression {
			target = node.first
		} else if node.kind == .Type_Directive || node.kind == .Partial_Expression {
			child := node.first
			for child != 0 && state.nodes[child - 1].next != 0 {child = state.nodes[child - 1].next}
			target = child
		} else {break}
	}
	if target == 0 {return}
	node := state.nodes[target - 1]
	prefix := ""
	valid := true
	switch spelling {
	case "simd":
		valid, prefix = node.kind == .Array_Type || node.kind == .Slice_Type, "Expected a fixed array type after #"
	case "sparse":
		valid, prefix = node.kind == .Array_Type || node.kind == .Slice_Type, "Expected an enumerated array type after #"
	case "soa":
		valid = node.kind == .Array_Type || node.kind == .Slice_Type || node.kind == .Dynamic_Array_Type || node.kind == .Fixed_Dynamic_Array_Type || node.kind == .Pointer_Type
		prefix = "Expected an array or pointer type after #"
	case "row_major", "column_major":
		valid, prefix = node.kind == .Matrix_Type, "Expected a matrix type after #"
	case "partial":
		valid, prefix = node.kind == .Composite_Expression, "Expected a compound literal after #"
	}
	if !valid {
		span := descent_expression_span(state, target)
		parts := [?]string{"Syntax Error: ", prefix, spelling, ", got ", descent_expression_name(state, target)}
		descent_message(state, span, parts[:])
	}
}

@(private="package", require_results)
descent_directive_expression :: proc(state: ^Descent) -> int {
	start := state.position
	hash, name, spelling := descent_directive_prefix(state)
	value := 0
	node_kind := syntax.Kind.Basic_Directive
	if type_directive_kind(spelling) != .Unknown {
		value = descent_type(state)
		node_kind = .Helper_Type if spelling == "type" else .Type_Directive
		descent_check_type_directive(state, spelling, value)
	} else if checking_kind(spelling) != .Unknown {
		value = descent_expression(state, 1)
		node_kind = .Checking_Expression
		descent_check_policy(state, name, spelling, value)
	} else if spelling == "partial" {
		value = descent_expression(state, 1)
		node_kind = .Partial_Expression
		descent_check_type_directive(state, spelling, value)
	} else if call_policy_kind(spelling) != .Unknown {
		return descent_call_policy(state, start, hash, name, spelling)
	}
	children := [?]int{hash, name, value}
	return descent_node(state, node_kind, start, state.position, children[:])
}

@(private="package", require_results)
descent_call_policy :: proc(state: ^Descent, start, hash, name: int, spelling: string) -> int {
	value := descent_expression(state, 8)
	target := value
	conflicting := false
	for target != 0 {
		node := state.nodes[target - 1]
		if node.kind == .Parenthesized_Expression || node.kind == .Or_Return_Expression || node.kind == .Or_Branch_Expression {
			target = node.first
		} else if node.kind == .Call_Policy_Expression {
			directive := state.nodes[node.first - 1].next
			inner := descent_spelling(state, state.nodes[directive - 1].start)
			if spelling == "force_inline" && inner == "force_no_inline" ||
			   spelling == "force_no_inline" && inner == "force_inline" {conflicting = true}
			target = state.nodes[directive - 1].next
		} else {break}
	}
	if target != 0 {
		node := state.nodes[target - 1]
		span := descent_expression_span(state, target)
		if node.kind != .Call_Expression && node.kind != .Procedure_Expression {
			parts := [?]string{"Syntax Error: ", spelling, " must be followed by a procedure literal or call, got ", descent_expression_name(state, target)}
			descent_message(state, span, parts[:])
		} else if conflicting {
			noun := "procedure call" if node.kind == .Call_Expression else "procedure literal"
			parts := [?]string{"Syntax Error: Cannot apply both '#force_inline' and '#force_no_inline' to a ", noun}
			descent_message(state, span, parts[:])
		} else if spelling == "must_tail" && node.kind == .Procedure_Expression {
			parts := [?]string{"Syntax Error: '#must_call' can only be applied to a procedure call, not the procedure literal"}
			descent_message(state, span, parts[:])
		}
	}
	children := [?]int{hash, name, value}
	return descent_node(state, .Call_Policy_Expression, start, state.position, children[:])
}

@(private="package", require_results)
descent_unroll :: proc(state: ^Descent, start, hash, name: int, file_scope, in_procedure: bool) -> int {
	arguments := 0
	if state.tokens[state.position].kind == .Open_Paren {
		argument_start := state.position
		level := state.expression_level
		state.expression_level += 1
		descent_advance(state)
		first, last := 0, 0
		if state.tokens[state.position].kind == .Close_Paren {descent_error(state, state.position, "Syntax Error: #unroll expected at least 1 argument, got 0")}
		for state.tokens[state.position].kind != .Close_Paren && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
			entry_start := state.position
			value := descent_expression(state, 1)
			if state.tokens[state.position].kind == .Assign {
				operator := descent_node(state, .Operator, state.position, state.position + 1)
				descent_advance(state)
				if value != 0 && state.nodes[value - 1].kind != .Identifier_Expression {
					node := state.nodes[value - 1]
					span := state.tokens[node.start].span
					if node.end > node.start {span.end = state.tokens[node.end - 1].span.end}
					parts := [?]string{"Syntax Error: Expected an identifier for 'key=value'"}
					descent_message(state, span, parts[:])
				}
				right := descent_expression(state, 1)
				children := [?]int{value, operator, right}
				value = descent_node(state, .Named_Argument, entry_start, state.position, children[:])
			}
			descent_append(state, &first, &last, value)
			if !descent_list_separator(state) {break}
			if state.position == entry_start {descent_advance(state)}
		}
		state.expression_level = level
		descent_expect(state, .Close_Paren, ")")
		arguments = descent_list(state, .Argument_List, argument_start, state.position, first)
	}
	for_start := state.position
	for_operator := 0
	if state.tokens[state.position].kind == .Kw_For {for_operator = descent_node(state, .Operator, state.position, state.position + 1)}
	descent_expect(state, .Kw_For, "for")
	names_start := state.position
	first, last, count := 0, 0, 0
	if state.tokens[state.position].kind != .Kw_In {
		for !state.halted && !state.capacity_exceeded {
			binding := 0
			if state.tokens[state.position].kind != .EOF {
				binding = descent_node(state, .Name, state.position, state.position + 1)
			}
			descent_append(state, &first, &last, binding)
			count += 1
			descent_expect(state, .Identifier, "identifier")
			if state.tokens[state.position].kind != .Comma {break}
			descent_advance(state)
		}
		if count != 1 && count != 2 {descent_error(state, for_start, "Syntax Error: Expected either 1 or 2 identifiers")}
	}
	names := 0
	if first != 0 {names = descent_list(state, .Name_List, names_start, state.position, first)}
	in_operator := 0
	if state.tokens[state.position].kind == .Kw_In {in_operator = descent_node(state, .Operator, state.position, state.position + 1)}
	descent_expect(state, .Kw_In, "in")
	level, allow_range, stop_in := state.expression_level, state.allow_range, state.stop_in
	state.expression_level, state.allow_range = -1, true
	state.stop_in = true
	value := descent_expression(state, 1)
	state.expression_level, state.allow_range = level, allow_range
	state.stop_in = stop_in
	body := descent_control_body(state, file_scope, in_procedure, for_start, "the for statement")
	children := [?]int{hash, name, arguments, for_operator, names, in_operator, value, body}
	return descent_node(state, .Unroll_For_Statement, start, state.position, children[:])
}

@(private="package", require_results)
descent_policy_target :: proc(state: ^Descent, value: int, spelling: string) -> (int, bool, bool) {
	current := value
	repeated, opposite := false, false
	for current != 0 {
		node := state.nodes[current - 1]
		if node.kind == .Checking_Statement || node.kind == .Control_Directive_Statement {
			hash := node.first
			name := state.nodes[hash - 1].next if hash != 0 else 0
			if name != 0 {
				other := descent_spelling(state, state.nodes[name - 1].start)
				if other == spelling {repeated = true}
				if (spelling == "bounds_check" && other == "no_bounds_check") || (spelling == "no_bounds_check" && other == "bounds_check") ||
				   (spelling == "type_assert" && other == "no_type_assert") || (spelling == "no_type_assert" && other == "type_assert") {opposite = true}
			}
		} else if node.kind != .Call_Policy_Statement && node.kind != .Attributed_Declaration && node.kind != .Labeled_Statement {
			break
		}
		child := node.first
		for child != 0 && state.nodes[child - 1].next != 0 {child = state.nodes[child - 1].next}
		current = child
	}
	return current, repeated, opposite
}

@(private="package")
descent_check_policy :: proc(state: ^Descent, name: int, spelling: string, value: int) {
	target, repeated, opposite := descent_policy_target(state, value, spelling)
	point := state.nodes[name - 1].start if name != 0 else state.position
	if target == 0 {
		token := state.tokens[point]
		parts := [?]string{"Syntax Error: Invalid operand for #", spelling}
		descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
		return
	}
	kind := state.nodes[target - 1].kind
	token := state.tokens[point]
	span := source.Span{token.span.file, token.span.start, token.span.start}
	if kind == .Empty_Statement {
		ending := " cannot be followed by a newline" if state.tokens[state.nodes[target - 1].start].synthetic else " cannot be applied to an empty statement ';'"
		parts := [?]string{"Syntax Error: #", spelling, ending}
		descent_message(state, span, parts[:])
	}
	if repeated {
		parts := [?]string{"Syntax Error: #", spelling, " has been applied multiple times"}
		descent_message(state, span, parts[:])
	}
	if opposite {
		message := "Syntax Error: #bounds_check and #no_bounds_check cannot be applied together"
		if spelling == "type_assert" || spelling == "no_type_assert" {message = "Syntax Error: #type_assert and #no_type_assert cannot be applied together"}
		parts := [?]string{message}
		descent_message(state, span, parts[:])
	}
	valid := false
	#partial switch kind {
	case .Block_Statement, .If_Statement, .When_Statement, .For_Statement, .Range_For_Statement,
	     .Unroll_For_Statement, .Switch_Statement, .Type_Switch_Statement, .Return_Statement,
	     .Defer_Statement, .Assignment_Statement:
		valid = true
	case .Local_Declaration, .Foreign_Value_Declaration, .Value_Declaration:
		valid = true
		child := state.nodes[target - 1].first
		colons := 0
		for child != 0 {
			n := state.nodes[child - 1]
			if n.kind == .Operator && state.tokens[n.start].kind == .Colon {colons += 1}
			child = n.next
		}
		if colons > 1 {
			parts := [?]string{"Syntax Error: #", spelling, " may only be applied to a variable declaration, and not a constant value declaration"}
			descent_message(state, span, parts[:])
		}
	}
	if !valid {
		parts := [?]string{"Syntax Error: #", spelling, " may only be applied to the following statements: '{}', 'if', 'when', 'for', 'switch', 'return', 'defer', assignment, variable declaration"}
		descent_message(state, span, parts[:])
	}
}

@(private="package", require_results)
descent_directive_statement :: proc(state: ^Descent, file_scope, in_procedure: bool) -> int {
	start := state.position
	directive_token := state.position + 1
	hash, name, spelling := descent_directive_prefix(state)
	if state.halted {
		children := [?]int{hash, name}
		return descent_node(state, .Invalid, start, state.position, children[:])
	}
	if spelling == "unroll" {return descent_unroll(state, start, hash, name, file_scope, in_procedure)}
	if spelling == "assert" || spelling == "panic" {
		children := [?]int{hash, name}
		directive := descent_node(state, .Basic_Directive, start, state.position, children[:])
		call := descent_call(state, directive)
		list_children := [?]int{call}
		list := descent_node(state, .Expression_List, start, state.position, list_children[:])
		statement_children := [?]int{list}
		statement := descent_node(state, .Expression_Statement, start, state.position, statement_children[:])
		descent_separator(state)
		return statement
	}
	if call_policy_kind(spelling) != .Unknown {
		value := descent_call_policy(state, start, hash, name, spelling)
		children := [?]int{value}
		list := descent_node(state, .Expression_List, start, state.position, children[:])
		statement_children := [?]int{list}
		statement := descent_node(state, .Expression_Statement, start, state.position, statement_children[:])
		descent_separator(state)
		return statement
	}
	if checking_kind(spelling) != .Unknown || control_directive_kind(spelling) != .Unknown {
		value := descent_statement(state, file_scope, in_procedure)
		node_kind := syntax.Kind.Checking_Statement
		if control_directive_kind(spelling) != .Unknown {node_kind = .Control_Directive_Statement}
		if checking_kind(spelling) != .Unknown {
			descent_check_policy(state, name, spelling, value)
		} else if control_directive_kind(spelling) != .Unknown {
			target, repeated, _ := descent_policy_target(state, value, spelling)
			kind := syntax.Kind.Invalid
			if target != 0 {kind = state.nodes[target - 1].kind}
			if spelling == "partial" && kind == .Empty_Statement {
				point := state.nodes[name - 1].start if name != 0 else start
				token := state.tokens[state.nodes[target - 1].start]
				message := "Syntax Error: #partial cannot be followed by a newline" if token.synthetic else "Syntax Error: #partial cannot be applied to an empty statement ';'"
				descent_error(state, point, message)
			} else if spelling == "partial" && (kind == .Switch_Statement || kind == .Type_Switch_Statement) {
				if repeated {descent_error(state, start, "Syntax Error: #partial already applied to a switch statement")}
			} else if spelling == "reverse" && kind == .Range_For_Statement {
				if repeated {descent_error(state, start, "Syntax Error: #reverse already applied to a 'for in' statement")}
			} else if spelling == "partial" {
				descent_error(state, start, "Syntax Error: #partial can only be applied to a switch statement")
			} else {
				descent_error(state, start, "Syntax Error: #reverse can only be applied to a 'for in' statement")
			}
		}
		children := [?]int{hash, name, value}
		return descent_node(state, node_kind, start, state.position, children[:])
	}
	token := state.tokens[start]
	if name == 0 {spelling = descent_spelling(state, directive_token)}
	parts := [?]string{"Syntax Error: Unknown tag directive used: '", spelling, "'"}
	descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
	descent_next_statement(state)
	children := [?]int{hash, name}
	return descent_node(state, .Invalid, start, state.position, children[:])
}

@(private="package", require_results)
descent_attributes :: proc(state: ^Descent, file_scope, in_procedure: bool) -> int {
	start := state.position
	first, last := 0, 0
	list_end := start
	for state.tokens[state.position].kind == .At && !state.halted && !state.capacity_exceeded {
		group_start := state.position
		operator := descent_node(state, .Operator, group_start, group_start + 1)
		descent_advance(state)
		attribute := 0
		if state.tokens[state.position].kind == .Identifier {
			attribute = descent_node(state, .Name, state.position, state.position + 1)
			descent_advance(state)
		} else {
			list_start := state.position
			descent_expect(state, .Open_Paren, "(")
			level := state.expression_level
			state.expression_level += 1
			entry_first, entry_last := 0, 0
			for state.tokens[state.position].kind != .Close_Paren && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
				entry_start := state.position
				name := 0
				if state.tokens[state.position].kind == .Identifier {name = descent_node(state, .Name, state.position, state.position + 1)}
				descent_expect(state, .Identifier, "identifier")
				equals, value := 0, 0
				if state.tokens[state.position].kind == .Assign {
					equals = descent_node(state, .Operator, state.position, state.position + 1)
					descent_advance(state)
					value_start := state.position
					range := state.allow_range
					state.allow_range = true
					value = descent_expression(state, 1)
					state.allow_range = range
					if file_scope && value != 0 {
						children := [?]int{value}
						value = descent_node(state, .Value_Region, value_start, state.position, children[:])
					}
				}
				children := [?]int{name, equals, value}
				entry := descent_node(state, .Attribute_Entry, entry_start, state.position, children[:])
				descent_append(state, &entry_first, &entry_last, entry)
				if !descent_list_separator(state) {break}
				if entry_start == state.position {descent_advance(state)}
			}
			state.expression_level = level
			descent_expect(state, .Close_Paren, ")")
			attribute = descent_list(state, .Attribute_Argument_List, list_start, state.position, entry_first)
		}
		children := [?]int{operator, attribute}
		group := descent_node(state, .Attribute_Group, group_start, state.position, children[:])
		descent_append(state, &first, &last, group)
		list_end = state.position
		if state.tokens[state.position].synthetic {descent_advance(state)}
	}
	list := descent_list(state, .Attribute_List, start, list_end, first)
	declaration := descent_statement(state, file_scope, in_procedure)
	target := declaration
	for target != 0 && (state.nodes[target - 1].kind == .Checking_Statement || state.nodes[target - 1].kind == .Control_Directive_Statement) {
		child := state.nodes[target - 1].first
		for child != 0 && state.nodes[child - 1].next != 0 {child = state.nodes[child - 1].next}
		target = child
	}
	if target != 0 && state.nodes[target - 1].kind == .Region {target = state.nodes[target - 1].first}
	kind := syntax.Kind.Invalid
	if target != 0 {kind = state.nodes[target - 1].kind}
	valid := kind == .Value_Declaration || kind == .Local_Declaration || kind == .Foreign_Value_Declaration ||
	         kind == .Foreign_Block_Declaration || kind == .Foreign_Import_Declaration || kind == .Import_Declaration ||
	         kind == .Attributed_Declaration
	if !valid && target != 0 {
		node := state.nodes[target - 1]
		label := "bad statement"
		#partial switch kind {
		case .Empty_Statement: label = "empty statement"
		case .Expression_Statement: label = "expression statement"
		case .When_Statement: label = "when statement"
		case .If_Statement: label = "if statement"
		case .For_Statement, .Range_For_Statement: label = "for statement"
		case .Switch_Statement, .Type_Switch_Statement: label = "switch statement"
		case .Block_Statement: label = "block statement"
		case .Return_Statement: label = "return statement"
		case .Assignment_Statement: label = "assign statement"
		}
		span := state.tokens[node.start].span
		if kind == .Expression_Statement && node.first != 0 {
			expression := state.nodes[node.first - 1].first
			if expression != 0 {span = descent_expression_span(state, expression)}
		}
		if kind == .Assignment_Statement {
			child := node.first
			for child != 0 && state.nodes[child - 1].kind != .Operator {child = state.nodes[child - 1].next}
			if child != 0 {span = state.tokens[state.nodes[child - 1].start].span}
		}
		if (kind == .Block_Statement || kind == .Assignment_Statement ||
		    kind == .When_Statement || kind == .If_Statement || kind == .For_Statement || kind == .Range_For_Statement ||
		    kind == .Switch_Statement || kind == .Type_Switch_Statement || kind == .Return_Statement) && node.end > node.start {
			span.end = state.tokens[node.end - 1].span.end
		}
		parts := [?]string{"Syntax Error: Expected a value or foreign declaration after an attribute, got ", label}
		descent_message(state, span, parts[:])
	}
	children := [?]int{list, declaration}
	return descent_node(state, .Attributed_Declaration, start, state.position, children[:])
}
