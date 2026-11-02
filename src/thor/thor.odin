package thor

import "core:mem"

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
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

// Largest accepted finding count per run. Deeper trouble fails
// as a tool error once the buffer is exhausted.
MAX_FINDINGS :: 2048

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
	nonzero := false
	exponent := false
	exponent_digits := 0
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
		} else {
			digits += 1
			nonzero = nonzero || digit != 0
		}
		i += 1
	}
	return digits > 0 && (!exponent || exponent_digits > 0), !negative && nonzero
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

// Owned result of checking one source text. `messages` holds
// `finding_count` findings in stage order (lexical, input,
// outline, discharge, declaration checking) followed by scratch.
// `tool_failure` names the failing stage when the pipeline itself
// broke ("snapshot", "allocate", "workspace", "lex", "normalize",
// "outline", "discharge", "check") and is empty otherwise. The
// outline copy survives discharge (which reuses its node buffer)
// for the declaration check pass; the label, note, and text pools
// back findings that compose message text. The bundle is valid
// until `check_free`.
Check_Bundle :: struct {
	snapshot:      source.Snapshot,
	messages:      []diagnostic.Message,
	outline_copy:  []syntax.Node,
	check_labels:  []diagnostic.Label,
	check_notes:   []string,
	check_pool:    []u8,
	imports:       []driver.Package_Import,
	import_starts: []source.Span,
	import_pool:   []u8,
	package_name:  string,
	package_span:  source.Span,
	package_name_span: source.Span,
	excluded:      bool,
	front_raw:     []lexer.Token,
	front_input:   []parser.Input_Token,
	front_nodes:   []syntax.Node,
	front_digits:  []u8,
	front_literals: []u8,
	front_workspace: parser.Expression_Workspace,
	front_parsed: driver.Parsed_Unit,
	front_outline: parser.Outline_Result,
	front_raw_count: int,
	front_input_count: int,
	front_upstream_errors: bool,
	finding_count: int,
	has_errors:    bool,
	complete:      bool,
	tool_failure:  string,
	allocator:     mem.Allocator,
}

// Releases a bundle: the snapshot, the findings, and every
// scratch buffer the pipeline allocated.
@(private="package")
check_free :: proc(bundle: ^Check_Bundle) {
	if bundle.front_parsed != nil {
		driver.destroy_parsed_unit(&bundle.front_parsed)
	}
	if bundle.front_workspace != nil {
		parser.destroy_expression_workspace(&bundle.front_workspace)
	}
	if bundle.front_raw != nil {delete(bundle.front_raw, bundle.allocator)}
	if bundle.front_input != nil {delete(bundle.front_input, bundle.allocator)}
	if bundle.front_nodes != nil {delete(bundle.front_nodes, bundle.allocator)}
	if bundle.front_digits != nil {delete(bundle.front_digits, bundle.allocator)}
	if bundle.front_literals != nil {delete(bundle.front_literals, bundle.allocator)}
	if bundle.snapshot != nil {
		source.destroy_snapshot(&bundle.snapshot)
	}
	if bundle.messages != nil {
		delete(bundle.messages, bundle.allocator)
	}
	if bundle.outline_copy != nil {
		delete(bundle.outline_copy, bundle.allocator)
	}
	if bundle.check_labels != nil {
		delete(bundle.check_labels, bundle.allocator)
	}
	if bundle.check_notes != nil {
		delete(bundle.check_notes, bundle.allocator)
	}
	if bundle.check_pool != nil {
		delete(bundle.check_pool, bundle.allocator)
	}
	if bundle.imports != nil {
		delete(bundle.imports, bundle.allocator)
	}
	if bundle.import_starts != nil {
		delete(bundle.import_starts, bundle.allocator)
	}
	if bundle.import_pool != nil {
		delete(bundle.import_pool, bundle.allocator)
	}
	bundle^ = {}
}

