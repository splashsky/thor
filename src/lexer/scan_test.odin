package lexer

import "../source"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(private="package")
Growing_Test_Storage :: struct {
	tokens: [64]Token,
	messages: [16]diagnostic.Message,
	text: [8][128]u8,
	text_count: int,
	refuse_growth: bool,
	refuse_text: bool,
}

@(private="package")
grow_test_buffers :: proc(user_data: rawptr, tokens: ^[]Token, messages: ^[]diagnostic.Message, token_count, message_count: int) -> bool {
	storage := (^Growing_Test_Storage)(user_data)
	if storage.refuse_growth || token_count > len(storage.tokens) || message_count > len(storage.messages) {return false}
	if token_count > len(tokens^) {
		copy(storage.tokens[:], tokens^)
		tokens^ = storage.tokens[:]
	}
	if message_count > len(messages^) {
		copy(storage.messages[:], messages^)
		messages^ = storage.messages[:]
	}
	return true
}

@(private="package")
allocate_test_text :: proc(user_data: rawptr, byte_count: int) -> ([]u8, bool) {
	storage := (^Growing_Test_Storage)(user_data)
	if storage.refuse_text || storage.text_count >= len(storage.text) || byte_count > len(storage.text[0]) {return nil, false}
	text := storage.text[storage.text_count][:]
	storage.text_count += 1
	return text[:byte_count], true
}

@(test)
growing_scan_preserves_results_and_returns_buffers_on_failure :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "input", "a 0h1 0h12 \"\\x1\" \x00 λ", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	expected_tokens: [64]Token
	expected_messages: [16]diagnostic.Message
	expected_text: [512]u8
	expected, expected_error := scan(snapshot, expected_tokens[:], expected_messages[:], expected_text[:])
	if !testing.expect_value(t, expected_error, Error.None) {return}
	initial_tokens: [1]Token
	storage: Growing_Test_Storage
	tokens := initial_tokens[:]
	messages: []diagnostic.Message
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	result, scan_error := scan_growing(snapshot, &tokens, &messages, grow_test_buffers, allocate_test_text, rawptr(&storage))
	context.allocator = previous
	if !testing.expect_value(t, scan_error, Error.None) {return}
	testing.expect_value(t, result, expected)
	testing.expect(t, storage.text_count >= 2)
	for token, i in tokens[:result.token_count] {testing.expect_value(t, token, expected_tokens[i])}
	for message, i in messages[:result.diagnostic_count] {
		testing.expect_value(t, message.code, expected_messages[i].code)
		testing.expect_value(t, message.message, expected_messages[i].message)
		testing.expect_value(t, message.primary, expected_messages[i].primary)
	}
	failed_storage := Growing_Test_Storage{refuse_text = true}
	failed_tokens: []Token
	failed_messages: []diagnostic.Message
	failed, failed_error := scan_growing(snapshot, &failed_tokens, &failed_messages, grow_test_buffers, allocate_test_text, rawptr(&failed_storage))
	testing.expect_value(t, failed_error, Error.Insufficient_Buffers)
	testing.expect_value(t, failed, Result{})
	testing.expect(t, len(failed_tokens) > 0)
	failed_storage = Growing_Test_Storage{refuse_growth = true}
	failed_tokens, failed_messages = nil, nil
	_, growth_error := scan_growing(snapshot, &failed_tokens, &failed_messages, grow_test_buffers, allocate_test_text, rawptr(&failed_storage))
	testing.expect_value(t, growth_error, Error.Insufficient_Buffers)
}

@(test)
preallocated_scan_checks_capacity_and_matches_atomic_scan :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "input", "a 0h123 \x00", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens, expected_tokens: [16]Token
	messages, expected_messages: [4]diagnostic.Message
	text, expected_text: [128]u8
	measured, measure_error := measure(snapshot)
	if !testing.expect_value(t, measure_error, Error.None) {return}
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	_, token_error := scan_preallocated(snapshot, tokens[:0], messages[:], text[:])
	_, message_error := scan_preallocated(snapshot, tokens[:], messages[:0], text[:])
	_, text_error := scan_preallocated(snapshot, tokens[:], messages[:], text[:0])
	result, scan_error := scan_preallocated(snapshot, tokens[:], messages[:], text[:])
	expected, expected_error := scan(snapshot, expected_tokens[:], expected_messages[:], expected_text[:])
	context.allocator = previous
	testing.expect_value(t, token_error, Error.Insufficient_Buffers)
	testing.expect_value(t, message_error, Error.Insufficient_Buffers)
	testing.expect_value(t, text_error, Error.Insufficient_Buffers)
	testing.expect_value(t, scan_error, Error.None)
	testing.expect_value(t, expected_error, Error.None)
	testing.expect_value(t, result, measured)
	testing.expect_value(t, result, expected)
	for token, i in tokens[:result.token_count] {
		testing.expect_value(t, token, expected_tokens[i])
	}
	for message, i in messages[:result.diagnostic_count] {
		testing.expect_value(t, message.code, expected_messages[i].code)
		testing.expect_value(t, message.message, expected_messages[i].message)
		testing.expect_value(t, message.primary, expected_messages[i].primary)
	}
}

