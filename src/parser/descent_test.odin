package parser

import "../diagnostic"
import "../source"
import "core:testing"

@(test)
descent_expect_reports_token_and_advances :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main\nvalue :: (1; 2)\n", &fixture) {return}
	position := 0
	for token, i in fixture.tokens[:fixture.input.token_count] {
		if token.kind == .Semicolon && !token.synthetic {position = i; break}
	}
	messages: [2]diagnostic.Message
	text: [128]u8
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], position = position, messages = messages[:], text = text[:]}
	descent_expect(&state, .Close_Paren, ")")
	testing.expect_value(t, state.message_count, 1)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected ')', got ';'")
	testing.expect_value(t, messages[0].primary.start, fixture.tokens[position].span.start)
	testing.expect_value(t, messages[0].primary.end, messages[0].primary.start)
	testing.expect_value(t, state.position, position + 1)
	testing.expect(t, !state.halted && !state.capacity_exceeded)
}

@(test)
descent_expect_eof_stops_and_capacity_is_atomic :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main\n", &fixture) {return}
	messages: [1]diagnostic.Message
	text: [128]u8
	eof := fixture.input.token_count - 1
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], position = eof, messages = messages[:], text = text[:]}
	descent_expect(&state, .Close_Paren, ")")
	testing.expect(t, state.halted)
	testing.expect_value(t, state.position, eof)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected ')', got 'EOF'")
	messages[0].code = "sentinel"
	state = Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], position = eof, messages = messages[:], text = text[:2]}
	descent_expect(&state, .Close_Paren, ")")
	testing.expect(t, state.capacity_exceeded)
	testing.expect_value(t, state.message_count, 0)
	testing.expect_value(t, state.text_count, 0)
	testing.expect_value(t, messages[0].code, "sentinel")
}

@(test)
descent_separator_reports_previous_end_and_recovers :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main\nmain :: proc() { a := 1 b := 2 }\n", &fixture) {return}
	current := 0
	for token, i in fixture.tokens[:fixture.input.token_count] {
		if token.kind == .Integer && i + 1 < fixture.input.token_count && fixture.tokens[i + 1].kind == .Identifier {
			current = i + 1
			break
		}
	}
	messages: [1]diagnostic.Message
	text: [128]u8
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], position = current, previous = current - 1, messages = messages[:], text = text[:]}
	descent_separator(&state)
	testing.expect_value(t, state.message_count, 1)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected ';', got identifier")
	testing.expect_value(t, messages[0].primary.start, fixture.tokens[current - 1].span.end)
	testing.expect_value(t, messages[0].primary.end, messages[0].primary.start)
	testing.expect_value(t, fixture.tokens[state.position].kind, .Semicolon)
}

@(test)
descent_recovery_advances_after_repeated_stops :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main\nif condition {}\n", &fixture) {return}
	position := 0
	for token, i in fixture.tokens[:fixture.input.token_count] {
		if token.kind == .Kw_If {position = i; break}
	}
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], position = position}
	for _ in 0..<7 {
		descent_next_statement(&state)
		testing.expect_value(t, state.position, position)
	}
	descent_next_statement(&state)
	testing.expect(t, state.position > position)
	testing.expect_value(t, fixture.tokens[state.position].kind, .Semicolon)
}
