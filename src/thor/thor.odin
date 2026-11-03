package thor

import "core:mem"

import "../source"
import "../driver"
import "../diagnostic"

// Exit codes are stable: clean checks pass, findings and tool
// failures fail, unusable arguments are usage errors.
EXIT_CLEAN   :: 0
EXIT_FAILURE :: 1
EXIT_USAGE   :: 2

// Largest accepted source file in bytes. Larger files fail as
// tool errors, never as language findings.
MAX_FILE_BYTES :: 1 << 20

SOURCE_SUFFIX :: #config(THOR_SOURCE_SUFFIX, "")
LIBRARY_ROOT :: #config(THOR_LIBRARY_ROOT, "")

// Usage line written on argument errors. The version command
// has no path or flags.
USAGE :: "usage: thor check <source>\n       thor version\n"

// The version line written by `thor version`: the tool name with
// a development marker. No release version is claimed, and no
// reference identity is borrowed; the line stays byte-stable so
// harness fingerprints stay deterministic.
VERSION_LINE :: "thor dev\n"

// Resolves the tool host's operating-system and architecture words
// for the check description. This is a documented compatibility
// default, mirroring the reference's host-default target: the
// driver itself takes the description as explicit input and never
// infers it. Unknown hosts resolve to empty words, which mint no
// configuration names. The vocabulary matches the build-tag words
// owned by the driver's file-selection tables.
@(private="package", require_results)
host_build_words :: proc() -> (operating_system, architecture: string) {
	when ODIN_OS == .Windows {
		operating_system = "windows"
	} else when ODIN_OS == .Darwin {
		operating_system = "darwin"
	} else when ODIN_OS == .Linux {
		operating_system = "linux"
	} else when ODIN_OS == .FreeBSD {
		operating_system = "freebsd"
	} else when ODIN_OS == .OpenBSD {
		operating_system = "openbsd"
	} else when ODIN_OS == .NetBSD {
		operating_system = "netbsd"
	} else when ODIN_OS == .WASI {
		operating_system = "wasi"
	} else when ODIN_OS == .JS {
		operating_system = "js"
	} else when ODIN_OS == .Freestanding {
		operating_system = "freestanding"
	}
	when ODIN_ARCH == .amd64 {
		architecture = "amd64"
	} else when ODIN_ARCH == .i386 {
		architecture = "i386"
	} else when ODIN_ARCH == .arm32 {
		architecture = "arm32"
	} else when ODIN_ARCH == .arm64 {
		architecture = "arm64"
	} else when ODIN_ARCH == .wasm32 {
		architecture = "wasm32"
	} else when ODIN_ARCH == .wasm64p32 {
		architecture = "wasm64p32"
	} else when ODIN_ARCH == .riscv64 {
		architecture = "riscv64"
	}
	return operating_system, architecture
}

// Parsed command line. `command` is "check" or "version" and
// `path` names the source input when parsing succeeds. `json_errors`
// selects the structured error stream over human text; `file_mode`
// explicitly selects file input.
Arguments :: struct {
	command:     string,
	path:        string,
	json_errors: bool,
	file_mode:   bool,
	thread_seen: bool,
	thread_warning: bool,
	thread_value: string,
	flags: []string,
	collection_value: string,
}

// How command-line parsing failed.
Argument_Error :: enum {
	None,
	Missing_Command,
	Unknown_Command,
	Missing_Path,
	Extra_Arguments,
	Thread_Missing,
	Thread_Integer,
	Thread_Duplicate,
	Collection_Missing,
	Collection_Syntax,
	Collection_Identifier,
	Collection_Underscore,
}

