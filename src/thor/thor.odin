package thor

import "core:mem"

import "../source"
import "../driver"
import "../diagnostic"
import "../lexer"

// Exit codes are stable: clean checks pass, findings and tool
// failures fail, unusable arguments are usage errors.
EXIT_CLEAN   :: 0
EXIT_FAILURE :: 1
EXIT_USAGE   :: 2

// Largest accepted source file in bytes. Larger files fail as
// tool errors, never as language findings.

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
// driver resolves and validates the configured description. Unknown
// hosts resolve to empty words. The vocabulary matches the build-tag
// words owned by the driver's file-selection tables.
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
	warnings_as_errors: bool,
	warning_parameter: string,
	thread_seen: bool,
	thread_warning: bool,
	thread_value: string,
	max_errors: int,
	max_error_seen: bool,
	max_error_value: string,
	flags: []string,
	collection_value: string,
	options: driver.Check_Options,
	definitions: [dynamic]driver.Definition,
	custom_attributes: [dynamic]string,
	vet_packages: [dynamic]string,
	vet_seen: bit_set[Vet_Argument],
	flag_error_name: string,
	flag_error_value: string,
	flag_index: int,
}

@(private="package")
Vet_Argument :: enum {
	All,
	Unused,
	Unused_Variables,
	Unused_Imports,
	Unused_Procedures,
	Shadowing,
	Using_Statement,
	Using_Parameter,
	Style,
	Semicolon,
	Cast,
	Tabs,
	When_Shadowing,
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
	Max_Error_Missing,
	Max_Error_Integer,
	Max_Error_Duplicate,
	Max_Error_Nonpositive,
	Collection_Missing,
	Collection_Syntax,
	Collection_Identifier,
	Collection_Underscore,
	Warnings_Duplicate,
	Warnings_Parameter,
	Flag_Missing,
	Flag_Duplicate,
	Flag_Parameter,
	Define_Syntax,
	Define_Identifier,
	Define_Underscore,
	Define_Duplicate,
	Attribute_Identifier,
	Division_Mode,
	Allocation,
	Vet_Packages_Required,
}

@(private="package", require_results)
flag_ascii_equal_fold :: proc(value, expected: string) -> bool {
	if len(value) != len(expected) {return false}
	for c, i in value {
		ch := c
		if ch >= 'A' && ch <= 'Z' {ch += 'a' - 'A'}
		if ch != rune(expected[i]) {return false}
	}
	return true
}

@(private="package", require_results)
flag_trim :: proc(value: string) -> string {
	start, end := 0, len(value)
	for start < end && (value[start] == ' ' || value[start] == '\t' || value[start] == '\r' || value[start] == '\n') {start += 1}
	for end > start && (value[end - 1] == ' ' || value[end - 1] == '\t' || value[end - 1] == '\r' || value[end - 1] == '\n') {end -= 1}
	return value[start:end]
}

@(private="package")
destroy_arguments :: proc(parsed: ^Arguments) {
	delete(parsed.definitions)
	delete(parsed.custom_attributes)
	delete(parsed.vet_packages)
}