// Checks one source text through snapshot, scan, normalize,
// outline, and discharge. Finding buffers are sliced forward
// per stage, so every stage's diagnostics survive in order.
// Stages that cannot run leave `tool_failure` set.
@(private="package", require_results)
check_text :: proc(name, text: string, allocator: mem.Allocator, package_suffix := "", inspect_package := false, file_id := source.File_ID(1), keep_parsed := false) -> Check_Bundle {
	bundle := Check_Bundle{allocator = allocator}
	snapshot, snapshot_error := source.create_snapshot(file_id, name, text, allocator)
	if snapshot_error != .None {
		bundle.tool_failure = "snapshot"
		return bundle
	}
	bundle.snapshot = snapshot
	messages := make([]diagnostic.Message, MAX_FINDINGS, allocator)
	if messages == nil {
		bundle.tool_failure = "allocate"
		return bundle
	}
	bundle.messages = messages
	token_cap := len(text) + 1
	// Literal decode buffers must fit expansions, not source text:
	// `1e100` decodes to 101 digits from 5 characters, and the
	// reference lexes exponents into the hundreds, so small files
	// keep a floor past anything the reference accepts.
	literal_cap := token_cap
	if literal_cap < 8192 {
		literal_cap = 8192
	}
	raw := make([]lexer.Token, token_cap, allocator)
	input := make([]parser.Input_Token, token_cap, allocator)
	nodes := make([]syntax.Node, token_cap*2, allocator)
	scratch := make([]syntax.Token_Index, token_cap, allocator)
	outcomes := make([]driver.Unit_Outcome, token_cap, allocator)
	stack := make([]driver.Unit_Pending, token_cap, allocator)
	digits := make([]u8, literal_cap, allocator)
	literals := make([]u8, literal_cap, allocator)
	if raw == nil || input == nil || nodes == nil || scratch == nil || outcomes == nil || stack == nil || digits == nil || literals == nil {
		if raw != nil {
			delete(raw, allocator)
		}
		if input != nil {
			delete(input, allocator)
		}
		if nodes != nil {
			delete(nodes, allocator)
		}
		if scratch != nil {
			delete(scratch, allocator)
		}
		if outcomes != nil {
			delete(outcomes, allocator)
		}
		if stack != nil {
			delete(stack, allocator)
		}
		if digits != nil {
			delete(digits, allocator)
		}
		if literals != nil {
			delete(literals, allocator)
		}
		bundle.tool_failure = "allocate"
		return bundle
	}
	transferred := false
	defer if !transferred {delete(raw, allocator)}
	defer if !transferred {delete(input, allocator)}
	defer if !transferred {delete(nodes, allocator)}
	defer delete(scratch, allocator)
	defer delete(outcomes, allocator)
	defer delete(stack, allocator)
	defer if !transferred {delete(digits, allocator)}
	defer if !transferred {delete(literals, allocator)}
	lexical, lexical_error := lexer.scan(snapshot, raw, messages)
	if lexical_error != .None {
		bundle.tool_failure = "lex"
		return bundle
	}
	// Discharge seeds its own diagnostic total with the outline
	// count, so the discharge slice starts after every earlier
	// stage while the total adds only the discharge result.
	base := lexical.diagnostic_count
	if base > len(messages) {
		bundle.tool_failure = "lex"
		return bundle
	}
	normalized, normalize_error := parser.normalize_input(snapshot, raw[:lexical.token_count], input, messages[base:])
	if normalize_error != .None {
		bundle.tool_failure = "normalize"
		return bundle
	}
	base += normalized.diagnostic_count
	if base > len(messages) {
		bundle.tool_failure = "normalize"
		return bundle
	}
	workspace, workspace_error := parser.create_expression_workspace(normalized.token_count, allocator)
	if workspace_error != .None {
		bundle.tool_failure = "workspace"
		return bundle
	}
	defer if !transferred {parser.destroy_expression_workspace(&workspace)}
	discharge_base := base
	outlined, outline_error := parser.outline(snapshot, input[:normalized.token_count], scratch, lexical.has_errors || normalized.has_errors, nodes, messages[base:])
	if outline_error != .None {
		bundle.tool_failure = "outline"
		return bundle
	}
	discharge_base += outlined.diagnostic_count
	if discharge_base > len(messages) {
		bundle.tool_failure = "outline"
		return bundle
	}
	if inspect_package {
		file := driver.Package_File{name, snapshot, input[:normalized.token_count], raw[:lexical.token_count], nodes[:outlined.node_count], outlined, lexical.has_errors || normalized.has_errors}
		added, inspected := inspect_file(&bundle, file, messages[discharge_base:])
		if !inspected {
			bundle.tool_failure = "package"
			return bundle
		}
		if bundle.excluded {
			bundle.complete = true
			return bundle
		}
		base += added
		discharge_base += added
	}
	package_grammar_only := false
	if package_suffix != "" {
		file := driver.Package_File{name, snapshot, input[:normalized.token_count], raw[:lexical.token_count], nodes[:outlined.node_count], outlined, lexical.has_errors || normalized.has_errors}
		if !driver.single_file_package_proven(file, package_suffix) {
			if !driver.single_file_grammar_source_proven(file, package_suffix) {
				bundle.tool_failure = "package"
				return bundle
			}
			package_grammar_only = true
		}
	}
	// The declaration check pass runs after discharge on a retained
	// outline copy: discharge reuses the node buffer for region
	// parses, so the outline would not survive in place.
	if outlined.node_count > 0 && (!inspect_package || keep_parsed) {
		outline_copy := make([]syntax.Node, outlined.node_count, allocator)
		if outline_copy == nil {
			bundle.tool_failure = "allocate"
			return bundle
		}
		copy(outline_copy, nodes[:outlined.node_count])
		bundle.outline_copy = outline_copy
	}
	parsed: driver.Parsed_Unit
	if !inspect_package || keep_parsed {
		parsed_ok: bool
		parsed, parsed_ok = driver.create_parsed_unit(allocator)
		if !parsed_ok {
			bundle.tool_failure = "allocate"
			return bundle
		}
	}
	defer if !transferred && parsed != nil {driver.destroy_parsed_unit(&parsed)}
	result := driver.discharge_unit(snapshot, input[:normalized.token_count], raw[:lexical.token_count], nodes[:outlined.node_count], outlined, lexical.has_errors || normalized.has_errors, workspace, nodes, messages[discharge_base:], outcomes, stack, digits, literals, parsed)
	if !result.api_ok || result.capacity_exceeded || result.diagnostics < outlined.diagnostic_count || result.diagnostics - outlined.diagnostic_count > len(messages) - discharge_base {
		bundle.tool_failure = "discharge"
		return bundle
	}
	check_tail := base + result.diagnostics
	if package_grammar_only {
		reported_error := false
		for message in messages[:check_tail] {
			if message.severity == .Error {reported_error = true; break}
		}
		if !result.has_errors || !result.complete || result.literal_errors != 0 || !reported_error {
			bundle.tool_failure = "package"
			return bundle
		}
	}
	checking_complete := true
	if !inspect_package && !result.has_errors && result.complete {
		check_tail, checking_complete = check_semantics(&bundle, input[:normalized.token_count], raw[:lexical.token_count], outlined, workspace, nodes, digits, literals, parsed, check_tail, package_suffix != "")
		if bundle.tool_failure != "" {return bundle}
	}
	bundle.finding_count = check_tail
	bundle.has_errors = result.has_errors
	for message in messages[:base] {
		if message.severity == .Error {bundle.has_errors = true}
	}
	for i in base + result.diagnostics..<check_tail {
		if messages[i].severity == .Error {
			bundle.has_errors = true
			break
		}
	}
	bundle.complete = result.complete && checking_complete
	if inspect_package && keep_parsed && !bundle.has_errors && bundle.complete {
		bundle.front_raw = raw
		bundle.front_input = input
		bundle.front_nodes = nodes
		bundle.front_digits = digits
		bundle.front_literals = literals
		bundle.front_workspace = workspace
		bundle.front_parsed = parsed
		bundle.front_outline = outlined
		bundle.front_raw_count = lexical.token_count
		bundle.front_input_count = normalized.token_count
		bundle.front_upstream_errors = lexical.has_errors || normalized.has_errors
		transferred = true
	}
	return bundle
}

