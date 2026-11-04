package diagnostic

import "../source"
import "core:mem"
import "core:testing"

@(test)
reference_json_escaping_and_line_splitting :: proc(t: ^testing.T) {
	storage: [512]u8
	writer := Writer{output = storage[:]}
	json_string(&writer, "say \"hi\" \\ bye\nnext\tcell\x01end", false)
	testing.expect_value(t, string(storage[:writer.count]), "\"say \\\"hi\\\" \\\\ bye\\nnext\\tcell\\u0001end\"")
	writer.count = 0
	json_string(&writer, "C:\\tmp\\x.odin", true)
	testing.expect_value(t, string(storage[:writer.count]), "\"C:/tmp/x.odin\"")
	cases := [?]struct {text, encoded: string, stopped: bool}{
		{"first\nsecond", "\"first\",\n\t\t\t\t\"second\"", false},
		{"first\n\nthird", "\"first\"", true},
		{"first \t\r\nsecond\x00", "\"first\",\n\t\t\t\t\"second\"", false},
		{"first\n", "\"first\"", true},
	}
	for item in cases {
		writer.count = 0
		stopped := json_primary_lines(&writer, item.text)
		testing.expect_value(t, stopped, item.stopped)
		testing.expect_value(t, string(storage[:writer.count]), item.encoded)
	}
}

@(test)
reference_text_uses_terminal_cells_and_preserves_output_on_failure :: proc(t: ^testing.T) {
	text := "x :: \"\\u💩\"\n"
	snapshot, error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	message := Message{
		code = "LEX006", severity = .Error, primary = {1, 8, 8},
		message = "Syntax Error: Illegal character 128169 in escape sequence",
	}
	expected := "input(1:9) Syntax Error: Illegal character 128169 in escape sequence \n\tx :: \"\\u💩\" \n\t          ^ \n"
	output: [256]u8
	for &byte in output {byte = 0xa5}
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	required, measured := measure_reference_text(message, snapshot, false, false)
	_, short := render_reference_text(message, snapshot, false, false, output[:1])
	untouched := output[0] == 0xa5
	written, rendered := render_reference_text(message, snapshot, false, false, output[:])
	context.allocator = previous
	testing.expect_value(t, measured, Render_Error.None)
	testing.expect_value(t, short, Render_Error.Insufficient_Buffer)
	testing.expect(t, untouched)
	testing.expect_value(t, rendered, Render_Error.None)
	testing.expect_value(t, required, written)
	testing.expect_value(t, string(output[:written]), expected)
	testing.expect_value(t, output[written], u8(0xa5))
}

// Reference: m3compose_error_position_unix_text.
@(test)
reference_text_unix_positions_preserve_excerpt_and_eof :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "C:\\input.odin", "x ::\n", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	message := Message{code = "PAR001", severity = .Error, primary = {1, 5, 5}, message = "Syntax Error: Expected an operand"}
	output: [256]u8
	required, measured := measure_reference_text(message, snapshot, true, false, true)
	written, rendered := render_reference_text(message, snapshot, true, false, output[:], true)
	testing.expect_value(t, measured, Render_Error.None)
	testing.expect_value(t, rendered, Render_Error.None)
	testing.expect_value(t, required, written)
	testing.expect_value(t, string(output[:written]), "C:/input.odin:2:0: Syntax Error: Expected an operand \n\t( empty line ) \n")
	_, unsupported := render_reference_text(message, snapshot, true, true, output[:], true)
	testing.expect_value(t, unsupported, Render_Error.Invalid_Message)
}

@(test)
reference_grapheme_width_uses_first_scalar :: proc(t: ^testing.T) {
	testing.expect_value(t, reference_grapheme_width("🏳️‍🌈"), 1)
	testing.expect_value(t, reference_grapheme_width("🇺🇸"), 1)
	testing.expect_value(t, reference_grapheme_width("👨‍👩‍👧‍👦"), 2)
	testing.expect_value(t, reference_grapheme_width("a\u0301"), 1)
}

@(test)
reference_token_end_counts_bytes_only_within_the_token :: proc(t: ^testing.T) {
	text := "λ A界\n`α\nλ` tail"
	snapshot, error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	cases := [?]struct {span: source.Span, line, column: u64}{
		{{1, u64(len("λ ")), u64(len("λ A界"))}, 1, 7},
		{{1, u64(len("λ A界\n")), u64(len("λ A界\n`α\nλ`"))}, 3, 4},
	}
	for item in cases {
		message := Message{code = "PAR150", primary = item.span, message = "Expected a separator"}
		position, position_error := reference_position(snapshot, message)
		testing.expect_value(t, position_error, source.Error.None)
		testing.expect_value(t, position.line, item.line)
		testing.expect_value(t, position.column, item.column)
		testing.expect_value(t, reference_offset(text, message), item.span.end)
	}
}
