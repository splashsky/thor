package parser

import "../source"
import "../lexer"
import "../syntax"
import "../diagnostic"

@(require_results)
measure_type :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool) -> (Type_Result, Expression_Error) {
	result, error := measure_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, .Type)
	return Type_Result{result.node_count, result.diagnostic_count, result.region_count, result.expression, result.has_errors}, error
}

@(require_results)
parse_type :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool, nodes: []syntax.Node, messages: []diagnostic.Message) -> (Type_Result, Expression_Error) {
	result, error := parse_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, .Type, nodes, messages)
	return Type_Result{result.node_count, result.diagnostic_count, result.region_count, result.expression, result.has_errors}, error
}

@(private="package")
type_push :: proc(data: ^Expression_Data, allow_newlines: bool, typeid_specialization := false, stop_hash := false) {
	expression_push(data, 8, allow_newlines, false, true)
	data.frames[data.depth - 1].typeid_specialization = typeid_specialization
	data.frames[data.depth - 1].stop_hash = stop_hash
}

@(private="package")
type_close_bracket :: proc(data: ^Expression_Data) {
	if expression_peek(data) == .Close_Bracket {
		data.position += 1
	} else {
		expression_message(data, "PAR027", "The type parameters need a closing ']'.", "Close the type parameters before writing the element type.")
	}
}

@(private="package", require_results)
type_parameters :: proc(data: ^Expression_Data, start: int, children: []int) -> int {
	if start == data.position {return 0}
	return expression_node(data, .Type_Parameters, start, data.position, children)
}

@(private="package")
type_header_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	type_close_bracket(data)
	children := [?]int{frame.middle, frame.separator, frame.argument}
	frame.first = type_parameters(data, frame.list_start, children[:])
	frame.phase = .Type_Element
	type_push(data, frame.allow_newlines, stop_hash = frame.stop_hash)
}

@(private="package", require_results)
expression_type_operand :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	#partial switch kind {
	case .Pointer, .Kw_Distinct:
		frame.operator = expression_node(data, .Operator, data.position, data.position + 1)
		frame.constructor = .Pointer_Type if kind == .Pointer else .Distinct_Type
		frame.first = 0
		data.position += 1
		frame.phase = .Type_Element
		type_push(data, frame.allow_newlines, stop_hash = frame.stop_hash)
		return true
	case .Kw_Cast, .Kw_Transmute:
		if frame.type_context {return false}
		frame.operator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		frame.list_start = data.position
		if expression_peek(data) == .Open_Paren {
			data.position += 1
		} else {
			expression_message(data, "PAR029", "A cast needs a parenthesized destination type.", "Write the destination type in parentheses before the value.")
		}
		frame.phase = .Cast_Type
		type_push(data, false)
		return true
	case .Kw_Map:
		frame.constructor = .Map_Type
		frame.operator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		frame.list_start = data.position
		if expression_peek(data) == .Open_Bracket {
			data.position += 1
		} else {
			expression_message(data, "PAR027", "A map type needs its key type in brackets.", "Write 'map[key_type]value_type'.")
		}
		frame.phase = .Type_Map_Key
		data.returned = 0
		if !frame.type_context || expression_peek(data) != .Close_Bracket {expression_push(data, 1, frame.allow_newlines, false)}
		return true
	case .Open_Bracket:
		frame.list_start = data.position
		frame.operator, frame.middle, frame.separator, frame.argument = 0, 0, 0, 0
		data.position += 1
		next := expression_peek(data)
		if next == .Close_Bracket {
			frame.constructor = .Slice_Type
			type_header_complete(data, frame)
		} else if next == .Pointer || next == .Question {
			frame.constructor = .Multi_Pointer_Type if next == .Pointer else .Array_Type
			frame.middle = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			type_header_complete(data, frame)
		} else if next == .Kw_Dynamic {
			frame.constructor = .Dynamic_Array_Type
			frame.middle = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			separator := expression_peek(data)
			if separator == .Semicolon || separator == .Comma {
				if separator != .Semicolon || data.tokens[data.position].synthetic {
					expression_message(data, "PAR028", "A dynamic array capacity needs an explicit ';' separator.", "Write '[dynamic; capacity]element_type'.")
				}
				frame.separator = expression_node(data, .Operator, data.position, data.position + 1)
				data.position += 1
				frame.phase = .Type_Capacity
				data.returned = 0
				if !frame.type_context || expression_peek(data) != .Close_Bracket {expression_push(data, 1, frame.allow_newlines, false)}
			} else {
				type_header_complete(data, frame)
			}
		} else {
			frame.constructor = .Array_Type
			frame.phase = .Type_Header
			expression_push(data, 1, !frame.type_context || frame.allow_newlines, false)
		}
		return true
	}
	return false
}

@(private="package", require_results)
type_argument_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) -> int {
	if expression_peek(data) == .Close_Paren {
		data.position += 1
	} else {
		expression_message(data, "PAR029", "The destination type needs a closing ')'.", "Close the type with ')' before continuing the expression.")
	}
	if frame.list_start == data.position {return 0}
	children := [?]int{data.returned}
	return expression_node(data, .Type_Argument, frame.list_start, data.position, children[:])
}

@(private="package", require_results)
expression_type_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	#partial switch frame.phase {
	case .Type_Header, .Type_Map_Key:
		frame.middle = data.returned
		type_header_complete(data, frame)
		return true
	case .Type_Capacity:
		frame.argument = data.returned
		if frame.argument != 0 {frame.constructor = .Fixed_Dynamic_Array_Type}
		type_header_complete(data, frame)
		return true
	case .Type_Element:
		children := [?]int{frame.operator, frame.first, data.returned}
		frame.left = expression_node(data, frame.constructor, frame.start, data.position, children[:])
		frame.phase = .Tail
		frame.postfix = true
		return true
	case .Cast_Type:
		frame.first = type_argument_complete(data, frame)
		frame.phase = .Cast_Value
		expression_push(data, 8, frame.allow_newlines, frame.allow_ranges, header_context = frame.header_context, stop_in = frame.stop_in, constraint_operand = frame.constraint_operand, stop_hash = frame.stop_hash)
		return true
	case .Cast_Value:
		children := [?]int{frame.operator, frame.first, data.returned}
		frame.left = expression_node(data, .Cast_Expression, frame.start, data.position, children[:])
		frame.phase = .Tail
		frame.postfix = false
		return true
	case .Assert_Type:
		argument := type_argument_complete(data, frame)
		children := [?]int{frame.left, frame.operator, argument}
		frame.left = expression_node(data, .Type_Assertion_Expression, frame.start, data.position, children[:])
		frame.phase = .Tail
		frame.postfix = true
		return true
	}
	return false
}