@(private="package")
check_stream :: proc(t: ^testing.T, text: string, expected: []Kind, codes: []string = nil, trivia := false) {
	snapshot, creation_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	tokens: [512]Token
	messages: [128]diagnostic.Message
	rendered: [8192]u8
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	required, measurement_error := measure(snapshot)
	result, scan_error := scan(snapshot, tokens[:], messages[:], rendered[:])
	context.allocator = previous
	if !testing.expect_value(t, measurement_error, Error.None) || !testing.expect_value(t, scan_error, Error.None) {
		return
	}
	testing.expect_value(t, result, required)
	testing.expect_value(t, result.diagnostic_count, len(codes))
	testing.expect_value(t, result.has_errors, len(codes) > 0)
	position: u64
	visible := 0
	for token in tokens[:result.token_count] {
		testing.expect_value(t, token.span.start, position)
		testing.expect_value(t, source.validate_span(snapshot, token.span), source.Error.None)
		text_view, spelling_error := spelling(snapshot, token)
		testing.expect_value(t, spelling_error, Error.None)
		testing.expect_value(t, text_view, text[int(token.span.start):int(token.span.end)])
		if token.kind != .EOF {
			testing.expect(t, token.span.end > token.span.start)
		} else {
			testing.expect(t, !token.malformed)
		}
		if token.kind == .Invalid {
			testing.expect(t, token.malformed)
		}
		position = token.span.end
		if expected != nil && (trivia || !is_trivia(token.kind)) {
			if testing.expect(t, visible < len(expected)) {
				testing.expect_value(t, token.kind, expected[visible])
			}
			visible += 1
		}
	}
	testing.expect_value(t, position, u64(len(text)))
	if expected != nil {
		testing.expect_value(t, visible, len(expected))
	}
	if testing.expect(t, result.token_count > 0) {
		testing.expect_value(t, tokens[result.token_count - 1].kind, Kind.EOF)
	}
	for message, i in messages[:result.diagnostic_count] {
		testing.expect(t, diagnostic.validate(message))
		testing.expect_value(t, source.validate_span(snapshot, message.primary), source.Error.None)
		_, start_error := source.locate(snapshot, message.primary.start)
		_, end_error := source.locate(snapshot, message.primary.end)
		testing.expect_value(t, start_error, source.Error.None)
		testing.expect_value(t, end_error, source.Error.None)
		if i < len(codes) {
			testing.expect_value(t, message.code, codes[i])
		}
	}
}

@(test)
vet_tag_words_stop_at_punctuation :: proc(t: ^testing.T) {
	cases := [?]struct{text: string, length: int}{
		{"", 0}, {"!style,tabs", len("!style")}, {"!!style", 1},
		{"style_bad", len("style_bad")}, {"é٣!", len("é٣")}, {"🙂bad", len("🙂")},
	}
	for item in cases {testing.expect_value(t, vet_tag_token_length(item.text), item.length)}
}

@(test)
trivia_retains_bom_crlf_comments_and_file_tags :: proc(t: ^testing.T) {
	expected := [?]Kind{.Byte_Order_Mark, .Whitespace, .Newline, .File_Tag, .Newline, .Block_Comment, .Newline, .EOF}
	check_stream(t, "\ufeff \t\r\n#+build linux\r\n/* outer /* inner */ end */\n", expected[:], trivia = true)
	empty := [?]Kind{.EOF}
	check_stream(t, "", empty[:])
}

@(test)
hash_comments_tags_and_slash_comments_are_distinct :: proc(t: ^testing.T) {
	expected := [?]Kind{.Line_Comment, .Newline, .File_Tag, .Line_Comment, .Newline, .Line_Comment, .EOF}
	check_stream(t, "#!/usr/bin/env compiler\n#+vet !tabs // comment\n//+build ignored", expected[:], trivia = true)
}

