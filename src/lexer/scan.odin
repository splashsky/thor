package lexer

import "../source"
import "../diagnostic"
import "core:unicode"
import "core:unicode/utf8"

@(private="package")
State :: struct {
	file: source.File_ID,
	text: string,
	position: int,
	tokens: []Token,
	messages: []diagnostic.Message,
	rendered: []u8,
	result: Result,
	error: Error,
	publish: bool,
	grow: Grow_Buffers,
	allocate_text: Allocate_Text,
	user_data: rawptr,
}

@(private="package", require_results)
ensure_buffers :: proc(state: ^State, tokens, messages: int) -> bool {
	if tokens <= len(state.tokens) && messages <= len(state.messages) {return true}
	if state.grow == nil || !state.grow(state.user_data, &state.tokens, &state.messages, tokens, messages) ||
	   tokens > len(state.tokens) || messages > len(state.messages) {
		state.error = .Insufficient_Buffers
		return false
	}
	return true
}

@(private="package")
report :: proc(state: ^State, code, message, help: string, start, end: int) {
	if state.error != .None {
		return
	}
	if state.result.diagnostic_count == max(int) {
		state.error = .Too_Large
		return
	}
	if state.publish {
		if !ensure_buffers(state, state.result.token_count, state.result.diagnostic_count + 1) {return}
		state.messages[state.result.diagnostic_count] = diagnostic.Message{
			code = code,
			severity = .Error,
			primary = source.Span{state.file, u64(start), u64(end)},
			message = message,
			help = help,
		}
	}
	state.result.diagnostic_count += 1
	state.result.has_errors = true
}

@(private="package")
report_number :: proc(state: ^State, code, prefix, suffix: string, value: u64, position: int) {
	digits: [24]u8
	at := len(digits)
	number := value
	for {
		at -= 1
		digits[at] = u8(number % 10) + '0'
		number /= 10
		if number == 0 {break}
	}
	size := len(prefix) + len(digits) - at + len(suffix)
	if size > max(int) - state.result.diagnostic_text_bytes {
		state.error = .Too_Large
		return
	}
	start := state.result.diagnostic_text_bytes
	state.result.diagnostic_text_bytes += size
	message := ""
	if state.publish {
		rendered: []u8
		if state.allocate_text != nil {
			allocated, ok := state.allocate_text(state.user_data, size)
			if !ok || len(allocated) < size {
				state.error = .Insufficient_Buffers
				return
			}
			rendered = allocated[:size]
		} else {
			if start > len(state.rendered) || size > len(state.rendered) - start {
				state.error = .Insufficient_Buffers
				return
			}
			rendered = state.rendered[start:start + size]
		}
		end := copy(rendered, prefix)
		end += copy(rendered[end:], digits[at:])
		end += copy(rendered[end:], suffix)
		message = string(rendered[:end])
	}
	report(state, code, message, "", position, position)
}

@(private="package", require_results)
current :: proc(state: ^State) -> rune {
	if state.position == len(state.text) {
		return -1
	}
	if state.text[state.position] < 0x80 {
		return rune(state.text[state.position])
	}
	r, _ := utf8.decode_rune(state.text[state.position:])
	return r
}

@(private="package", require_results)
begins :: proc(state: ^State, text: string) -> bool {
	return len(text) <= len(state.text) - state.position &&
	       state.text[state.position:state.position + len(text)] == text
}

@(private="package")
advance :: proc(state: ^State) {
	if state.position == len(state.text) {
		return
	}
	if state.text[state.position] > 0 && state.text[state.position] < 0x80 {
		state.position += 1
		return
	}
	r, width := utf8.decode_rune(state.text[state.position:])
	start := state.position
	state.position += width
	if r == utf8.RUNE_ERROR && width == 1 {
		report(state, "LEX001", "The source contains an invalid UTF-8 byte.", "Save the source with valid UTF-8 encoding.", start, state.position)
	} else if r == 0 {
		report(state, "LEX002", "A zero byte is not allowed in source text.", "Remove the zero byte or use an escape inside a literal.", start, state.position)
	} else if r == utf8.RUNE_BOM && start != 0 {
		report(state, "LEX003", "A byte-order mark is only allowed at the start of the file.", "Remove this byte-order mark.", start, state.position)
	}
}

@(private="package")
take_ascii :: proc(state: ^State, count: int) {
	for _ in 0..<count {
		advance(state)
	}
}

@(private="package", require_results)
identifier_start :: proc(r: rune) -> bool {
	return r == '_' || unicode.is_letter(r)
}

@(require_results)
valid_flag_identifier :: proc(text: string) -> bool {
	if text == "" {return false}
	r, width := utf8.decode_rune(text)
	return !(r == utf8.RUNE_ERROR && width == 1) && identifier_start(r)
}

@(private="package", require_results)
identifier_continue :: proc(r: rune) -> bool {
	return identifier_start(r) || unicode.is_digit(r)
}

