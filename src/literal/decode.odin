package literal

import "../source"
import "../lexer"
import "../diagnostic"
import "core:unicode/utf8"

@(private="package")
Bytes :: struct {
	output: []u8,
	count: int,
	publish: bool,
}

@(private="package")
put :: proc(writer: ^Bytes, value: u8) {
	if writer.publish {
		writer.output[writer.count] = value
	}
	writer.count += 1
}

@(private="package")
put_rune :: proc(writer: ^Bytes, value: rune) {
	bytes, count := utf8.encode_rune(value)
	for b in bytes[:count] {
		put(writer, b)
	}
}

@(private="package", require_results)
issue :: proc(token: lexer.Token, code, message, help: string) -> diagnostic.Message {
	return diagnostic.Message{code = code, severity = .Error, primary = token.span, message = message, help = help}
}

@(private="package", require_results)
text_value_issue :: proc(token: lexer.Token) -> diagnostic.Message {
	message := "Syntax Error: Invalid string literal"
	#partial switch token.kind {
	case .Rune: message = "Syntax Error: Invalid rune literal"
	case .Multiline_String: message = "Syntax Error: Invalid escape sequence in string literal"
	}
	finding := issue(token, "LIT003", message, "")
	finding.primary.end = finding.primary.start
	return finding
}

@(private="package", require_results)
token_text :: proc(snapshot: source.Snapshot, token: lexer.Token, allow_malformed := false) -> (string, Error) {
	_, source_error := source.view(snapshot)
	if source_error != .None {
		return "", .Invalid_Source
	}
	text, spelling_error := lexer.spelling(snapshot, token)
	if spelling_error != .None || token.malformed && !allow_malformed || len(text) == 0 {
		return "", .Invalid_Token
	}
	return text, .None
}

@(private="package", require_results)
digit_value :: proc "contextless" (c: u8) -> u8 {
	if c >= '0' && c <= '9' {
		return c - '0'
	}
	if c >= 'a' && c <= 'f' {
		return c - 'a' + 10
	}
	if c >= 'A' && c <= 'F' {
		return c - 'A' + 10
	}
	return 255
}

@(private="package", require_results)
escape_value :: proc(text: string, position: ^int) -> (value: rune, byte_escape: bool, ok: bool) {
	position^ += 1
	if position^ == len(text) {
		return
	}
	c := text[position^]
	position^ += 1
	count := 0
	base: u32 = 16
	switch c {
	case 'a': return 7, false, true
	case 'b': return 8, false, true
	case 'e': return 27, false, true
	case 'f': return 12, false, true
	case 'n': return 10, false, true
	case 'r': return 13, false, true
	case 't': return 9, false, true
	case 'v': return 11, false, true
	case '\\', '\'', '"': return rune(c), false, true
	case '0'..='7':
		position^ -= 1
		count, base, byte_escape = 3, 8, true
	case 'x': count, byte_escape = 2, true
	case 'u': count = 4
	case 'U': count = 8
	case: return
	}
	if count > len(text) - position^ {
		return
	}
	result: u32
	for _ in 0..<count {
		digit := u32(digit_value(text[position^]))
		if digit >= base {
			return
		}
		result = result * base + digit
		position^ += 1
	}
	if byte_escape && result > 255 || result > u32(utf8.MAX_RUNE) {
		return
	}
	if result >= 0xd800 && result <= 0xdfff {
		result = u32(utf8.RUNE_ERROR)
	}
	return rune(result), byte_escape, true
}

@(private="package", require_results)
decode_segment :: proc(writer: ^Bytes, text: string, quoted: bool, drop_cr: bool) -> bool {
	for position := 0; position < len(text); {
		if drop_cr && text[position] == '\r' {
			position += 1
			continue
		}
		if quoted && text[position] == '\\' {
			value, byte_escape, ok := escape_value(text, &position)
			if !ok {
				return false
			}
			if byte_escape {
				put(writer, u8(value))
			} else {
				put_rune(writer, value)
			}
		} else {
			put(writer, text[position])
			position += 1
		}
	}
	return true
}

@(private="package", require_results)
horizontal :: proc "contextless" (c: u8) -> bool {
	return c == ' ' || c == '\t'
}

@(private="package", require_results)
multiline_issue :: proc(token: lexer.Token, offset: int, code, message: string) -> diagnostic.Message {
	finding := issue(token, code, message, "")
	finding.primary.start = min(token.span.end, token.span.start + u64(3 + offset))
	finding.primary.end = finding.primary.start
	return finding
}