@(test)
keyword_spelling_table_maps_every_keyword_including_legacy_alias :: proc(t: ^testing.T) {
	expected := [?]Kind{
		.Kw_Import, .Kw_Foreign, .Kw_Package, .Kw_Typeid, .Kw_When,
		.Kw_Where, .Kw_If, .Kw_Else, .Kw_For, .Kw_Switch,
		.Kw_In, .Kw_Not_In, .Kw_Do, .Kw_Case, .Kw_Break,
		.Kw_Continue, .Kw_Fallthrough, .Kw_Defer, .Kw_Return, .Kw_Proc,
		.Kw_Struct, .Kw_Union, .Kw_Enum, .Kw_Bit_Set, .Kw_Bit_Field,
		.Kw_Map, .Kw_Dynamic, .Kw_Auto_Cast, .Kw_Cast, .Kw_Transmute,
		.Kw_Distinct, .Kw_Using, .Kw_Context, .Kw_Or_Else, .Kw_Or_Return,
		.Kw_Or_Break, .Kw_Or_Continue, .Kw_Asm, .Kw_Matrix, .Kw_Not_In,
		.EOF,
	}
	// `notin` keeps its legacy LEX012 finding while scanning as `not_in`.
	legacy := [?]string{"LEX012"}
	check_stream(t, "import foreign package typeid when where if else for switch in not_in do case break continue fallthrough defer return proc struct union enum bit_set bit_field map dynamic auto_cast cast transmute distinct using context or_else or_return or_break or_continue asm matrix notin", expected[:], legacy[:])
}

@(test)
keywords_identifiers_and_near_misses_remain_distinct :: proc(t: ^testing.T) {
	expected := [?]Kind{
		.Kw_Package, .Kw_Import, .Kw_Foreign, .Kw_Proc, .Kw_When, .Kw_If,
		.Kw_Not_In, .Kw_Or_Return, .Kw_Matrix, .Kw_Asm,
		.Identifier, .Identifier, .Identifier, .Identifier, .Identifier, .Identifier, .Identifier, .EOF,
	}
	check_stream(t, "package import foreign proc when if not_in or_return matrix asm packagex iffy true false nil int _", expected[:])
	legacy := [?]Kind{.Kw_Not_In, .EOF}
	codes := [?]string{"LEX012"}
	check_stream(t, "notin", legacy[:], codes[:])
}

@(test)
unicode_identifiers_use_letters_and_decimal_digits :: proc(t: ^testing.T) {
	expected := [?]Kind{.Identifier, .Identifier, .Identifier, .Identifier, .Identifier, .Invalid, .EOF}
	codes := [?]string{"LEX011"}
	check_stream(t, "λ٢ 变量 _ x2 e\u0301", expected[:], codes[:])
}

@(test)
symbols_use_longest_match_without_combining_declaration_colons :: proc(t: ^testing.T) {
	expected := [?]Kind{
		.Identifier, .Colon, .Colon, .Assign, .Identifier, .Range, .Dot, .Range_Half, .Range_Full,
		.Undefined, .Decrement, .Arrow, .Modulo_Assign, .And_Not_Assign, .Logical_And_Assign,
		.Logical_Or_Assign, .Shift_Left_Assign, .Shift_Right_Assign, .Double_Star, .Increment, .Backslash, .EOF,
	}
	check_stream(t, "a::=b ... ..< ..= --- -- -> %%= &~= &&= ||= <<= >>= ** ++ \\", expected[:])
}

@(test)
numbers_preserve_ranges_bases_exponents_and_imaginary_suffixes :: proc(t: ^testing.T) {
	expected := [?]Kind{
		.Integer, .Range_Half, .Integer, .Integer, .Float, .Float, .Float, .Imaginary, .Imaginary, .Imaginary,
		.Integer, .Integer, .Integer, .Integer, .Integer, .Float, .Float, .Float,
		.Integer, .Float, .Float, .Float, .Float, .EOF,
	}
	check_stream(t, "1..<2 0x1.2 .5 1.e2 1i 2j 3k 0b10 0o17 0d12 0zAB 0xFE 0h3c00 0h3f800000 0h3ff0000000000000 1__2 1e_2 1e 1e+ 1eabcd", expected[:])
	deferred := [?]Kind{.Integer, .Integer, .Integer, .Integer, .Integer, .EOF}
	check_stream(t, "0b2 0o9 0dFF 0zCD 0x_", deferred[:])
}

@(test)
quoted_literals_preserve_delimiters_and_escapes :: proc(t: ^testing.T) {
	expected := [?]Kind{.String, .Rune, .Rune, .Raw_String, .Multiline_String, .Multiline_Raw_String, .EOF}
	check_stream(t, "\"a\\n\\x41\\u03BB\\U0001F642\\101\\e\" 'λ' '\\n' `a\nb` \"\"\"\na\\t\nb\n\"\"\" ```\na\\xZZ\nb\n```", expected[:])
	deferred := [?]Kind{.String, .EOF}
	check_stream(t, "\"\\uD800\"", deferred[:])
}