@(require_results)
vet_tag_token_length :: proc(text: string) -> int {
	at := 0
	for at < len(text) {
		r, width := utf8.decode_rune(text[at:])
		if !(at == 0 && r == '!') && !identifier_continue(r) && r != '-' {
			return at if at > 0 else max(width, 1)
		}
		at += max(width, 1)
	}
	return at
}

@(private="package", require_results)
digit :: proc "contextless" (r: rune) -> int {
	if r >= '0' && r <= '9' {
		return int(r - '0')
	}
	if r >= 'a' && r <= 'f' {
		return int(r - 'a') + 10
	}
	if r >= 'A' && r <= 'F' {
		return int(r - 'A') + 10
	}
	return 16
}

@(private="package")
digits :: proc(state: ^State, base: int) {
	for state.position < len(state.text) && (digit(current(state)) < base || current(state) == '_') {
		advance(state)
	}
}

@(private="package", require_results)
number :: proc(state: ^State) -> Kind {
	start := state.position
	if begins(state, "0b") || begins(state, "0o") || begins(state, "0d") ||
	   begins(state, "0z") || begins(state, "0x") || begins(state, "0h") {
		bit_pattern := state.text[start + 1] == 'h'
		take_ascii(state, 2)
		digits(state, 16)
		if state.position == start + 2 {
			report(state, "LEX004", "A numeric base prefix must be followed by digits.", "Add digits after the prefix.", start, state.position)
			return .Invalid
		}
		if bit_pattern {
			count := 0
			for i in start + 2..<state.position {
				if state.text[i] != '_' {
					count += 1
				}
			}
			if count != 4 && count != 8 && count != 16 {
				report_number(state, "LEX005", "Syntax Error: Invalid hexadecimal float, expected 4, 8, or 16 digits, got ", "", u64(count), state.position)
			}
			return .Float
		}
		return .Integer
	}
	kind := Kind.Integer
	if current(state) == '.' {
		kind = .Float
		advance(state)
		digits(state, 10)
	} else {
		digits(state, 10)
		if current(state) == '.' && !begins(state, "..") {
			kind = .Float
			advance(state)
			digits(state, 10)
		}
	}
	if current(state) == 'e' || current(state) == 'E' {
		kind = .Float
		advance(state)
		if current(state) == '+' || current(state) == '-' {
			advance(state)
		}
		digits(state, 16)
	}
	if current(state) == 'i' || current(state) == 'j' || current(state) == 'k' {
		kind = .Imaginary
		advance(state)
	}
	return kind
}

@(private="package")
escape :: proc(state: ^State) {
	advance(state)
	if state.position == len(state.text) {
		report(state, "LEX006", "Syntax Error: Escape sequence was not terminated", "", state.position, state.position)
		return
	}
	count, base := 0, 16
	switch current(state) {
	case 'a', 'b', 'e', 'f', 'n', 'r', 't', 'v', '\\', '\'', '"':
		advance(state)
		return
	case '0'..='7':
		count, base = 3, 8
	case 'x':
		count = 2
		advance(state)
	case 'u':
		count = 4
		advance(state)
	case 'U':
		count = 8
		advance(state)
	case:
		report(state, "LEX007", "Syntax Error: Unknown escape sequence", "", state.position, state.position)
		return
	}
	for _ in 0..<count {
		if state.position == len(state.text) {
			report(state, "LEX006", "Syntax Error: Escape sequence was not terminated", "", state.position, state.position)
			return
		}
		if digit(current(state)) >= base {
			report_number(state, "LEX006", "Syntax Error: Illegal character ", " in escape sequence", u64(current(state)), state.position)
			return
		}
		advance(state)
	}
}

@(private="package", require_results)
quoted :: proc(state: ^State) -> Kind {
	start := state.position
	before := state.result.diagnostic_count
	quote := current(state)
	delimiter := state.text[start:start + 1]
	triple := quote != '\'' && len(state.text) - start >= 3 &&
	          state.text[start] == state.text[start + 1] && state.text[start] == state.text[start + 2]
	if triple {
		delimiter = state.text[start:start + 3]
	}
	kind := Kind.String
	if quote == '\'' {
		kind = .Rune
	} else if quote == '`' {
		kind = .Raw_String
	}
	if triple {
		kind = .Multiline_Raw_String if quote == '`' else .Multiline_String
	}
	take_ascii(state, len(delimiter))
	characters := 0
	closed := false
	for state.position < len(state.text) {
		if begins(state, delimiter) {
			take_ascii(state, len(delimiter))
			closed = true
			break
		}
		if quote != '`' && !triple && current(state) == '\n' {
			break
		}
		characters += 1
		if quote != '`' && current(state) == '\\' {
			escape(state)
		} else {
			advance(state)
		}
	}
	if !closed {
		message := "Syntax Error: String literal not terminated"
		if quote == '\'' {message = "Syntax Error: Rune literal not terminated"}
		if triple {message = "Syntax Error: Triple-quote multi-line string literal not terminated"}
		report(state, "LEX008", message, "", state.position, state.position)
	} else if quote == '\'' && characters != 1 && state.result.diagnostic_count == before {
		report(state, "LEX009", "Syntax Error: Invalid rune literal", "", start, start)
	}
	return kind
}

