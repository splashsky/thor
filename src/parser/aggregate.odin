package parser

import "../lexer"
import "../syntax"

@(private="package", require_results)
expression_literal_type :: proc "contextless" (data: ^Expression_Data, node: int) -> bool {
	current := node
	for current != 0 {
		#partial switch data.nodes[current - 1].node.kind {
		case .Parenthesized_Expression:
			current = data.nodes[current - 1].first
		case .Type_Directive:
			current = type_directive_value(data, current)
		case .Identifier_Expression:
			return data.tokens[int(data.nodes[current - 1].node.tokens.start)].kind == .Identifier
		case .Selector_Expression, .Call_Expression,
		     .Array_Type, .Slice_Type, .Multi_Pointer_Type, .Dynamic_Array_Type,
		     .Fixed_Dynamic_Array_Type, .Map_Type, .Struct_Type, .Union_Type, .Enum_Type,
		     .Matrix_Type, .Bit_Set_Type, .Invalid:
			return true
		case: return false
		}
	}
	return false
}

@(private="package")
expression_body_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	frame.list_start = data.position
	frame.first, frame.last = 0, 0
	frame.phase = .List_Next
	data.position += 1
	if frame.constructor == .Struct_Type {frame.named_fields = procedure_named_list(data)}
}

@(private="package")
expression_aggregate_header :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	record := frame.constructor == .Struct_Type || frame.constructor == .Union_Type
	if record && data.position + 1 < data.end && data.tokens[data.position].synthetic && data.tokens[data.position + 1].kind == .Hash {
		expression_message(data, "PAR032", "Header tags need to stay together before the aggregate body.", "Write the tags on one line, or move the newline before the body.")
		data.position += 1
	}
	if data.position < data.end && data.tokens[data.position].synthetic && data.position + 1 < data.end && (data.tokens[data.position + 1].kind == .Open_Brace || data.tokens[data.position + 1].kind == .Kw_Where) {
		data.position += 1
	}
	kind := expression_peek(data)
	if kind == .Hash && record && frame.procedure.where_clause == 0 {
		frame.phase = .Aggregate_Tag_Start
		return
	}
	aggregate_tags_complete(data, frame)
	if kind == .Open_Paren && record && frame.procedure.parameters == 0 && frame.tags.first == 0 {
		frame.procedure.record_parameters = true
		procedure_list_start(data, frame, false)
	} else if kind == .Kw_Where && record && frame.procedure.where_clause == 0 {
		frame.procedure.record_parameters = true
		procedure_where_start(data, frame)
	} else if kind == .Hash {
		data.handoff = true
	} else if kind == .Open_Brace {
		expression_body_start(data, frame)
	} else {
		expression_message(data, "PAR032", "The aggregate type needs a body in braces.", "Write '{' before the fields and '}' after them.")
		children := [?]int{frame.operator, frame.procedure.parameters, frame.middle, frame.tags.list, frame.procedure.where_clause}
		frame.left = expression_node(data, frame.constructor, frame.start, data.position, children[:])
		frame.phase = .Tail
		frame.postfix = true
	}
}

@(private="package", require_results)
expression_aggregate_operand :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	#partial switch kind {
	case .Open_Brace:
		if frame.type_context {return false}
		frame.constructor = .Composite_Expression
		expression_body_start(data, frame)
		return true
	case .Kw_Struct, .Kw_Union, .Kw_Enum:
		frame.constructor = .Struct_Type
		if kind == .Kw_Union {frame.constructor = .Union_Type}
		if kind == .Kw_Enum {frame.constructor = .Enum_Type}
		frame.operator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		if kind == .Kw_Enum && expression_peek(data) != .Open_Brace {
			frame.phase = .Aggregate_Base
			type_push(data, false)
		} else {
			expression_aggregate_header(data, frame)
		}
		return true
	}
	return false
}