@(test)
malformed_literals_report_conditions_and_recover_at_newlines :: proc(t: ^testing.T) {
	Example :: struct { text: string, kind: Kind, code: string }
	examples := [?]Example{
		{"0x", .Invalid, "LEX004"},
		{"0h00", .Float, "LEX005"},
		{"\"\\q\"", .String, "LEX007"},
		{"\"\\x1\"", .String, "LEX006"},
		{"'ab'", .Rune, "LEX009"},
		{"''", .Rune, "LEX009"},
		{"\"open", .String, "LEX008"},
		{"`open", .Raw_String, "LEX008"},
		{"\"\"\"open", .Multiline_String, "LEX008"},
		{"```open", .Multiline_Raw_String, "LEX008"},
		{"/* open /* nested */", .Block_Comment, "LEX010"},
	}
	for example in examples {
		expected := [?]Kind{example.kind, .EOF}
		codes := [?]string{example.code}
		check_stream(t, example.text, expected[:], codes[:], trivia = true)
	}
	expected := [?]Kind{.String, .Identifier, .EOF}
	codes := [?]string{"LEX008"}
	check_stream(t, "\"open\nnext", expected[:], codes[:])
}

@(test)
bit_pattern_diagnostic_counts_digits_and_points_after_token :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "input", "0h1_2g", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens: [4]Token
	messages: [2]diagnostic.Message
	text: [128]u8
	result, scan_error := scan(snapshot, tokens[:], messages[:], text[:])
	if !testing.expect_value(t, scan_error, Error.None) || !testing.expect_value(t, result.diagnostic_count, 1) {return}
	testing.expect_value(t, messages[0].message, "Syntax Error: Invalid hexadecimal float, expected 4, 8, or 16 digits, got 2")
	testing.expect_value(t, messages[0].primary.start, u64(5))
	testing.expect_value(t, messages[0].primary.end, u64(5))
}

@(test)
lexical_findings_are_indexed_by_their_token :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "input", "\"\\z\" \"\\q\"", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens: [4]Token
	messages: [2]diagnostic.Message
	result, scan_error := scan(snapshot, tokens[:], messages[:])
	if !testing.expect_value(t, scan_error, Error.None) || !testing.expect_value(t, result.diagnostic_count, 2) {return}
	testing.expect_value(t, tokens[0].diagnostic_start, 0)
	testing.expect_value(t, tokens[0].diagnostic_count, 1)
	testing.expect_value(t, tokens[1].diagnostic_start, 1)
	testing.expect_value(t, tokens[1].diagnostic_count, 0)
	testing.expect_value(t, tokens[2].diagnostic_start, 1)
	testing.expect_value(t, tokens[2].diagnostic_count, 1)
}

@(test)
encoding_errors_are_detected_inside_comments_and_strings :: proc(t: ^testing.T) {
	expected := [?]Kind{.Line_Comment, .Newline, .String, .Invalid, .Invalid, .EOF}
	codes := [?]string{"LEX001", "LEX002", "LEX003", "LEX011"}
	check_stream(t, "// invalid \xff\n\"\x00\"\ufeff§", expected[:], codes[:], trivia = true)
}

@(test)
lexing_preserves_conditional_declarations_and_required_errors :: proc(t: ^testing.T) {
	expected := [?]Kind{.Kw_When, .Identifier, .Open_Brace, .Identifier, .Colon, .Colon, .Kw_Proc, .Open_Paren, .Close_Paren, .Open_Brace, .Invalid, .Close_Brace, .Close_Brace, .EOF}
	codes := [?]string{"LEX011"}
	check_stream(t, "when false { dead :: proc() { § } }", expected[:], codes[:])
}