@(private="package", require_results)
comment :: proc(state: ^State) -> Kind {
	start := state.position
	if begins(state, "//") || begins(state, "#!") {
		for state.position < len(state.text) && current(state) != '\n' && !begins(state, "\r\n") {
			advance(state)
		}
		return .Line_Comment
	}
	take_ascii(state, 2)
	depth := 1
	for state.position < len(state.text) && depth > 0 {
		if begins(state, "/*") {
			depth += 1
			take_ascii(state, 2)
		} else if begins(state, "*/") {
			depth -= 1
			take_ascii(state, 2)
		} else {
			advance(state)
		}
	}
	if depth > 0 {
		report(state, "LEX010", "The block comment has no closing delimiter.", "Close every nested block comment with */.", start, state.position)
	}
	return .Block_Comment
}

@(private="package", require_results)
next_kind :: proc(state: ^State) -> Kind {
	start := state.position
	r := current(state)
	if r == '\n' || begins(state, "\r\n") {
		if r == '\r' {
			advance(state)
		}
		advance(state)
		return .Newline
	}
	if r == ' ' || r == '\t' || r == '\r' {
		for state.position < len(state.text) && (current(state) == ' ' || current(state) == '\t' || current(state) == '\r' && !begins(state, "\r\n")) {
			advance(state)
		}
		return .Whitespace
	}
	if start == 0 && r == utf8.RUNE_BOM {
		advance(state)
		return .Byte_Order_Mark
	}
	if identifier_start(r) {
		for state.position < len(state.text) && identifier_continue(current(state)) {
			advance(state)
		}
		word := state.text[start:state.position]
		if word == "notin" {
			report(state, "LEX012", "Use 'not_in' for the membership operator.", "Replace 'notin' with 'not_in'.", start, state.position)
		}
		return classify_word(word)
	}
	if r >= '0' && r <= '9' || r == '.' && len(state.text) - start > 1 && state.text[start + 1] >= '0' && state.text[start + 1] <= '9' {
		return number(state)
	}
	if r == '\'' || r == '"' || r == '`' {
		return quoted(state)
	}
	if begins(state, "#+") {
		for state.position < len(state.text) && current(state) != '\n' && current(state) != '/' && !begins(state, "\r\n") {
			advance(state)
		}
		return .File_Tag
	}
	if begins(state, "//") || begins(state, "/*") || begins(state, "#!") {
		return comment(state)
	}
	for size := min(3, len(state.text) - start); size > 0; size -= 1 {
		kind := classify_symbol(state.text[start:start + size])
		if kind != .Invalid {
			take_ascii(state, size)
			return kind
		}
	}
	before := state.result.diagnostic_count
	advance(state)
	if state.result.diagnostic_count == before {
		report(state, "LEX011", "This character cannot begin a token.", "Remove the character or place it in a literal or comment.", start, state.position)
	}
	return .Invalid
}

@(private="package")
emit :: proc(state: ^State, kind: Kind, start: int, before: int) {
	if state.error != .None {
		return
	}
	if u64(state.result.token_count) == u64(max(u32)) || state.result.token_count == max(int) {
		state.error = .Too_Large
		return
	}
	if state.publish {
		if !ensure_buffers(state, state.result.token_count + 1, state.result.diagnostic_count) {return}
		state.tokens[state.result.token_count] = Token{
			kind = kind,
			span = source.Span{state.file, u64(start), u64(state.position)},
			malformed = state.result.diagnostic_count != before,
			diagnostic_start = before,
			diagnostic_count = state.result.diagnostic_count - before,
		}
	}
	state.result.token_count += 1
}

@(private="package", require_results)
process :: proc(snapshot: source.Snapshot, tokens: ^[]Token, messages: ^[]diagnostic.Message, rendered: []u8, publish: bool, grow: Grow_Buffers = nil, allocate_text: Allocate_Text = nil, user_data: rawptr = nil) -> (Result, Error) {
	view, error := source.view(snapshot)
	if error != .None {
		return {}, .Invalid_Source
	}
	state := State{file = view.file, text = view.text, rendered = rendered, publish = publish, grow = grow, allocate_text = allocate_text, user_data = user_data}
	if publish {
		state.tokens, state.messages = tokens^, messages^
	}
	defer if publish {
		tokens^, messages^ = state.tokens, state.messages
	}
	for state.position < len(state.text) && state.error == .None {
		start := state.position
		before := state.result.diagnostic_count
		kind := next_kind(&state)
		emit(&state, kind, start, before)
	}
	emit(&state, .EOF, state.position, state.result.diagnostic_count)
	if state.error != .None {
		return {}, state.error
	}
	return state.result, .None
}