@(private="package")
expression_body_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	if frame.constructor == .Struct_Type && !frame.named_fields && frame.first != frame.last {
		field := frame.first
		for field != 0 {
			prefix := data.nodes[field - 1].first
			if prefix != 0 && data.nodes[prefix - 1].node.kind == .Operator {
				expression_message(data, "PAR035", "An unnamed 'using' field must be the only field in the list.", "Give each field its own name and type declaration.", int(data.nodes[prefix - 1].node.tokens.start))
			}
			field = data.nodes[field - 1].next
		}
	}
	if expression_peek(data) == .Close_Brace {
		data.position += 1
	} else {
		expression_message(data, "PAR031", "The field or element list needs a closing '}'.", "Close the list with '}'.")
	}
	list_kind := syntax.Kind.Element_List if frame.constructor == .Composite_Expression else syntax.Kind.Field_List
	list := expression_list_node(data, list_kind, frame.list_start, data.position, frame.first)
	if frame.constructor == .Composite_Expression {
		children := [?]int{frame.left, list}
		frame.left = expression_node(data, frame.constructor, frame.start, data.position, children[:])
	} else {
		children := [?]int{frame.operator, frame.procedure.parameters, frame.middle, frame.tags.list, frame.procedure.where_clause, list}
		frame.left = expression_node(data, frame.constructor, frame.start, data.position, children[:])
	}
	frame.phase = .Tail
	frame.postfix = true
}

@(private="package")
expression_body_append :: proc(data: ^Expression_Data, frame: ^Expression_Frame, item: int) {
	value := item
	kind := expression_peek(data)
	if value == 0 && data.position == frame.argument_start && kind != .EOF && kind != .Close_Brace && kind != .Close_Paren && kind != .Close_Bracket && kind != .Kw_Case && kind != .Comma && kind != .Semicolon {
		value = expression_node(data, .Invalid, data.position, data.position + 1)
		data.position += 1
	}
	if value != 0 {
		if frame.last == 0 {frame.first = value} else {data.nodes[frame.last - 1].next = value}
		data.nodes[value - 1].next = 0
		frame.last = value
	}
	kind = expression_peek(data)
	if kind == .Comma {
		data.position += 1
		frame.phase = .List_Next
	} else if kind == .Close_Brace || kind == .EOF || kind == .Close_Paren || kind == .Close_Bracket || kind == .Kw_Case {
		expression_body_complete(data, frame)
	} else if kind == .Semicolon {
		point := data.position
		data.position += 1
		if !data.tokens[point].synthetic || expression_peek(data) != .Close_Brace {
			expression_message(data, "PAR030", "Fields and elements need a comma between them.", "Add a comma after the preceding field or element.", point)
		}
		frame.phase = .List_Next
	} else {
		expression_message(data, "PAR030", "The list needs a comma between fields or elements.", "Separate fields or elements with a comma.")
		frame.phase = .List_Next
	}
}

@(private="package")
expression_field_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	frame.argument_start = data.position
	frame.spread, frame.field_type, frame.field_equal = 0, 0, 0
	frame.argument, frame.separator = 0, 0
	if expression_peek(data) == .Kw_Using {
		frame.spread = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
	}
	if !frame.named_fields {
		frame.phase = .Field_Type
		type_push(data, false)
		return
	}
	name_start := data.position
	first, last, name_count := 0, 0, 0
	for expression_peek(data) == .Identifier {
		name := expression_node(data, .Name, data.position, data.position + 1)
		if last == 0 {first = name} else {data.nodes[last - 1].next = name}
		last = name
		name_count += 1
		data.position += 1
		if expression_peek(data) != .Comma {break}
		data.position += 1
	}
	if first == 0 {
		data.handoff = true
		return
	}
	if data.position > name_start && data.tokens[data.position - 1].kind == .Comma {
		expression_message(data, "PAR033", "A field name list cannot end with a comma before ':'.", "Remove the comma before ':'.", data.position - 1)
	}
	if frame.spread != 0 && name_count > 1 {
		expression_message(data, "PAR035", "A 'using' field must have a single name.", "Write a separate field declaration for each embedded value.", name_start)
	}
	frame.argument = expression_list_node(data, .Name_List, name_start, data.position, first)
	if expression_peek(data) == .Colon {
		frame.separator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
	} else {
		expression_message(data, "PAR080", "A named structure field needs ':' before its type.", "Write 'name: type' for each named field.")
	}
	frame.phase = .Field_Type
	data.returned = 0
	if expression_peek(data) != .Assign {type_push(data, false)}
}

