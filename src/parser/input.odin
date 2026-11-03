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
valid_stream_token :: proc "contextless" (snapshot: source.Snapshot, token: lexer.Token, index, count: int, length, position: u64) -> bool {
	if token.kind > .Backslash || source.validate_span(snapshot, token.span) != .None || token.span.start != position {return false}
	if token.kind == .EOF {
		return index == count - 1 && token.span.start == length && token.span.end == length && !token.malformed
	}
	return token.span.end != token.span.start && index != count - 1
}

@(private="package", require_results)
valid_stream :: proc "contextless" (snapshot: source.Snapshot, raw: []lexer.Token, length: u64) -> bool {
	if len(raw) == 0 || u64(len(raw)) > u64(max(u32)) {return false}
	position: u64
	for token, i in raw {
		if !valid_stream_token(snapshot, token, i, len(raw), length, position) {return false}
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
		if state.result.token_count >= len(state.output) {
			state.error = .Insufficient_Buffers
			return
		}
		state.output[state.result.token_count] = Input_Token{token.kind, token.span, lexer.Token_Index(origin), synthetic}
	}
	state.result.token_count += 1
}

@(private="package", require_results)
input_process :: proc(snapshot: source.Snapshot, raw: []lexer.Token, output: []Input_Token, messages: []diagnostic.Message, publish: bool) -> (Input_Result, Input_Error) {
	view, source_error := source.view(snapshot)
	if source_error != .None {
		return {}, .Invalid_Source
	}
	if len(raw) == 0 || u64(len(raw)) > u64(max(u32)) {
		return {}, .Invalid_Stream
	}
	state := Input_State{output = output, messages = messages, publish = publish}
	pending := false
	position: u64
	for token, i in raw {
		if state.error != .None {break}
		if !valid_stream_token(snapshot, token, i, len(raw), u64(len(view.text)), position) {return {}, .Invalid_Stream}
		position = token.span.end
		state.result.has_errors = state.result.has_errors || token.malformed || token.kind == .Invalid
		if token.kind == .Backslash {
			pending = false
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

@(require_results)
normalize_preallocated :: proc(snapshot: source.Snapshot, raw: []lexer.Token, output: []Input_Token, messages: []diagnostic.Message) -> (Input_Result, Input_Error) {
	return input_process(snapshot, raw, output, messages, true)
}