@(private="package", require_results)
thread_integer :: proc(value: string) -> (valid, positive: bool) {
	if value == "" {return false, false}
	i := 0
	negative := value[0] == '-'
	if negative {i += 1}
	if i >= len(value) {return false, false}
	base := 10
	if i + 1 < len(value) && value[i] == '0' {
		switch value[i + 1] {
		case 'b': base = 2
		case 'o': base = 8
		case 'd': base = 10
		case 'z': base = 12
		case 'x': base = 16
		}
		if value[i + 1] == 'b' || value[i + 1] == 'o' || value[i + 1] == 'd' || value[i + 1] == 'z' || value[i + 1] == 'x' {
			if negative {return false, false}
			i += 2
		}
	}
	digits := 0
	number: u64
	exponent := false
	exponent_digits := 0
	exponent_value: u64
	for i < len(value) {
		c := value[i]
		if c == '_' {
			i += 1
			continue
		}
		if base == 10 && !exponent && (c == 'e' || c == 'E') {
			if digits == 0 {return false, false}
			exponent = true
			i += 1
			if i < len(value) && value[i] == '+' {i += 1}
			continue
		}
		digit := -1
		if c >= '0' && c <= '9' {
			digit = int(c - '0')
		} else if c >= 'a' && c <= 'f' {
			digit = int(c - 'a') + 10
		} else if c >= 'A' && c <= 'F' {
			digit = int(c - 'A') + 10
		}
		if digit < 0 || digit >= base || exponent && digit >= 10 {return false, false}
		if exponent {
			exponent_digits += 1
			exponent_value = exponent_value * 10 + u64(digit)
		} else {
			digits += 1
			number = number * u64(base) + u64(digit)
		}
		i += 1
	}
	if digits == 0 || exponent && (exponent_digits == 0 || exponent_value > 512) {return false, false}
	for _ in 0..<int(exponent_value) {number *= 10}
	if negative {number = 0 - number}
	return true, number != 0 && number <= u64(max(i64))
}

// Parses process arguments including the program name. `thor check
// <source> [-file] [--json-errors]` checks input while `thor version`
// writes the version line; anything else explains itself through
// the returned error. Both `--json-errors` and `-json-errors`
// spell the flag.
@(private="package", require_results)
parse_arguments :: proc(args: []string) -> (parsed: Arguments, error: Argument_Error) {
	if len(args) < 2 {
		return {}, .Missing_Command
	}
	// The version command takes no path or flags.
	if args[1] == "version" {
		if len(args) > 2 {
			return {}, .Extra_Arguments
		}
		return Arguments{command = "version"}, .None
	}
	if args[1] != "check" {
		return {}, .Unknown_Command
	}
	if len(args) < 3 {
		return {}, .Missing_Path
	}
	parsed = Arguments{command = "check", path = args[2], flags = args[3:]}
	for flag in args[3:] {
		prefix := ""
		if len(flag) >= len("-thread-count:") && flag[:len("-thread-count:")] == "-thread-count:" {
			prefix = "-thread-count:"
		} else if len(flag) >= len("--thread-count:") && flag[:len("--thread-count:")] == "--thread-count:" {
			prefix = "--thread-count:"
		}
		if prefix != "" || flag == "-thread-count" || flag == "--thread-count" {
			if parsed.thread_seen {return parsed, .Thread_Duplicate}
			parsed.thread_seen = true
			if prefix == "" || len(flag) == len(prefix) {return parsed, .Thread_Missing}
			parsed.thread_value = flag[len(prefix):]
			valid, positive := thread_integer(parsed.thread_value)
			if !valid {return parsed, .Thread_Integer}
			parsed.thread_warning = !positive
			continue
		}
		collection_prefix := ""
		if len(flag) >= len("-collection:") && flag[:len("-collection:")] == "-collection:" {
			collection_prefix = "-collection:"
		} else if len(flag) >= len("--collection:") && flag[:len("--collection:")] == "--collection:" {
			collection_prefix = "--collection:"
		}
		if collection_prefix != "" || flag == "-collection" || flag == "--collection" {
			if collection_prefix == "" || len(flag) == len(collection_prefix) {return parsed, .Collection_Missing}
			parsed.collection_value = flag[len(collection_prefix):]
			equal := -1
			for i in 0..<len(parsed.collection_value) {
				if parsed.collection_value[i] == '=' {equal = i; break}
			}
			if equal <= 0 || equal == len(parsed.collection_value) - 1 {return parsed, .Collection_Syntax}
			if parsed.collection_value[:equal] == "_" {return parsed, .Collection_Underscore}
			first := parsed.collection_value[0]
			if !(first >= 'a' && first <= 'z' || first >= 'A' && first <= 'Z' || first == '_' || first >= 0x80) {
				parsed.collection_value = parsed.collection_value[:equal]
				return parsed, .Collection_Identifier
			}
			continue
		}
		switch flag {
		case "--json-errors", "-json-errors":
			if parsed.json_errors {return {}, .Extra_Arguments}
			parsed.json_errors = true
		case "-file":
			if parsed.file_mode {return {}, .Extra_Arguments}
			parsed.file_mode = true
		case:
			return {}, .Extra_Arguments
		}
	}
	return parsed, .None
}

