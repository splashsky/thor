package parser

import "../lexer"

@(private="package", require_results)
label_attachment :: proc "contextless" (kind: lexer.Kind) -> bool {
	return kind == .Open_Brace || kind == .Kw_If || kind == .Kw_For || kind == .Kw_Switch
}

@(private="package", require_results)
label_invalid_attachment :: proc "contextless" (kind: lexer.Kind) -> bool {
	#partial switch kind {
	case .Kw_When, .Kw_Do, .Kw_Return, .Kw_Defer, .Kw_Break, .Kw_Continue, .Kw_Fallthrough: return true
	}
	return false
}

@(private="package")
label_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, list: int, attachment: lexer.Kind) {
	s := &frame.statement
	name := list
	if s.list_count == 1 {
		name = data.nodes[list - 1].first
		data.used -= 1
		if name != 0 && data.nodes[name - 1].node.kind == .Identifier_Expression && data.tokens[int(data.nodes[name - 1].node.tokens.start)].kind == .Identifier {
			data.nodes[name - 1].node.kind = .Name
		} else {
			expression_message(data, "PAR072", "A label needs a plain identifier as its name.", "Write a name without parentheses, selectors, or other expressions before ':'.", frame.start)
		}
	} else {
		expression_message(data, "PAR072", "A labeled statement needs exactly one label name.", "Write one name before ':'.", frame.start)
	}
	if s.prefix != 0 {
		expression_message(data, "PAR073", "A label cannot have a 'using' prefix.", "Write the label name directly before ':'.", frame.start)
	}
	if !label_attachment(attachment) {
		expression_message(data, "PAR073", "A label must precede a block, 'if', 'for', or 'switch'.", "Attach the label to one of those constructs.", data.position + 1)
	}
	s.colon = expression_node(data, .Operator, data.position, data.position + 1)
	data.position += 1
	children := [?]int{s.prefix, name, s.colon}
	s.names = expression_node(data, .Label_Declaration, frame.start, data.position, children[:])
	frame.phase = .Statement_Label
	statement_push(data, scope = s.scope)
}
