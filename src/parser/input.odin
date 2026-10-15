package parser

import "../source"
import "../lexer"
import "../diagnostic"

@(private="package", require_results)
ends_statement :: proc "contextless" (kind: lexer.Kind) -> bool {
	#partial switch kind {
	case .Identifier, .Kw_Context, .Kw_Typeid, .Kw_Break, .Kw_Continue, .Kw_Fallthrough,
	     .Kw_Return, .Kw_Or_Return, .Kw_Or_Break, .Kw_Or_Continue,
	     .Integer, .Float, .Imaginary, .Rune, .String, .Raw_String, .Multiline_String, .Multiline_Raw_String,
	     .Undefined, .Question, .Pointer, .Close_Paren, .Close_Bracket, .Close_Brace,
	     .Increment, .Decrement, .Not:
		return true
	case:
		return false
	}
}

@(private="package", require_results)
valid_stream :: proc "contextless" (snapshot: source.Snapshot, raw: []lexer.Token, length: u64) -> bool {
	if len(raw) == 0 || u64(len(raw)) > u64(max(u32)) {
		return false
	}
	position: u64
	for token, i in raw {
		if token.kind > .Backslash || source.validate_span(snapshot, token.span) != .None || token.span.start != position {
			return false
		}
		if token.kind == .EOF {
			if i != len(raw) - 1 || token.span.start != length || token.span.end != length || token.malformed {
				return false
			}
		} else if token.span.end == token.span.start || i == len(raw) - 1 {
			return false
		}
		position = token.span.end
	}
	return true
}

@(private="package")
Input_State :: struct {
	output: []Input_Token,
	messages: []diagnostic.Message,
	result: Input_Result,
	error: Input_Error,
	publish: bool,
}

@(private="package")
append_input :: proc(state: ^Input_State, token: lexer.Token, origin: int, synthetic: bool) {
	if state.error != .None {
		return
	}
	if state.result.token_count == max(int) || u64(state.result.token_count) == u64(max(u32)) {
		state.error = .Too_Large
		return
	}
	if state.publish {
		state.output[state.result.token_count] = Input_Token{token.kind, token.span, lexer.Token_Index(origin), synthetic}
	}
	state.result.token_count += 1
}

@(private="package")
continuation_error :: proc(state: ^Input_State, token: lexer.Token) {
	if state.result.diagnostic_count == max(int) {
		state.error = .Too_Large
		return
	}
	if state.publish {
		state.messages[state.result.diagnostic_count] = diagnostic.Message{
			code = "PAR001",
			severity = .Error,
			primary = token.span,
			message = "A line continuation must lead to a token on a later line.",
			help = "Move the following token or comment to the next line, or remove the backslash.",
		}
	}
	state.result.diagnostic_count += 1
	state.result.has_errors = true
}

@(private="package", require_results)
input_process :: proc(snapshot: source.Snapshot, raw: []lexer.Token, output: []Input_Token, messages: []diagnostic.Message, publish: bool) -> (Input_Result, Input_Error) {
	view, source_error := source.view(snapshot)
	if source_error != .None {
		return {}, .Invalid_Source
	}
	if !valid_stream(snapshot, raw, u64(len(view.text))) {
		return {}, .Invalid_Stream
	}
	state := Input_State{output = output, messages = messages, publish = publish}
	pending := false
	continuations := -1
	for token, i in raw {
		state.result.has_errors = state.result.has_errors || token.malformed || token.kind == .Invalid
		if token.kind == .Backslash {
			pending = false
			if continuations < 0 {
				continuations = i
			}
			continue
		}
		if token.kind == .Whitespace || token.kind == .Byte_Order_Mark {
			continue
		}
		if token.kind == .Newline {
			if pending {
				point := token.span.end - 1
				span := source.Span{token.span.file, point, point}
				append_input(&state, lexer.Token{kind = .Semicolon, span = span}, i, true)
				pending = false
			}
			continue
		}
		if continuations >= 0 {
			position, _ := source.locate(snapshot, token.span.start)
			for j in continuations..<i {
				if raw[j].kind == .Backslash {
					previous, _ := source.locate(snapshot, raw[j].span.start)
					if previous.line == position.line {
						continuation_error(&state, raw[j])
					}
				}
			}
			continuations = -1
		}
		if token.kind == .Line_Comment || token.kind == .Block_Comment {
			continue
		}
		if token.kind == .EOF && pending {
			append_input(&state, lexer.Token{kind = .Semicolon, span = token.span}, i, true)
		}
		append_input(&state, token, i, false)
		if token.kind != .Invalid {
			pending = ends_statement(token.kind)
		}
	}
	if state.error != .None {
		return {}, state.error
	}
	return state.result, .None
}

@(require_results)
measure_input :: proc(snapshot: source.Snapshot, raw: []lexer.Token) -> (Input_Result, Input_Error) {
	return input_process(snapshot, raw, nil, nil, false)
}

@(require_results)
normalize_input :: proc(snapshot: source.Snapshot, raw: []lexer.Token, output: []Input_Token, messages: []diagnostic.Message) -> (Input_Result, Input_Error) {
	required, error := measure_input(snapshot, raw)
	if error != .None {
		return {}, error
	}
	if len(output) < required.token_count || len(messages) < required.diagnostic_count {
		return required, .Insufficient_Buffers
	}
	return input_process(snapshot, raw, output, messages, true)
}