// Exit code for a bundle: clean and complete passes, findings,
// open gates, and tool failures fail.
@(private="package", require_results)
exit_for :: proc(bundle: ^driver.Source_Result) -> int {
	if bundle.tool_failure != "" {
		return EXIT_FAILURE
	}
	if bundle.has_errors || !bundle.complete {
		return EXIT_FAILURE
	}
	return EXIT_CLEAN
}

// Growing JSON sink. The caller owns `data[:length]` once writing
// finishes; a latched `failed` discards the content.
@(private="package")
Json_Buffer :: struct {
	data:      []u8,
	length:    int,
	allocator: mem.Allocator,
	failed:    bool,
}

// Appends exact bytes, growing geometrically. Any allocation
// failure latches `failed` and drops the write.
@(private="package")
json_write :: proc(buffer: ^Json_Buffer, text: string) {
	if buffer.failed || len(text) == 0 {
		return
	}
	if len(buffer.data)-buffer.length < len(text) {
		grown := max(len(buffer.data)*2, 256)
		for grown-buffer.length < len(text) {
			grown *= 2
		}
		grown_data := make([]u8, grown, buffer.allocator)
		if grown_data == nil {
			buffer.failed = true
			return
		}
		copy(grown_data, buffer.data[:buffer.length])
		delete(buffer.data, buffer.allocator)
		buffer.data = grown_data
	}
	copy(buffer.data[buffer.length:], text)
	buffer.length += len(text)
}

// Appends one unsigned decimal.
@(private="package")
json_number :: proc(buffer: ^Json_Buffer, value: u64) {
	digits: [20]u8
	width := 1
	scaled := value
	for scaled >= 10 {
		width += 1
		scaled /= 10
	}
	rest := value
	for i := width - 1; i >= 0; i -= 1 {
		digits[i] = '0' + u8(rest % 10)
		rest /= 10
	}
	json_write(buffer, string(digits[:width]))
}

// One lowercase hexadecimal digit.
@(private="package", require_results)
hex_digit :: proc "contextless" (nibble: u8) -> u8 {
	if nibble < 10 {
		return '0' + nibble
	}
	return 'a' + nibble - 10
}

// Writes one unsigned decimal into `out`, returning the bytes
// used. The caller guarantees room for 20 digits.
@(private="package", require_results)
append_number :: proc(out: []u8, value: u64) -> int {
	width := 1
	scaled := value
	for scaled >= 10 {
		width += 1
		scaled /= 10
	}
	rest := value
	for i := width - 1; i >= 0; i -= 1 {
		out[i] = '0' + u8(rest % 10)
		rest /= 10
	}
	return width
}

// Appends one JSON string literal with delimiters. Double
// quotes, backslashes, and C0 controls escape; every other
// byte passes through, so UTF-8 survives verbatim. Paths map
// `\` to `/` when `slashes` is set, matching the reference
// file field.
@(private="package")
json_string :: proc(buffer: ^Json_Buffer, text: string, slashes: bool) {
	json_write(buffer, "\"")
	json_escape_text(buffer, text, slashes)
	json_write(buffer, "\"")
}