@(private="package", require_results)
thread_integer :: proc(value: string) -> (valid, positive: bool, number_value: int) {
	if value == "" {return false, false, 0}
	i := 0
	negative := value[0] == '-'
	if negative {i += 1}
	if i >= len(value) {return false, false, 0}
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
			if negative {return false, false, 0}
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
			if digits == 0 {return false, false, 0}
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
		if digit < 0 || digit >= base || exponent && digit >= 10 {return false, false, 0}
		if exponent {
			exponent_digits += 1
			exponent_value = exponent_value * 10 + u64(digit)
		} else {
			digits += 1
			number = number * u64(base) + u64(digit)
		}
		i += 1
	}
	if digits == 0 || exponent && (exponent_digits == 0 || exponent_value > 512) {return false, false, 0}
	for _ in 0..<int(exponent_value) {number *= 10}
	if negative {number = 0 - number}
	return true, number != 0 && number <= u64(max(i64)), int(number)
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
	parsed = Arguments{command = "check", path = args[2], flags = args[3:], max_errors = 36}
	for flag, flag_index in args[3:] {
		parsed.flag_index = flag_index
		word := flag
		if len(word) >= 2 && word[:2] == "--" {word = word[1:]}
		if len(word) > 0 && word[0] == '-' {
			separator := 1
			for separator < len(word) && word[separator] != ':' && word[separator] != '=' {separator += 1}
			name := word[1:separator]
			param := ""
			if separator < len(word) {param = word[separator + 1:]}
			vet_argument: Vet_Argument
			vet_flag := true
			switch name {
			case "vet": vet_argument = .All
			case "vet-unused": vet_argument = .Unused
			case "vet-unused-variables": vet_argument = .Unused_Variables
			case "vet-unused-imports": vet_argument = .Unused_Imports
			case "vet-unused-procedures": vet_argument = .Unused_Procedures
			case "vet-shadowing": vet_argument = .Shadowing
			case "vet-using-stmt": vet_argument = .Using_Statement
			case "vet-using-param": vet_argument = .Using_Parameter
			case "vet-style": vet_argument = .Style
			case "vet-semicolon": vet_argument = .Semicolon
			case "vet-cast": vet_argument = .Cast
			case "vet-tabs": vet_argument = .Tabs
			case "vet-when-shadowing": vet_argument = .When_Shadowing
			case: vet_flag = false
			}
			if vet_flag {
				parsed.flag_error_name, parsed.flag_error_value = name, param
				if vet_argument in parsed.vet_seen {return parsed, .Flag_Duplicate}
				if param != "" {return parsed, .Flag_Parameter}
				parsed.vet_seen += {vet_argument}
				switch vet_argument {
				case .All:
					parsed.options.vet += {.Unused_Variables, .Unused_Imports, .Shadowing, .Using_Statement, .Deprecated, .Cast, .When_Shadowing}
				case .Unused: parsed.options.vet += {.Unused_Variables, .Unused_Imports}
				case .Unused_Variables: parsed.options.vet += {.Unused_Variables}
				case .Unused_Imports: parsed.options.vet += {.Unused_Imports}
				case .Unused_Procedures: parsed.options.vet += {.Unused_Procedures}
				case .Shadowing: parsed.options.vet += {.Shadowing}
				case .Using_Statement: parsed.options.vet += {.Using_Statement}
				case .Using_Parameter: parsed.options.vet += {.Using_Parameter}
				case .Style: parsed.options.vet += {.Style}
				case .Semicolon: parsed.options.vet += {.Semicolon}
				case .Cast: parsed.options.vet += {.Cast}
				case .Tabs: parsed.options.vet += {.Tabs}
				case .When_Shadowing: parsed.options.vet += {.When_Shadowing}
				}
				continue
			}
			if name == "no-entry-point" || name == "strict-style" || name == "define" || name == "custom-attribute" || name == "integer-division-by-zero" || name == "vet-packages" {
				parsed.flag_error_name = name
				parsed.flag_error_value = param
				if name == "no-entry-point" || name == "strict-style" {
					if name == "no-entry-point" && parsed.options.no_entry_point || name == "strict-style" && parsed.options.strict_style {return parsed, .Flag_Duplicate}
					if param != "" {return parsed, .Flag_Parameter}
					if name == "no-entry-point" {parsed.options.no_entry_point = true} else {parsed.options.strict_style = true}
					continue
				}
				if name == "integer-division-by-zero" && parsed.options.integer_division_by_zero != .Unspecified {return parsed, .Flag_Duplicate}
				if name == "vet-packages" && parsed.options.vet_packages_present {return parsed, .Flag_Duplicate}
				if param == "" {return parsed, .Flag_Missing}
				value := param
				if len(value) > 1 && value[0] == '"' && value[len(value) - 1] == '"' {value = value[1:len(value) - 1]}
				switch name {
				case "define":
					equal := 0
					for equal < len(value) && value[equal] != '=' {equal += 1}
					if equal == 0 || equal >= len(value) - 1 {return parsed, .Define_Syntax}
					key := value[:equal]
					if !lexer.valid_flag_identifier(key) {parsed.flag_error_value = key; return parsed, .Define_Identifier}
					if key == "_" {return parsed, .Define_Underscore}
					for item in parsed.definitions {
						if item.name == key {parsed.flag_error_value = key; return parsed, .Define_Duplicate}
					}
					if append(&parsed.definitions, driver.Definition{name = key, value = value[equal + 1:]}) != 1 {return parsed, .Allocation}
				case "custom-attribute", "vet-packages":
					if name == "custom-attribute" {parsed.options.custom_attributes_present = true} else {parsed.options.vet_packages_present = true}
					start := 0
					for start < len(value) {
						end := start
						for end < len(value) && value[end] != ',' {end += 1}
						attribute := flag_trim(value[start:end])
						if attribute != "" {
							if !lexer.valid_flag_identifier(attribute) {parsed.flag_error_value = attribute; return parsed, .Attribute_Identifier}
							if name == "custom-attribute" {
								if append(&parsed.custom_attributes, attribute) != 1 {return parsed, .Allocation}
							} else {
								if append(&parsed.vet_packages, attribute) != 1 {return parsed, .Allocation}
							}
						}
						start = end + 1
					}
				case "integer-division-by-zero":
					if flag_ascii_equal_fold(value, "trap") {
						parsed.options.integer_division_by_zero = .Trap
					} else if flag_ascii_equal_fold(value, "zero") {
						parsed.options.integer_division_by_zero = .Zero
					} else if flag_ascii_equal_fold(value, "self") {
						parsed.options.integer_division_by_zero = .Self
					} else if flag_ascii_equal_fold(value, "all-bits") {
						parsed.options.integer_division_by_zero = .All_Bits
					} else {
						return parsed, .Division_Mode
					}
				}
				continue
			}
		}
		warning_name := "-warnings-as-errors"
		warning_flag := flag
		if len(warning_flag) >= 2 && warning_flag[:2] == "--" {warning_flag = warning_flag[1:]}
		if len(warning_flag) >= len(warning_name) && warning_flag[:len(warning_name)] == warning_name &&
		   (len(warning_flag) == len(warning_name) || warning_flag[len(warning_name)] == ':' || warning_flag[len(warning_name)] == '=') {
			if parsed.warnings_as_errors {return parsed, .Warnings_Duplicate}
			if len(warning_flag) > len(warning_name) + 1 {
				parsed.warning_parameter = warning_flag[len(warning_name) + 1:]
				return parsed, .Warnings_Parameter
			}
			parsed.warnings_as_errors = true
			continue
		}
		max_prefix := ""
		if len(flag) >= len("-max-error-count:") && flag[:len("-max-error-count:")] == "-max-error-count:" {
			max_prefix = "-max-error-count:"
		} else if len(flag) >= len("--max-error-count:") && flag[:len("--max-error-count:")] == "--max-error-count:" {
			max_prefix = "--max-error-count:"
		}
		if max_prefix != "" || flag == "-max-error-count" || flag == "--max-error-count" {
			if parsed.max_error_seen {return parsed, .Max_Error_Duplicate}
			parsed.max_error_seen = true
			if max_prefix == "" || len(flag) == len(max_prefix) {return parsed, .Max_Error_Missing}
			parsed.max_error_value = flag[len(max_prefix):]
			valid, positive, number := thread_integer(parsed.max_error_value)
			if !valid {return parsed, .Max_Error_Integer}
			if !positive {return parsed, .Max_Error_Nonpositive}
			parsed.max_errors = number
			continue
		}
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
			valid, positive, _ := thread_integer(parsed.thread_value)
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
			if parsed.json_errors {return parsed, .Extra_Arguments}
			parsed.json_errors = true
		case "-file":
			if parsed.file_mode {return parsed, .Extra_Arguments}
			parsed.file_mode = true
		case:
			return parsed, .Extra_Arguments
		}
	}
	if .Unused_Procedures in parsed.vet_seen && !parsed.options.vet_packages_present {return parsed, .Vet_Packages_Required}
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

