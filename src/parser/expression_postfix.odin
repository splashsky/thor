package parser

import "../lexer"
import "../syntax"

@(private="package", require_results)
expression_skips_newlines :: proc "contextless" (frame: ^Expression_Frame) -> bool {
	#partial switch frame.phase {
	case .Call_Next, .Call_Argument, .Call_Value, .Cast_Type, .Assert_Type: return false
	case .Aggregate_Base, .Aggregate_Header, .List_Next, .List_Item, .List_Value, .Field_Type, .Field_Default: return false
	case .Bit_Field_Field_Type, .Bit_Field_Width: return false
	case .Aggregate_Tag_Start, .Aggregate_Tag_Value: return false
	case .Procedure_Next, .Procedure_Parameter_Type, .Procedure_Default,
	     .Procedure_After_Parameters, .Procedure_Single_Result, .Procedure_After_Results,
	     .Procedure_Group_Next, .Procedure_Group_Entry,
	     .Procedure_Constraint,
	     .Asm_Group_Next, .Asm_Group_Value: return false
	case .Index_Start, .Index_First, .Index_Last: return true
	}
	return frame.allow_newlines
}

@(private="package")
expression_check_postfix :: proc(data: ^Expression_Data, left: int) {
	kind := data.nodes[left - 1].node.kind
	if kind == .Or_Return_Expression || kind == .Or_Branch_Expression {
		expression_message(data, "PAR024", "This postfix operation needs parentheses around the preceding control expression.", "Wrap the expression ending in 'or_return', 'or_break', or 'or_continue' in parentheses.")
	}
}

@(private="package", require_results)
expression_postfix_tail :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	#partial switch kind {
	case .Dot, .Arrow:
		expression_check_postfix(data, frame.left)
		op := expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		next := expression_peek(data)
		if kind == .Dot && next == .Open_Paren {
			frame.operator = op
			frame.list_start = data.position
			data.position += 1
			frame.phase = .Assert_Type
			expression_push(data, 8, false, false, true)
			return true
		}
		name := 0
		node_kind := syntax.Kind.Selector_Expression
		if next == .Identifier {
			name = expression_node(data, .Name, data.position, data.position + 1)
			data.position += 1
		} else if kind == .Dot && next == .Question {
			name = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			node_kind = .Type_Assertion_Expression
		} else if kind == .Dot {
			expression_message(data, "PAR018", "Syntax Error: Expected a selector", "Write a name after '.'.")
			data.messages[data.result.diagnostic_count - 1].primary.end = data.messages[data.result.diagnostic_count - 1].primary.start
			if data.position < data.end {data.position += 1}
		} else {
			expression_message(data, "PAR018", "The selector needs a field or procedure name.", "Write a name after '.' or '->'.")
		}
		children := [?]int{frame.left, op, name}
		frame.left = expression_node(data, node_kind, frame.start, data.position, children[:])
		return true
	case .Open_Paren:
		expression_check_postfix(data, frame.left)
		frame.list_start = data.position
		frame.first, frame.last = 0, 0
		frame.seen_spread = false
		frame.phase = .Call_Next
		data.position += 1
		return true
	case .Open_Bracket:
		expression_check_postfix(data, frame.left)
		frame.list_start = data.position
		frame.middle, frame.argument, frame.separator = 0, 0, 0
		frame.phase = .Index_Start
		data.position += 1
		return true
	case .Pointer, .Kw_Or_Return, .Kw_Or_Break, .Kw_Or_Continue:
		if kind == .Pointer {expression_check_postfix(data, frame.left)}
		op := expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		label := 0
		node_kind := syntax.Kind.Dereference_Expression
		if kind == .Kw_Or_Return {node_kind = .Or_Return_Expression}
		if kind == .Kw_Or_Break || kind == .Kw_Or_Continue {
			node_kind = .Or_Branch_Expression
			if expression_peek(data) == .Identifier {
				label = expression_node(data, .Name, data.position, data.position + 1)
				data.position += 1
			}
		}
		children := [?]int{frame.left, op, label}
		frame.left = expression_node(data, node_kind, frame.start, data.position, children[:])
		return true
	case .Increment, .Decrement:
		expression_message(data, "PAR017", "Increment and decrement operators cannot be used in expressions.", "Use an assignment to change the value.")
		op := expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		children := [?]int{frame.left, op}
		frame.left = expression_node(data, .Invalid, frame.start, data.position, children[:])
		return true
	}
	return false
}

@(private="package", require_results)
expression_list_node :: proc(data: ^Expression_Data, kind: syntax.Kind, start, end, first: int) -> int {
	id := expression_node(data, kind, start, end)
	data.nodes[id - 1].first = first
	child := first
	for child != 0 {
		data.nodes[child - 1].parent = id
		child = data.nodes[child - 1].next
	}
	return id
}

@(private="package")
expression_call_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	if expression_peek(data) == .Close_Paren {
		data.position += 1
	} else {
		expression_message(data, "PAR020", "The argument list needs a closing ')'.", "Close the argument list with ')'.")
	}
	list := expression_list_node(data, .Argument_List, frame.list_start, data.position, frame.first)
	children := [?]int{frame.left, list}
	frame.left = expression_node(data, .Call_Expression, frame.start, data.position, children[:])
	if frame.directive_call_only {expression_finish(data, frame.left); return}
	frame.phase = .Tail
}