// Appends string content with JSON escapes but no delimiters,
// so assembled lines escape exactly once.
@(private="package")
json_escape_text :: proc(buffer: ^Json_Buffer, text: string, slashes: bool) {
	for i := 0; i < len(text); i += 1 {
		c := text[i]
		if slashes && c == '\\' {
			json_write(buffer, "/")
			continue
		}
		switch c {
		case '"':
			json_write(buffer, "\\\"")
		case '\\':
			json_write(buffer, "\\\\")
		case '\n':
			json_write(buffer, "\\n")
		case '\r':
			json_write(buffer, "\\r")
		case '\t':
			json_write(buffer, "\\t")
		case 0x08:
			json_write(buffer, "\\b")
		case 0x0c:
			json_write(buffer, "\\f")
		case 0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x0b, 0x0e, 0x0f, 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1a, 0x1b, 0x1c, 0x1d, 0x1e, 0x1f:
			sequence := [6]u8{'\\', 'u', '0', '0', hex_digit(c >> 4), hex_digit(c & 15)}
			json_write(buffer, string(sequence[:]))
		case:
			// Slicing one byte keeps this branch allocation-free;
			// multi-byte UTF-8 passes through byte by byte.
			json_write(buffer, text[i:i+1])
		}
	}
}

// Severity word for the `type` field.
@(private="package", require_results)
json_severity :: proc(severity: diagnostic.Severity) -> (string, bool) {
	switch severity {
	case .Error:
		return "error", true
	case .Warning:
		return "warning", true
	case .Info:
		return "info", true
	}
	return "", false
}

@(private="package")
json_primary_lines :: proc(buffer: ^Json_Buffer, text: string) -> bool {
	start := 0
	for i := 0; i <= len(text); i += 1 {
		if i < len(text) && text[i] != '\n' {continue}
		if i == start {return true}
		end := i
		for end > start && (text[end - 1] == ' ' || text[end - 1] == '\t' || text[end - 1] == '\r' || text[end - 1] == 0) {end -= 1}
		if start > 0 {json_write(buffer, ",\n\t\t\t\t")}
		json_string(buffer, text[start:end], false)
		if i == len(text) {return false}
		start = i + 1
	}
	return false
}

// Appends one finding in the reference shape: severity, byte
// offset with located line and columns, then the primary
// message, label locations, and verbatim notes. Bare labels
// render as `\tat` locations; labels carrying text render the
// text first (`\t<text> at <location>`).
@(private="package")
json_finding :: proc(buffer: ^Json_Buffer, message: diagnostic.Message, snapshot: source.Snapshot, eof_point := false) {
	word, word_ok := json_severity(message.severity)
	if !word_ok {
		buffer.failed = true
		return
	}
	if snapshot == nil {
		json_write(buffer, "\t\t{\n\t\t\t\"type\": ")
		json_string(buffer, word, false)
		json_write(buffer, ",\n\t\t\t\"pos\": null,\n\t\t\t\"msgs\": [\n\t\t\t\t")
		json_string(buffer, message.message, false)
		json_write(buffer, "\n\t\t\t]\n\t\t}")
		return
	}
	view, view_error := source.view(snapshot)
	if view_error != .None {
		buffer.failed = true
		return
	}
	start, start_error := source.locate(snapshot, message.primary.start)
	end, end_error := source.locate(snapshot, message.primary.end)
	if message.code == "PAR148" && message.primary.start > 0 {
		start, start_error = source.locate(snapshot, message.primary.start - 1)
		end, end_error = start, start_error
	}
	if start_error != .None || end_error != .None {
		buffer.failed = true
		return
	}
	if eof_point {
		start.column -= 1
		end.column -= 1
	}
	if message.primary.file != view.file {
		buffer.failed = true
		return
	}
	json_write(buffer, "\t\t{\n\t\t\t\"type\": ")
	json_string(buffer, word, false)
	json_write(buffer, ",\n\t\t\t\"pos\": {\n\t\t\t\t\"file\": ")
	json_string(buffer, view.name, true)
	json_write(buffer, ",\n\t\t\t\t\"offset\": ")
	json_number(buffer, message.primary.start)
	json_write(buffer, ",\n\t\t\t\t\"line\": ")
	json_number(buffer, start.line)
	json_write(buffer, ",\n\t\t\t\t\"column\": ")
	json_number(buffer, start.column)
	json_write(buffer, ",\n\t\t\t\t\"end_column\": ")
	end_column := start.column
	if end.line == start.line { end_column = start.column + message.primary.end - message.primary.start }
	json_number(buffer, end_column)
	json_write(buffer, "\n\t\t\t},\n\t\t\t\"msgs\": [\n")
	json_write(buffer, "\t\t\t\t")
	if json_primary_lines(buffer, message.message) {
		json_write(buffer, "\n\t\t\t]\n\t\t}")
		return
	}
	for label in message.labels {
		if label.span.file != view.file {
			buffer.failed = true
			return
		}
		location, location_error := source.locate(snapshot, label.span.start)
		if location_error != .None {
			buffer.failed = true
			return
		}
		// Assemble the location so quotes and backslashes
		// escape exactly once below. Labels carrying text lead
		// with it (`\t<text> at <location>`); bare labels keep
		// the `\tat <location>` shape.
		line := make([]u8, len(view.name)+64, buffer.allocator)
		if line == nil {
			buffer.failed = true
			return
		}
		at := 0
		copy(line[at:], view.name)
		at += len(view.name)
		line[at] = '('
		at += 1
		at += append_number(line[at:], location.line)
		line[at] = ':'
		at += 1
		at += append_number(line[at:], location.column)
		line[at] = ')'
		at += 1
		if len(label.message) > 0 {
			json_write(buffer, ",\n\t\t\t\t\"\\t")
			json_escape_text(buffer, label.message, false)
			json_write(buffer, " at ")
		} else {
			json_write(buffer, ",\n\t\t\t\t\"\\tat ")
		}
		json_escape_text(buffer, string(line[:at]), true)
		delete(line, buffer.allocator)
		json_write(buffer, "\"")
	}
	for note in message.notes {
		json_write(buffer, ",\n\t\t\t\t")
		json_string(buffer, note, false)
	}
	suggestion_prefix := "\tSuggestion: #"
	if len(message.help) >= len(suggestion_prefix) && message.help[:len(suggestion_prefix)] == suggestion_prefix {
		json_write(buffer, ",\n\t\t\t\t")
		json_string(buffer, message.help, false)
	}
	json_write(buffer, "\n\t\t\t]\n\t\t}")
}

