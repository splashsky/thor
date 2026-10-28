package parser

import "../source"
import "../lexer"

@(private="package")
Unroll_Frame :: struct {
	hash, name, arguments, list_start, first, last, argument_start, argument, equal: int,
	bindings, in_operator, input: int,
}

@(private="package")
unroll_body_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, snapshot: source.Snapshot) {
	if data.position + 1 < data.end && data.tokens[data.position].synthetic && data.tokens[data.position + 1].kind == .Open_Brace {data.position += 1}
	kind := expression_peek(data)
	if kind == .Open_Brace || kind == .Kw_Do {foreign_file_statement(data, frame, kind)}
	loop_body_start(data, frame, snapshot)
	frame.phase = .Unroll_Body
}

@(private="package")
unroll_header :: proc(data: ^Expression_Data, frame: ^Expression_Frame, snapshot: source.Snapshot) {
	u := &frame.unroll
	if expression_peek(data) == .Kw_For {
		frame.loop.operator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
	} else {expression_message(data, "PAR130", "The unroll directive needs a 'for' iteration header.", "Write '#unroll for' or '#unroll(arguments) for', then the iteration header.")}
	start := data.position
	first, last, count := 0, 0, 0
	if expression_peek(data) != .Kw_In {
		for {
			if expression_peek(data) != .Identifier {
				expression_message(data, "PAR131", "An unroll binding must be a plain identifier.", "Write one or two names before 'in', or omit the names entirely.")
				break
			}
			name := expression_node(data, .Name, data.position, data.position + 1)
			data.position += 1
			if first == 0 {first = name} else {data.nodes[last - 1].next = name}
			last = name
			count += 1
			if expression_peek(data) != .Comma {break}
			data.position += 1
		}
		if count > 2 {expression_message(data, "PAR131", "An unroll loop can declare at most two bindings.", "Keep the value binding and optional index binding.", start)}
	}
	if first != 0 {u.bindings = expression_list_node(data, .Name_List, start, data.position, first)}
	if expression_peek(data) == .Kw_In {
		u.in_operator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
	} else {expression_message(data, "PAR132", "The unroll iteration header needs 'in'.", "Write 'in' before the range or collection expression.")}
	frame.phase = .Unroll_Input
	if loop_body_token(expression_peek(data)) || expression_peek(data) == .Kw_Case {
		expression_message(data, "PAR132", "The unroll loop needs an iteration input.", "Write a range or collection expression after 'in'.")
		data.returned = 0
	} else {expression_push(data, 1, false, true, header_context = true, stop_in = true)}
}

@(private="package")
unroll_arguments_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame, snapshot: source.Snapshot) {
	u := &frame.unroll
	if u.first == 0 {expression_message(data, "PAR128", "A parenthesized unroll directive needs at least one argument.", "Write an argument, or omit the parentheses.")}
	if expression_peek(data) == .Close_Paren {data.position += 1} else {
		expression_message(data, "PAR128", "The unroll argument list needs a closing ')'.", "Close the arguments before 'for'.")
	}
	u.arguments = expression_list_node(data, .Argument_List, u.list_start, data.position, u.first)
	unroll_header(data, frame, snapshot)
}

@(private="package")
unroll_argument_append :: proc(data: ^Expression_Data, frame: ^Expression_Frame, argument: int, snapshot: source.Snapshot) {
	u := &frame.unroll
	if argument != 0 {
		if u.first == 0 {u.first = argument} else {data.nodes[u.last - 1].next = argument}
		u.last = argument
	}
	kind := expression_peek(data)
	if kind == .Comma {
		data.position += 1
		frame.phase = .Unroll_Argument_Next
	} else if kind == .Semicolon {
		data.position += 1
		if data.tokens[data.position - 1].synthetic && expression_peek(data) == .Close_Paren {
			unroll_arguments_complete(data, frame, snapshot)
		} else {
			expression_message(data, "PAR128", "Unroll arguments need a comma between them.", "Separate arguments with ',' rather than a newline or ';'.", data.position - 1)
			frame.phase = .Unroll_Argument_Next
		}
	} else if kind == .Close_Paren || kind == .EOF || kind == .Kw_For || kind == .Open_Brace || kind == .Close_Brace || kind == .Kw_Case {
		unroll_arguments_complete(data, frame, snapshot)
	} else {
		expression_message(data, "PAR128", "Unroll arguments need a comma between them.", "Separate arguments with ','.")
		data.position += 1
		frame.phase = .Unroll_Argument_Next
	}
}

@(private="package", require_results)
unroll_directive_known :: proc "contextless" (name: string) -> bool {
	return name == "unroll"
}

@(private="package", require_results)
expression_unroll_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	u := &frame.unroll
	if frame.phase == .Statement_Start && !frame.statement.header && kind == .Hash && unroll_directive_known(basic_directive_name(data, snapshot)) {
		u.hash = expression_node(data, .Operator, data.position, data.position + 1)
		u.name = expression_node(data, .Name, data.position + 1, data.position + 2)
		data.position += 2
		if expression_peek(data) == .Open_Paren {
			u.list_start = data.position
			data.position += 1
			frame.phase = .Unroll_Argument_Next
		} else {unroll_header(data, frame, snapshot)}
		return true
	}
	#partial switch frame.phase {
	case .Unroll_Argument_Next:
		if kind == .Close_Paren || kind == .EOF || kind == .Kw_For || kind == .Open_Brace || kind == .Close_Brace || kind == .Kw_Case {
			unroll_arguments_complete(data, frame, snapshot)
		} else if kind == .Comma || kind == .Semicolon || kind == .Colon {
			expression_message(data, "PAR128", "An unroll argument needs a value here.", "Write an argument between separators.")
			data.position += 1
		} else {
			u.argument_start = data.position
			frame.phase = .Unroll_Argument
			expression_push(data, 1, false, false)
		}
		return true
	case .Unroll_Argument:
		if kind == .Assign {
			u.argument = data.returned
			if u.argument == 0 || data.nodes[u.argument - 1].node.kind != .Identifier_Expression || data.tokens[int(data.nodes[u.argument - 1].node.tokens.start)].kind != .Identifier {
				expression_message(data, "PAR129", "A named unroll argument needs a plain identifier before '='.", "Write a name followed by '= value'.", u.argument_start)
			}
			u.equal = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			frame.phase = .Unroll_Argument_Value
			expression_push(data, 1, false, false)
		} else {unroll_argument_append(data, frame, data.returned, snapshot)}
		return true
	case .Unroll_Argument_Value:
		children := [?]int{u.argument, u.equal, data.returned}
		argument := expression_node(data, .Named_Argument, u.argument_start, data.position, children[:])
		unroll_argument_append(data, frame, argument, snapshot)
		return true
	case .Unroll_Input:
		u.input = data.returned
		unroll_body_start(data, frame, snapshot)
		return true
	case .Unroll_Body:
		body := loop_body_node(data, frame, snapshot)
		children := [?]int{u.hash, u.name, u.arguments, frame.loop.operator, u.bindings, u.in_operator, u.input, body}
		expression_finish(data, expression_node(data, .Unroll_For_Statement, frame.start, data.position, children[:]))
		return true
	}
	return false
}