@(private="package")
expression_field_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame, value: int) {
	if data.position == frame.argument_start {
		expression_body_append(data, frame, 0)
		return
	}
	tag := 0
	#partial switch expression_peek(data) {
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String:
		if !frame.named_fields {
			expression_message(data, "PAR081", "An unnamed structure field cannot have a tag.", "Give the field a name before adding its tag.")
		}
		tag = expression_node(data, .Literal_Expression, data.position, data.position + 1)
		data.position += 1
	}
	children := [?]int{frame.spread, frame.argument, frame.separator, frame.field_type, frame.field_equal, value, tag}
	field := expression_node(data, .Field_Declaration, frame.argument_start, data.position, children[:])
	expression_body_append(data, frame, field)
}

@(private="package", require_results)
expression_aggregate_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	#partial switch frame.phase {
	case .Aggregate_Base:
		frame.middle = data.returned
		expression_aggregate_header(data, frame)
		return true
	case .Aggregate_Header:
		expression_aggregate_header(data, frame)
		return true
	case .List_Next:
		if kind == .Close_Brace || kind == .EOF || kind == .Close_Paren || kind == .Close_Bracket || kind == .Kw_Case {
			expression_body_complete(data, frame)
		} else if (kind == .Hash && frame.constructor == .Bit_Field_Type) || kind == .At || kind == .Dollar || kind == .Kw_Where {
			data.handoff = true
		} else if kind == .Comma || kind == .Semicolon || kind == .Colon || kind == .Kw_Else {
			expression_message(data, "PAR013", "A field or element is needed here.", "Write a field or element between separators.")
			data.position += 1
		} else if frame.constructor == .Struct_Type {
			expression_field_start(data, frame)
		} else if frame.constructor == .Bit_Field_Type {
			bit_field_start(data, frame)
		} else {
			frame.phase = .List_Item
			frame.argument_start = data.position
			if frame.constructor == .Union_Type {type_push(data, false)} else {expression_push(data, 1, false, true)}
		}
		return true
	case .List_Item:
		if kind == .Assign && frame.constructor != .Union_Type {
			frame.argument = data.returned
			frame.separator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			frame.phase = .List_Value
			expression_push(data, 1, false, true)
		} else {
			item := data.returned
			if frame.constructor == .Enum_Type && item != 0 {
				children := [?]int{item}
				item = expression_node(data, .Enum_Field, frame.argument_start, data.position, children[:])
			}
			expression_body_append(data, frame, item)
		}
		return true
	case .List_Value:
		children := [?]int{frame.argument, frame.separator, data.returned}
		node_kind := syntax.Kind.Enum_Field if frame.constructor == .Enum_Type else syntax.Kind.Element_Value
		item := expression_node(data, node_kind, frame.argument_start, data.position, children[:])
		expression_body_append(data, frame, item)
		return true
	case .Field_Type:
		frame.field_type = data.returned
		if kind == .Colon && !frame.named_fields {data.handoff = true; return true}
		if kind == .Assign {
			expression_message(data, "PAR034", "A structure field cannot have a default value.", "Set the field value when constructing an instance.")
			frame.field_equal = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			frame.phase = .Field_Default
			expression_push(data, 1, false, false)
		} else {
			expression_field_complete(data, frame, 0)
		}
		return true
	case .Field_Default:
		expression_field_complete(data, frame, data.returned)
		return true
	}
	return false
}