@(private="package")
expression_call_append :: proc(data: ^Expression_Data, frame: ^Expression_Frame, argument: int, named: bool) {
	arg := argument
	if frame.seen_spread && !named {
		point := data.position
		if arg != 0 {point = int(data.nodes[arg - 1].node.tokens.start)}
		expression_message(data, "PAR023", "A positional argument cannot follow a spread argument.", "Place positional arguments before the spread argument.", point)
	}
	if frame.spread != 0 {
		if named {
			expression_message(data, "PAR023", "A spread marker cannot precede a named argument's name.", "Apply '..' to a positional argument's value.", frame.argument_start)
		}
		children := [?]int{frame.spread, arg}
		arg = expression_node(data, .Spread_Argument, frame.argument_start, data.position, children[:])
	}
	frame.seen_spread = frame.seen_spread || frame.spread != 0
	if arg != 0 {
		if frame.last == 0 {frame.first = arg} else {data.nodes[frame.last - 1].next = arg}
		data.nodes[arg - 1].next = 0
		frame.last = arg
	}
	kind := expression_peek(data)
	if kind == .Comma {
		data.position += 1
		frame.phase = .Call_Next
	} else if kind == .Close_Paren || kind == .EOF || kind == .Close_Bracket || kind == .Close_Brace || kind == .Kw_Case {
		expression_call_complete(data, frame)
	} else if kind == .Semicolon && data.tokens[data.position].synthetic {
		point := data.position
		data.position += 1
		if expression_peek(data) != .Close_Paren {
			data.position = point
			expression_message(data, "PAR019", "Syntax Error: Expected a comma, got a newline", "Add a comma after the preceding argument.")
			if arg != 0 {
				message := &data.messages[data.result.diagnostic_count - 1]
				message.primary = data.nodes[arg - 1].node.span
				message.primary.start = message.primary.end
			}
			data.position += 1
			frame.phase = .Call_Next
		} else {
			expression_call_complete(data, frame)
		}
	} else {
		expression_message(data, "PAR019", "The argument list needs a comma between arguments.", "Separate arguments with a comma.")
		if kind == .Semicolon {data.position += 1}
		frame.phase = .Call_Next
	}
}

@(private="package")
expression_index_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	node_kind := syntax.Kind.Index_Expression
	if frame.separator != 0 {
		separator := data.tokens[int(data.nodes[frame.separator - 1].node.tokens.start)].kind
		if separator == .Comma {
			node_kind = .Matrix_Index_Expression
			if frame.middle == 0 || frame.argument == 0 {
				expression_message(data, "PAR022", "A matrix subscript needs both row and column indices.", "Write an expression on each side of the comma.")
			}
		} else {
			node_kind = .Slice_Expression
		}
	}
	if expression_peek(data) == .Close_Bracket {
		data.position += 1
	} else {
		expression_message(data, "PAR021", "The subscript needs a closing ']'.", "Close the subscript with ']'.")
	}
	indices := [?]int{frame.middle, frame.separator, frame.argument}
	subscript := expression_node(data, .Subscript, frame.list_start, data.position, indices[:])
	children := [?]int{frame.left, subscript}
	frame.left = expression_node(data, node_kind, frame.start, data.position, children[:])
	frame.phase = .Tail
}

@(private="package", require_results)
expression_postfix_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	#partial switch frame.phase {
	case .Call_Next:
		if kind == .Close_Paren || kind == .EOF || kind == .Close_Bracket || kind == .Close_Brace || kind == .Kw_Case {
			expression_call_complete(data, frame)
		} else if kind == .Comma || kind == .Semicolon || kind == .Colon || kind == .Kw_Else {
			expression_message(data, "PAR013", "An argument needs an expression here.", "Write an argument between separators.")
			data.position += 1
		} else {
			frame.argument_start = data.position
			frame.spread = 0
			if kind == .Range {
				frame.spread = expression_node(data, .Operator, data.position, data.position + 1)
				data.position += 1
			}
			frame.phase = .Call_Argument
			expression_push(data, 1, false, frame.allow_ranges)
		}
		return true
	case .Call_Argument:
		if kind == .Assign {
			frame.argument = data.returned
			frame.separator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			frame.phase = .Call_Value
			expression_push(data, 1, false, frame.allow_ranges)
		} else {
			expression_call_append(data, frame, data.returned, false)
		}
		return true
	case .Call_Value:
		children := [?]int{frame.argument, frame.separator, data.returned}
		start := int(data.nodes[frame.separator - 1].node.tokens.start)
		if frame.argument != 0 {start = int(data.nodes[frame.argument - 1].node.tokens.start)}
		argument := expression_node(data, .Named_Argument, start, data.position, children[:])
		expression_call_append(data, frame, argument, true)
		return true
	case .Index_Start:
		frame.phase = .Index_First
		if kind == .Colon || kind == .Range || kind == .Range_Half || kind == .Range_Full {
			data.returned = 0
		} else if kind == .Close_Bracket || kind == .EOF {
			expression_message(data, "PAR013", "The subscript needs an index expression.", "Write an index, or use ':' for a slice.")
			data.returned = 0
		} else {
			expression_push(data, 1, true, false)
		}
		return true
	case .Index_First:
		frame.middle = data.returned
		if kind == .Colon || kind == .Comma || kind == .Range || kind == .Range_Half || kind == .Range_Full {
			if kind != .Colon && kind != .Comma {
				expression_message(data, "PAR022", "A slice subscript uses ':', not a range operator.", "Separate the slice bounds with ':'.")
			}
			frame.separator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			frame.phase = .Index_Last
			data.returned = 0
			if expression_peek(data) != .Close_Bracket && expression_peek(data) != .EOF {expression_push(data, 1, true, false)}
		} else {
			expression_index_complete(data, frame)
		}
		return true
	case .Index_Last:
		frame.argument = data.returned
		expression_index_complete(data, frame)
		return true
	}
	return false
}