@(private="package", require_results)
check_semantics :: proc(bundle: ^Check_Bundle, input: []parser.Input_Token, raw: []lexer.Token, outlined: parser.Outline_Result, workspace: parser.Expression_Workspace, nodes: []syntax.Node, digits, literals: []u8, parsed: driver.Parsed_Unit, tail: int, package_mode: bool) -> (int, bool) {
	allocator := bundle.allocator
	check_labels := make([]diagnostic.Label, 4096, allocator)
	check_notes := make([]string, 4096, allocator)
	check_pool := make([]u8, 262144, allocator)
	if check_labels == nil || check_notes == nil || check_pool == nil {
		if check_labels != nil {delete(check_labels, allocator)}
		if check_notes != nil {delete(check_notes, allocator)}
		if check_pool != nil {delete(check_pool, allocator)}
		bundle.tool_failure = "allocate"
		return tail, false
	}
	bundle.check_labels = check_labels
	bundle.check_notes = check_notes
	bundle.check_pool = check_pool
	host_os, host_arch := host_build_words()
	checked := driver.check_unit(bundle.snapshot, input, raw, bundle.outline_copy, outlined, workspace, driver.check_description_for_host(host_os, host_arch), allocator, nodes, digits, literals, bundle.messages[tail:], check_labels, check_notes, check_pool, parsed)
	if checked.error != .None {
		bundle.tool_failure = "check"
		return tail, false
	}
	result_tail := tail + checked.diagnostics
	if package_mode && checked.skipped != 0 {
		for message in bundle.messages[:result_tail] {
			if message.severity == .Error {return result_tail, false}
		}
		bundle.tool_failure = "package"
		return result_tail, false
	}
	return result_tail, true
}

