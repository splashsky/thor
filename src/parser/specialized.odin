package parser

import "../lexer"

@(private="package", require_results)
expression_specialized_operand :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	if kind != .Kw_Matrix && kind != .Kw_Bit_Set && kind != .Kw_Bit_Field {return false}
	frame.operator = expression_node(data, .Operator, data.position, data.position + 1)
	data.position += 1
	if kind == .Kw_Bit_Field {
		frame.constructor = .Bit_Field_Type
		frame.phase = .Aggregate_Base
		if expression_peek(data) == .Open_Brace {
			expression_message(data, "PAR025", "A bit-field type needs a backing type before its body.", "Write the backing type between 'bit_field' and '{'.")
			expression_aggregate_header(data, frame)
		} else {
			type_push(data, false)
		}
	} else {
		frame.constructor = .Matrix_Type if kind == .Kw_Matrix else .Bit_Set_Type
		frame.list_start = data.position
		if expression_peek(data) == .Open_Bracket {
			data.position += 1
		} else {
			expression_message(data, "PAR027", "The type constructor needs parameters in brackets.", "Write '[' before the parameters and ']' after them.")
		}
		frame.phase = .Matrix_Row if kind == .Kw_Matrix else .Bit_Set_Domain
		data.returned = 0
		if kind != .Kw_Matrix || !frame.type_context || expression_peek(data) != .Comma {
			expression_push(data, 1, frame.allow_newlines, kind == .Kw_Bit_Set)
		}
	}
	return true
}

@(private="package")
bit_set_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	type_close_bracket(data)
	children := [?]int{frame.middle, frame.separator, frame.argument}
	parameters := type_parameters(data, frame.list_start, children[:])
	parts := [?]int{frame.operator, parameters}
	frame.left = expression_node(data, .Bit_Set_Type, frame.start, data.position, parts[:])
	frame.phase = .Tail
	frame.postfix = true
}

@(private="package")
bit_field_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	frame.argument_start = data.position
	frame.argument, frame.separator, frame.field_type, frame.field_equal = 0, 0, 0, 0
	first, last := 0, 0
	for {
		name := 0
		if expression_peek(data) == .Identifier {
			if first != 0 {
				expression_message(data, "PAR084", "A bit-field declaration can have only one name.", "Write a separate declaration and width for each field.")
			}
			name = expression_node(data, .Name, data.position, data.position + 1)
			data.position += 1
		} else {
			expression_message(data, "PAR084", "A bit-field declaration needs a name.", "Write a field name before ':'.")
			if first == 0 && expression_peek(data) != .Colon {
				invalid := expression_node(data, .Invalid, data.position, data.position + 1)
				data.position += 1
				expression_body_append(data, frame, invalid)
				return
			}
			break
		}
		if last == 0 {first = name} else {data.nodes[last - 1].next = name}
		last = name
		if expression_peek(data) != .Comma {break}
		data.position += 1
	}
	if first != 0 {frame.argument = expression_list_node(data, .Name_List, frame.argument_start, data.position, first)}
	if expression_peek(data) == .Colon {
		frame.separator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
	} else {
		expression_message(data, "PAR085", "A bit-field name needs ':' before its type.", "Write 'name: type | width'.")
	}
	frame.phase = .Bit_Field_Field_Type
	data.returned = 0
	if expression_peek(data) != .Or {type_push(data, false)} else {
		expression_message(data, "PAR025", "A bit-field declaration needs a type before '|'.", "Write 'name: type | width'.")
	}
}

@(private="package", require_results)
expression_specialized_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	#partial switch frame.phase {
	case .Matrix_Row:
		frame.middle = data.returned
		if kind == .Comma {
			frame.separator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
		} else {
			expression_message(data, "PAR082", "A matrix type needs a comma between its row and column counts.", "Write 'matrix[rows, columns]element_type'.")
		}
		frame.phase = .Matrix_Column
		data.returned = 0
		if !frame.type_context || expression_peek(data) != .Close_Bracket {expression_push(data, 1, frame.allow_newlines, false)}
		return true
	case .Matrix_Column:
		frame.argument = data.returned
		type_header_complete(data, frame)
		return true
	case .Bit_Set_Domain:
		frame.middle = data.returned
		if kind == .Semicolon || kind == .Comma {
			if kind != .Semicolon || data.tokens[data.position].synthetic {
				expression_message(data, "PAR083", "A bit-set backing type needs an explicit ';' separator.", "Write 'bit_set[domain; backing_type]'.")
			}
			frame.separator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			frame.phase = .Bit_Set_Backing
			type_push(data, frame.allow_newlines)
		} else {
			bit_set_complete(data, frame)
		}
		return true
	case .Bit_Set_Backing:
		frame.argument = data.returned
		bit_set_complete(data, frame)
		return true
	case .Bit_Field_Field_Type:
		frame.field_type = data.returned
		if kind == .Or {
			frame.field_equal = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
		} else {
			expression_message(data, "PAR085", "A bit-field type needs '|' before its width.", "Write 'name: type | width'.")
		}
		frame.spread = data.position
		frame.phase = .Bit_Field_Width
		data.returned = 0
		if !frame.type_context || (expression_peek(data) != .Close_Brace && expression_peek(data) != .Comma) {
			expression_push(data, 1, false, false, header_context = true, stop_in = true, constraint_operand = true)
		}
		return true
	case .Bit_Field_Width:
		width := 0
		if data.returned != 0 {
			children := [?]int{data.returned}
			width = expression_node(data, .Bit_Width, frame.spread, data.position, children[:])
		}
		tag := 0
		#partial switch kind {
		case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String:
			tag = expression_node(data, .Literal_Expression, data.position, data.position + 1)
			data.position += 1
		}
		if data.position == frame.argument_start {
			expression_body_append(data, frame, 0)
		} else {
			children := [?]int{frame.argument, frame.separator, frame.field_type, frame.field_equal, width, tag}
			field := expression_node(data, .Bit_Field_Declaration, frame.argument_start, data.position, children[:])
			expression_body_append(data, frame, field)
		}
		return true
	}
	return false
}
