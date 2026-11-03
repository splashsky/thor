package lexer

import "../source"
import "../diagnostic"

Token_Index :: distinct u32

Token_Range :: struct {
	file: source.File_ID,
	start: Token_Index,
	end: Token_Index,
}

Token :: struct {
	kind: Kind,
	span: source.Span,
	malformed: bool,
	diagnostic_start, diagnostic_count: int,
}

Result :: struct {
	token_count: int,
	diagnostic_count: int,
	has_errors: bool,
	diagnostic_text_bytes: int,
}

Error :: enum {
	None,
	Invalid_Source,
	Invalid_Token,
	Insufficient_Buffers,
	Too_Large,
}

Grow_Buffers :: proc(user_data: rawptr, tokens: ^[]Token, messages: ^[]diagnostic.Message, token_count, message_count: int) -> bool
Allocate_Text :: proc(user_data: rawptr, byte_count: int) -> ([]u8, bool)

@(require_results)
measure :: proc(snapshot: source.Snapshot) -> (Result, Error) {
	return process(snapshot, nil, nil, nil, false)
}

@(require_results)
scan :: proc(snapshot: source.Snapshot, tokens: []Token, messages: []diagnostic.Message, text: []u8 = nil) -> (Result, Error) {
	required, error := measure(snapshot)
	if error != .None {
		return {}, error
	}
	if len(tokens) < required.token_count || len(messages) < required.diagnostic_count || len(text) < required.diagnostic_text_bytes {
		return required, .Insufficient_Buffers
	}
	token_buffer, message_buffer := tokens, messages
	return process(snapshot, &token_buffer, &message_buffer, text, true)
}

@(require_results)
scan_preallocated :: proc(snapshot: source.Snapshot, tokens: []Token, messages: []diagnostic.Message, text: []u8 = nil) -> (Result, Error) {
	token_buffer, message_buffer := tokens, messages
	return process(snapshot, &token_buffer, &message_buffer, text, true)
}

@(require_results)
scan_growing :: proc(snapshot: source.Snapshot, tokens: ^[]Token, messages: ^[]diagnostic.Message, grow: Grow_Buffers, allocate_text: Allocate_Text, user_data: rawptr) -> (Result, Error) {
	if tokens == nil || messages == nil {return {}, .Insufficient_Buffers}
	return process(snapshot, tokens, messages, nil, true, grow, allocate_text, user_data)
}

@(require_results)
spelling :: proc "contextless" (snapshot: source.Snapshot, token: Token) -> (string, Error) {
	if source.validate_span(snapshot, token.span) != .None {
		return "", .Invalid_Token
	}
	view, _ := source.view(snapshot)
	return view.text[int(token.span.start):int(token.span.end)], .None
}