@(private="package", require_results)
multiline :: proc(writer: ^Bytes, snapshot: source.Snapshot, token: lexer.Token, inner: string, quoted: bool) -> diagnostic.Message {
	first := 0
	for first < len(inner) && inner[first] != '\n' {first += 1}
	if first == len(inner) {
		if !decode_segment(writer, inner, quoted, true) {
			return text_value_issue(token)
		}
		return {}
	}
	for i in 0..<first {
		if !horizontal(inner[i]) && inner[i] != '\r' {
			return multiline_issue(token, i, "LIT004", "Syntax Error: A multi-line string literal must begin on the line after the opening delimiter")
		}
	}
	first += 1
	closing := len(inner)
	for closing > 0 && inner[closing - 1] != '\n' {
		closing -= 1
	}
	indent := inner[closing:]
	for i in 0..<len(indent) {
		if !horizontal(indent[i]) {
			return multiline_issue(token, closing + i, "LIT005", "Syntax Error: The closing delimiter of a multi-line string literal must be on its own line")
		}
	}
	content_text := inner
	end := closing
	if closing == first {
		view, _ := source.view(snapshot)
		content_text = view.text[int(token.span.start) + 3:]
		end = len(content_text)
		for i in 0..<end {
			if content_text[i] == 0 {end = i; break}
		}
	} else if end > first {
		end -= 1
		if end > first && inner[end - 1] == '\r' {
			end -= 1
		}
	}
	for start := first; start < end; {
		line_end := start
		for line_end < end && content_text[line_end] != '\n' {
			line_end += 1
		}
		content_end := line_end
		if content_end > start && content_text[content_end - 1] == '\r' {
			content_end -= 1
		}
		content := start
		for content < content_end && horizontal(content_text[content]) {content += 1}
		if content < content_end {
			matched := 0
			for matched < len(indent) && start + matched < content && content_text[start + matched] == indent[matched] {matched += 1}
			if matched < len(indent) {
				message := "Syntax Error: This line is indented less than the closing delimiter of the multi-line string literal"
				if start + matched < content {
					message = "Syntax Error: The indentation of this line does not match the closing delimiter of the multi-line string literal"
				}
				return multiline_issue(token, content, "LIT006", message)
			}
			if !decode_segment(writer, content_text[start + len(indent):content_end], quoted, false) {
				return text_value_issue(token)
			}
		}
		if line_end < end {
			put(writer, '\n')
		}
		start = line_end + 1
	}
	return {}
}

@(private="package", require_results)
text_process :: proc(snapshot: source.Snapshot, token: lexer.Token, output: []u8, publish: bool) -> (Text_Result, Error) {
	text, error := token_text(snapshot, token, true)
	if error != .None {
		return {}, error
	}
	quote: u8
	width := 1
	#partial switch token.kind {
	case .String, .Rune: quote = '"' if token.kind == .String else '\''
	case .Raw_String: quote = '`'
	case .Multiline_String: quote, width = '"', 3
	case .Multiline_Raw_String: quote, width = '`', 3
	case: return {}, .Invalid_Token
	}
	closed := len(text) >= 2 * width
	for i in 0..<width {
		if !closed {break}
		if text[i] != quote || text[len(text) - 1 - i] != quote {closed = false}
	}
	if !closed {
		if !token.malformed {return {}, .Invalid_Token}
		finding := text_value_issue(token)
		if width == 3 {
			finding.message = "Syntax Error: Invalid string literal"
			if len(text) >= 6 {finding.message = "Syntax Error: Invalid multi-line string literal"}
		}
		return {has_errors = true, diagnostic = finding}, .None
	}
	inner := text[width:len(text) - width]
	writer := Bytes{output = output, publish = publish}
	result: Text_Result
	if token.kind == .Rune {
		position := 0
		ok := len(inner) > 0
		value: rune
		if ok && inner[0] == '\\' {
			value, _, ok = escape_value(inner, &position)
		} else if ok {
			value, position = utf8.decode_rune(inner)
		}
		if !ok || position != len(inner) {
			result.diagnostic = text_value_issue(token)
		} else {
			result.rune_value = value
			put_rune(&writer, value)
		}
	} else if width == 3 {
		result.diagnostic = multiline(&writer, snapshot, token, inner, quote == '"')
	} else if !decode_segment(&writer, inner, quote == '"', quote == '`') {
		result.diagnostic = text_value_issue(token)
	}
	result.has_errors = len(result.diagnostic.code) > 0
	if !result.has_errors {
		result.byte_count = writer.count
	}
	return result, .None
}

@(require_results)
measure_text :: proc(snapshot: source.Snapshot, token: lexer.Token) -> (Text_Result, Error) {
	return text_process(snapshot, token, nil, false)
}

@(require_results)
decode_text :: proc(snapshot: source.Snapshot, token: lexer.Token, output: []u8) -> (Text_Result, Error) {
	required, error := measure_text(snapshot, token)
	if error != .None || required.has_errors {
		return required, error
	}
	if len(output) < required.byte_count {
		return required, .Insufficient_Buffer
	}
	return text_process(snapshot, token, output, true)
}