// Adapts the owned single-source result to the common finding representation.
// The returned array is caller-owned; its contents borrow the source result.
@(private="package", require_results)
source_findings :: proc(bundle: ^driver.Source_Result, allocator: mem.Allocator) -> ([]driver.Package_Finding, bool) {
	if bundle.finding_count == 0 {return nil, true}
	findings := make([]driver.Package_Finding, bundle.finding_count, allocator)
	if findings == nil {return nil, false}
	view, err := source.view(bundle.snapshot)
	if err != .None {delete(findings, allocator); return nil, false}
	for message in bundle.messages[:bundle.finding_count] {
		if !diagnostic.validate(message) {
			delete(findings, allocator)
			return nil, false
		}
	}
	for message, i in bundle.messages[:bundle.finding_count] {
		eof := bundle.parse_phase && message.code != "PAR001" && message.primary.start == message.primary.end && message.primary.start == u64(len(view.text))
		findings[i] = driver.Package_Finding{message, bundle.snapshot, eof}
	}
	return findings, true
}

@(private="package", require_results)
encode_json_errors :: proc(bundle: ^driver.Source_Result, allocator: mem.Allocator) -> (output: []u8, ok: bool) {
	findings, valid := source_findings(bundle, allocator)
	if !valid {return nil, false}
	defer if findings != nil {delete(findings, allocator)}
	return render_json_output(findings, allocator)
}

// Renders every finding with its source location. The returned
// bytes are owned by the caller, exactly `len` long, and valid
// until deleted with the same allocator.
@(private="package", require_results)
render_findings :: proc(bundle: ^driver.Source_Result, allocator: mem.Allocator) -> (output: []u8, ok: bool) {
	findings, valid := source_findings(bundle, allocator)
	if !valid {return nil, false}
	defer if findings != nil {delete(findings, allocator)}
	return render_text_output(findings, !bundle.parse_phase, allocator)
}
