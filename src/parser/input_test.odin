package parser

import "../source"
import "../lexer"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(private="package")
check_input :: proc(t: ^testing.T, text: string, expected: []lexer.Kind, errors := 0) {
	snapshot, creation_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	raw: [256]lexer.Token
	lexical_messages: [64]diagnostic.Message
	lexical_text: [4096]u8
	lexical, lexical_error := lexer.scan(snapshot, raw[:], lexical_messages[:], lexical_text[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {
		return
	}
	output: [512]Input_Token
	single_output: [512]Input_Token
	messages: [64]diagnostic.Message
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	required, measure_error := measure_input(snapshot, raw[:lexical.token_count])
	result, error := normalize_input(snapshot, raw[:lexical.token_count], output[:], messages[:])
	single, single_error := normalize_preallocated(snapshot, raw[:lexical.token_count], single_output[:], nil)
	context.allocator = previous
	if !testing.expect_value(t, measure_error, Input_Error.None) || !testing.expect_value(t, error, Input_Error.None) ||
	   !testing.expect_value(t, single_error, Input_Error.None) {
		return
	}
	testing.expect_value(t, result, required)
	testing.expect_value(t, single, result)
	testing.expect_value(t, result.token_count, len(expected))
	testing.expect_value(t, result.diagnostic_count, errors)
	testing.expect_value(t, result.has_errors, errors > 0 || lexical.has_errors)
	for token, i in output[:result.token_count] {
		testing.expect_value(t, single_output[i], token)
		if i < len(expected) {
			testing.expect_value(t, token.kind, expected[i])
		}
		if !testing.expect(t, u64(token.origin) < u64(lexical.token_count)) {
			continue
		}
		origin := raw[int(token.origin)]
		testing.expect_value(t, source.validate_span(snapshot, token.span), source.Error.None)
		if token.synthetic {
			testing.expect_value(t, token.kind, lexer.Kind.Semicolon)
			testing.expect_value(t, token.span.start, token.span.end)
			testing.expect(t, origin.kind == .Newline || origin.kind == .EOF)
			point := origin.span.start if origin.kind == .EOF else origin.span.end - 1
			testing.expect_value(t, token.span.start, point)
		} else {
			testing.expect_value(t, token.kind, origin.kind)
			testing.expect_value(t, token.span, origin.span)
		}
	}
	for message in messages[:result.diagnostic_count] {
		testing.expect(t, diagnostic.validate(message))
		testing.expect_value(t, message.code, "PAR001")
		testing.expect_value(t, source.validate_span(snapshot, message.primary), source.Error.None)
	}
}

@(test)
preallocated_normalization_checks_capacity_and_invalid_streams :: proc(t: ^testing.T) {
	snapshot, creation_error := source.create_snapshot(1, "input", "a", context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	raw := [?]lexer.Token{{kind = .Identifier, span = source.Span{1, 0, 1}}, {kind = .EOF, span = source.Span{1, 1, 1}}}
	output: [3]Input_Token
	short, short_error := normalize_preallocated(snapshot, raw[:], output[:1], nil)
	testing.expect_value(t, short_error, Input_Error.Insufficient_Buffers)
	testing.expect_value(t, short, Input_Result{})
	raw[1].span.file = 2
	invalid, invalid_error := normalize_preallocated(snapshot, raw[:], output[:], nil)
	testing.expect_value(t, invalid_error, Input_Error.Invalid_Stream)
	testing.expect_value(t, invalid, Input_Result{})
	_, empty_error := normalize_preallocated(snapshot, nil, output[:], nil)
	testing.expect_value(t, empty_error, Input_Error.Invalid_Stream)
	_, source_error := normalize_preallocated(nil, raw[:], output[:], nil)
	testing.expect_value(t, source_error, Input_Error.Invalid_Source)
}

@(test)
newlines_eof_and_explicit_semicolons_have_provenance :: proc(t: ^testing.T) {
	expected := [?]lexer.Kind{.Identifier, .Semicolon, .Identifier, .Semicolon, .EOF}
	check_input(t, "a\nb", expected[:])
	check_input(t, "a\r\nb", expected[:])
	check_input(t, "a;\nb;", expected[:])
	empty := [?]lexer.Kind{.EOF}
	check_input(t, "", empty[:])
}

@(test)
comments_preserve_pending_separators_without_using_interior_newlines :: proc(t: ^testing.T) {
	expected := [?]lexer.Kind{.Identifier, .Add, .Identifier, .Semicolon, .Identifier, .Semicolon, .EOF}
	check_input(t, "a /*\n*/ + b\nc", expected[:])
	line_comment := [?]lexer.Kind{.Identifier, .Semicolon, .Identifier, .Semicolon, .EOF}
	check_input(t, "a // comment\nb", line_comment[:])
	operator := [?]lexer.Kind{.Identifier, .Add, .Identifier, .Semicolon, .EOF}
	check_input(t, "a +\nb", operator[:])
}

@(test)
continuations_suppress_separators :: proc(t: ^testing.T) {
	expected := [?]lexer.Kind{.Identifier, .Add, .Identifier, .Semicolon, .EOF}
	check_input(t, "a \\\n+ b", expected[:])
	check_input(t, "a \\ \\\n+ b", expected[:])
	check_input(t, "a \\\n\n+ b", expected[:])
	check_input(t, "a \\ + b", expected[:])
	check_input(t, "a \\ // comment\n+ b", expected[:])
	check_input(t, "a \\ /*\n*/ + b", expected[:])
	eof := [?]lexer.Kind{.Identifier, .EOF}
	check_input(t, "a\\", eof[:])
	check_input(t, "a\\\n", eof[:])
}

@(test)
special_statement_endings_and_file_tags_are_retained :: proc(t: ^testing.T) {
	expected := [?]lexer.Kind{.File_Tag, .Kw_Return, .Semicolon, .Kw_Context, .Semicolon, .Pointer, .Semicolon, .Question, .Semicolon, .Not, .Semicolon, .Kw_Typeid, .Semicolon, .Undefined, .Semicolon, .EOF}
	check_input(t, "#+vet !tabs\nreturn\ncontext\n^\n?\n!\ntypeid\n---", expected[:])
}

@(test)
lexical_errors_prevent_success_even_when_their_messages_belong_to_the_lexer :: proc(t: ^testing.T) {
	expected := [?]lexer.Kind{.Identifier, .Invalid, .Semicolon, .EOF}
	check_input(t, "a §\n", expected[:])
}

@(test)
invalid_streams_and_short_buffers_do_not_publish_output :: proc(t: ^testing.T) {
	snapshot, creation_error := source.create_snapshot(1, "input", "a", context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	raw := [?]lexer.Token{{kind = .Identifier, span = source.Span{1, 0, 1}}, {kind = .EOF, span = source.Span{1, 1, 1}}}
	sentinel := Input_Token{kind = .Kw_Return, span = source.Span{77, 1, 2}}
	output := [?]Input_Token{sentinel, sentinel, sentinel}
	messages := [?]diagnostic.Message{{code = "sentinel"}}
	required, error := normalize_input(snapshot, raw[:], output[:1], messages[:])
	testing.expect_value(t, error, Input_Error.Insufficient_Buffers)
	testing.expect_value(t, required.token_count, 3)
	_, missing_eof := normalize_input(snapshot, raw[:1], output[:], messages[:])
	testing.expect_value(t, missing_eof, Input_Error.Invalid_Stream)
	raw[0].span.file = 2
	_, wrong_file := normalize_input(snapshot, raw[:], output[:], messages[:])
	testing.expect_value(t, wrong_file, Input_Error.Invalid_Stream)
	_, nil_source := normalize_input(nil, raw[:], output[:], messages[:])
	testing.expect_value(t, nil_source, Input_Error.Invalid_Source)
	for token in output {
		testing.expect_value(t, token, sentinel)
	}
	testing.expect_value(t, messages[0].code, "sentinel")
}

@(test)
continuations_do_not_require_normalizer_finding_capacity :: proc(t: ^testing.T) {
	snapshot, creation_error := source.create_snapshot(1, "input", "a\\b", context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	raw: [8]lexer.Token
	messages: [8]diagnostic.Message
	lexical, _ := lexer.scan(snapshot, raw[:], messages[:])
	sentinel := Input_Token{kind = .Kw_Return}
	output := [?]Input_Token{sentinel, sentinel, sentinel, sentinel}
	result, error := normalize_input(snapshot, raw[:lexical.token_count], output[:], nil)
	testing.expect_value(t, error, Input_Error.None)
	testing.expect_value(t, result.diagnostic_count, 0)
	testing.expect_value(t, result.token_count, 4)
}
