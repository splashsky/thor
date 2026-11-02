package parser

import "../diagnostic"
import "../lexer"
import "../source"

@(private="package")
Descent :: struct {
	snapshot: source.Snapshot,
	tokens: []Input_Token,
	position, previous: int,
	messages: []diagnostic.Message,
	message_count: int,
	text: []u8,
	text_count: int,
	fix_position, fix_count: int,
	has_fix, halted, capacity_exceeded: bool,
}

@(private="package", require_results)
descent_token_text :: proc(state: ^Descent, index: int) -> string {
	token := state.tokens[index]
	if token.synthetic {return "newline"}
	#partial switch token.kind {
	case .EOF: return "EOF"
	case .Identifier: return "identifier"
	case .Integer: return "integer"
	case .Float: return "float"
	case .Imaginary: return "imaginary"
	case .Rune: return "rune"
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String: return "string"
	}
	view, error := source.view(state.snapshot)
	if error != .None {return ""}
	return view.text[int(token.span.start):int(token.span.end)]
}

@(private="package")
descent_message :: proc(state: ^Descent, point: source.Span, parts: []string) {
	if state.capacity_exceeded {return}
	if state.message_count >= len(state.messages) {
		state.capacity_exceeded = true
		return
	}
	size := 0
	for part in parts {
		if len(part) > len(state.text) - state.text_count - size {
			state.capacity_exceeded = true
			return
		}
		size += len(part)
	}
	start := state.text_count
	for part in parts {state.text_count += copy(state.text[state.text_count:], part)}
	state.messages[state.message_count] = diagnostic.Message{
		code = "PAR147",
		severity = .Error,
		primary = point,
		message = string(state.text[start:state.text_count]),
	}
	state.message_count += 1
}

@(private="package")
descent_advance :: proc(state: ^Descent) {
	state.previous = state.position
	if state.tokens[state.position].kind != .EOF {state.position += 1}
}

@(private="package")
descent_expect :: proc(state: ^Descent, expected: lexer.Kind, spelling: string) {
	token := state.tokens[state.position]
	if token.kind != expected {
		point := source.Span{token.span.file, token.span.start, token.span.start}
		parts := [?]string{"Syntax Error: Expected '", spelling, "', got '", descent_token_text(state, state.position), "'"}
		descent_message(state, point, parts[:])
		if token.kind == .EOF {
			state.halted = true
			return
		}
	}
	descent_advance(state)
}

@(private="package", require_results)
descent_recovery_starter :: proc "contextless" (kind: lexer.Kind) -> bool {
	#partial switch kind {
	case .Kw_Package, .Kw_Foreign, .Kw_Import, .Kw_If, .Kw_For, .Kw_When,
	     .Kw_Return, .Kw_Switch, .Kw_Defer, .Kw_Using, .Kw_Break,
	     .Kw_Continue, .Kw_Fallthrough, .Hash:
		return true
	}
	return false
}

@(private="package")
descent_next_statement :: proc(state: ^Descent) {
	for {
		kind := state.tokens[state.position].kind
		if kind == .EOF || kind == .Semicolon {return}
		if descent_recovery_starter(kind) {
			if !state.has_fix || state.position > state.fix_position {
				state.has_fix = true
				state.fix_position, state.fix_count = state.position, 0
				return
			}
			if state.position == state.fix_position && state.fix_count < 6 {
				state.fix_count += 1
				return
			}
		}
		descent_advance(state)
	}
}

@(private="package")
descent_separator :: proc(state: ^Descent) {
	token := state.tokens[state.position]
	if token.kind == .Semicolon {
		descent_advance(state)
		return
	}
	if token.kind == .EOF {return}
	previous := state.tokens[state.previous]
	before, before_error := source.locate(state.snapshot, previous.span.start)
	current, current_error := source.locate(state.snapshot, token.span.start)
	if before_error != .None || current_error != .None {return}
	if token.kind == .Close_Brace || token.kind == .Close_Paren {
		if before.line == current.line {return}
	}
	if previous.kind == .Semicolon || before.line != current.line {return}
	point := source.Span{previous.span.file, previous.span.end, previous.span.end}
	parts := [?]string{"Syntax Error: Expected ';', got ", descent_token_text(state, state.position)}
	descent_message(state, point, parts[:])
	descent_next_statement(state)
}