@(test)
insufficient_buffers_leave_both_output_arrays_unchanged :: proc(t: ^testing.T) {
	snapshot, creation_error := source.create_snapshot(1, "input", "§", context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	sentinel := Token{kind = .Identifier, span = source.Span{99, 10, 20}}
	tokens := [?]Token{sentinel, sentinel}
	messages := [?]diagnostic.Message{{code = "sentinel"}}
	required, measurement_error := measure(snapshot)
	testing.expect_value(t, measurement_error, Error.None)
	testing.expect_value(t, required, Result{token_count = 2, diagnostic_count = 1, diagnostic_text_bytes = len("Syntax Error: Illegal character: § (167)"), has_errors = true})
	_, first_error := scan(snapshot, tokens[:1], messages[:])
	testing.expect_value(t, first_error, Error.Insufficient_Buffers)
	_, second_error := scan(snapshot, tokens[:], nil)
	testing.expect_value(t, second_error, Error.Insufficient_Buffers)
	testing.expect_value(t, tokens[0], sentinel)
	testing.expect_value(t, tokens[1], sentinel)
	testing.expect_value(t, messages[0].code, "sentinel")
	_, invalid_source := scan(nil, tokens[:], messages[:])
	testing.expect_value(t, invalid_source, Error.Invalid_Source)
	testing.expect_value(t, tokens[0], sentinel)
	_, invalid_token := spelling(snapshot, sentinel)
	testing.expect_value(t, invalid_token, Error.Invalid_Token)
}

@(test)
escape_diagnostic_text_is_measured_and_owned_by_the_caller :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "input", "\"\\xλ\"", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	required, measured := measure(snapshot)
	testing.expect_value(t, measured, Error.None)
	expected := "Syntax Error: Illegal character 955 in escape sequence"
	testing.expect_value(t, required.diagnostic_text_bytes, len(expected))
	tokens := [2]Token{{kind = .Identifier}, {kind = .Identifier}}
	messages := [1]diagnostic.Message{{code = "sentinel"}}
	text: [128]u8
	for &byte in text {byte = 0xa5}
	_, short := scan(snapshot, tokens[:], messages[:], text[:required.diagnostic_text_bytes - 1])
	testing.expect_value(t, short, Error.Insufficient_Buffers)
	testing.expect_value(t, tokens[0].kind, Kind.Identifier)
	testing.expect_value(t, messages[0].code, "sentinel")
	testing.expect_value(t, text[0], u8(0xa5))
	result, scanned := scan(snapshot, tokens[:], messages[:], text[:])
	testing.expect_value(t, scanned, Error.None)
	testing.expect_value(t, result, required)
	testing.expect_value(t, messages[0].message, expected)
	testing.expect_value(t, messages[0].primary, source.Span{1, 3, 3})
	testing.expect_value(t, text[required.diagnostic_text_bytes], u8(0xa5))
}

@(test)
every_byte_value_has_bounded_progress_and_source_provenance :: proc(t: ^testing.T) {
	for value in 0..<256 {
		byte := [1]u8{u8(value)}
		snapshot, creation_error := source.create_snapshot(1, "input", string(byte[:]), context.allocator)
		if !testing.expect_value(t, creation_error, source.Error.None) {
			return
		}
		tokens: [4]Token
		messages: [4]diagnostic.Message
		text: [128]u8
		result, error := scan(snapshot, tokens[:], messages[:], text[:])
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.token_count, 2)
		testing.expect_value(t, tokens[0].span, source.Span{1, 0, 1})
		testing.expect_value(t, tokens[1].span, source.Span{1, 1, 1})
		testing.expect_value(t, tokens[1].kind, Kind.EOF)
		for message in messages[:result.diagnostic_count] {
			testing.expect(t, diagnostic.validate(message))
			testing.expect_value(t, source.validate_span(snapshot, message.primary), source.Error.None)
		}
		source.destroy_snapshot(&snapshot)
	}
}

@(test)
mixed_byte_streams_have_repeatable_counts_and_complete_partitions :: proc(t: ^testing.T) {
	seed: u32 = 0x7a23b951
	for _ in 0..<64 {
		bytes: [128]u8
		for &b in bytes {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
			b = u8(seed)
		}
		snapshot, creation_error := source.create_snapshot(1, "input", string(bytes[:]), context.allocator)
		if !testing.expect_value(t, creation_error, source.Error.None) {
			return
		}
		tokens: [256]Token
		messages: [256]diagnostic.Message
		rendered: [8192]u8
		required, measurement_error := measure(snapshot)
		result, scan_error := scan(snapshot, tokens[:], messages[:], rendered[:])
		testing.expect_value(t, measurement_error, Error.None)
		testing.expect_value(t, scan_error, Error.None)
		testing.expect_value(t, result, required)
		testing.expect(t, result.token_count <= len(bytes) + 1)
		position: u64
		for token in tokens[:result.token_count] {
			testing.expect_value(t, token.span.start, position)
			testing.expect_value(t, source.validate_span(snapshot, token.span), source.Error.None)
			position = token.span.end
		}
		testing.expect_value(t, position, u64(len(bytes)))
		for message in messages[:result.diagnostic_count] {
			testing.expect(t, diagnostic.validate(message))
			testing.expect_value(t, source.validate_span(snapshot, message.primary), source.Error.None)
		}
		source.destroy_snapshot(&snapshot)
	}
}