@(private="package")
Output_Buffer :: struct {
	data:      []u8,
	length:    int,
	allocator: mem.Allocator,
	failed:    bool,
}

@(private="package")
append_output :: proc(buffer: ^Output_Buffer, text: string) {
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

// Adapts the owned single-source result to the common finding representation.
// The returned array is caller-owned; its contents borrow the source result.
@(private="package", require_results)
source_redundant_terminator :: proc(text: string, previous, message: diagnostic.Message) -> bool {
	return message.code == "LEX008" && (previous.code == "LEX006" || previous.code == "LEX007") &&
	       previous.primary.file == message.primary.file && diagnostic.reference_offset(text, previous) == diagnostic.reference_offset(text, message)
}

@(private="package", require_results)
source_findings :: proc(bundle: ^driver.Source_Result, allocator: mem.Allocator) -> ([]driver.Package_Finding, bool) {
	if bundle.finding_count == 0 {return nil, true}
	view, err := source.view(bundle.snapshot)
	if err != .None {return nil, false}
	count := 0
	previous: diagnostic.Message
	for message in bundle.messages[:bundle.finding_count] {
		if !diagnostic.validate(message) {return nil, false}
		if count > 0 && source_redundant_terminator(view.text, previous, message) {continue}
		count += 1
		previous = message
	}
	findings := make([]driver.Package_Finding, count, allocator)
	if findings == nil {return nil, false}
	written := 0
	for message in bundle.messages[:bundle.finding_count] {
		if written > 0 && source_redundant_terminator(view.text, findings[written - 1].message, message) {continue}
		lexical_empty_line := message.code == "LEX008" && len(view.text) > 0 && view.text[len(view.text) - 1] == '\n'
		eof := bundle.parse_phase && message.code != "PAR001" && !lexical_empty_line && message.primary.start == message.primary.end && message.primary.start == u64(len(view.text))
		findings[written] = driver.Package_Finding{message, bundle.snapshot, eof}
		written += 1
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