@(private="package")
check_retained :: proc(bundle: ^Check_Bundle, suffix: string) {
	if bundle.front_parsed == nil || bundle.front_workspace == nil || !bundle.complete || bundle.has_errors {
		bundle.tool_failure = "package"
		return
	}
	view, error := source.view(bundle.snapshot)
	if error != .None {
		bundle.tool_failure = "package"
		return
	}
	input := bundle.front_input[:bundle.front_input_count]
	raw := bundle.front_raw[:bundle.front_raw_count]
	file := driver.Package_File{view.name, bundle.snapshot, input, raw, bundle.outline_copy, bundle.front_outline, bundle.front_upstream_errors}
	if !driver.single_file_package_proven(file, suffix) {
		bundle.tool_failure = "package"
		return
	}
	tail, complete := check_semantics(bundle, input, raw, bundle.front_outline, bundle.front_workspace, bundle.front_nodes, bundle.front_digits, bundle.front_literals, bundle.front_parsed, bundle.finding_count, true)
	if bundle.tool_failure != "" {return}
	for message in bundle.messages[bundle.finding_count:tail] {
		if message.severity == .Error {bundle.has_errors = true}
	}
	bundle.finding_count = tail
	bundle.complete = complete
}

// Exit code for a bundle: clean and complete passes, findings,
// open gates, and tool failures fail.
@(private="package", require_results)
exit_for :: proc(bundle: ^Check_Bundle) -> int {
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
// text first (`\t<text> at <location>`). Help text never
// appears in any probed reference stream, so it is omitted.
@(private="package")
json_finding :: proc(buffer: ^Json_Buffer, message: diagnostic.Message, snapshot: source.Snapshot) {
	word, word_ok := json_severity(message.severity)
	if !word_ok {
		buffer.failed = true
		return
	}
	view, view_error := source.view(snapshot)
	if view_error != .None {
		buffer.failed = true
		return
	}
	start, start_error := source.locate(snapshot, message.primary.start)
	end, end_error := source.locate(snapshot, message.primary.end)
	if start_error != .None || end_error != .None {
		buffer.failed = true
		return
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
	json_write(buffer, "\n\t\t\t]\n\t\t}")
}

// Encodes every finding in the reference `-json-errors` shape.
// Clean runs encode to zero bytes, exactly like the reference.
// The returned bytes are caller-owned. Any invalid message,
// unlocatable span, or allocation failure reports false.
@(private="package", require_results)
encode_json_errors :: proc(bundle: ^Check_Bundle, allocator: mem.Allocator) -> (output: []u8, ok: bool) {
	buffer := Json_Buffer{allocator = allocator}
	if bundle.finding_count == 0 {
		return nil, true
	}
	for message in bundle.messages[:bundle.finding_count] {
		if !diagnostic.validate(message) {
			return nil, false
		}
	}
	json_write(&buffer, "{\n\t\"error_count\": ")
	json_number(&buffer, u64(bundle.finding_count))
	json_write(&buffer, ",\n\t\"errors\": [\n")
	for message, i in bundle.messages[:bundle.finding_count] {
		if i > 0 {
			json_write(&buffer, ",\n")
		}
		json_finding(&buffer, message, bundle.snapshot)
		if buffer.failed {
			break
		}
	}
	json_write(&buffer, "\n\t]\n}\n")
	if buffer.failed {
		if buffer.data != nil {
			delete(buffer.data, allocator)
		}
		return nil, false
	}
	return buffer.data[:buffer.length], true
}

// Renders every finding with its source location. The returned
// bytes are owned by the caller, exactly `len` long, and valid
// until deleted with the same allocator.
@(private="package", require_results)
render_findings :: proc(bundle: ^Check_Bundle, allocator: mem.Allocator) -> (output: []u8, ok: bool) {
	snapshots := [1]source.Snapshot{bundle.snapshot}
	need := 0
	for message in bundle.messages[:bundle.finding_count] {
		size, measure_error := diagnostic.measure_text(message, snapshots[:])
		if measure_error != .None {
			return nil, false
		}
		need += size
	}
	output = make([]u8, need, allocator)
	if need > 0 && output == nil {
		return nil, false
	}
	at := 0
	for message in bundle.messages[:bundle.finding_count] {
		written, render_error := diagnostic.render_text(message, snapshots[:], output[at:])
		if render_error != .None {
			delete(output, allocator)
			return nil, false
		}
		at += written
	}
	return output, true
}
