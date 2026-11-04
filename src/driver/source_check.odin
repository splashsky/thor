package driver

import "core:mem"

import "../diagnostic"
import "../lexer"
import "../literal"
import "../parser"
import "../source"
import "../syntax"

@(private="package")
Check_Bundle :: struct {
	snapshot:      source.Snapshot,
	messages:      []diagnostic.Message,
	lexer_text:    [][]u8,
	lexer_text_count: int,
	parse_notes:   []string,
	parse_text:    []u8,
	outline_copy:  []syntax.Node,
	unpublished_literal: source.Span,
	check_labels:  []diagnostic.Label,
	check_notes:   []string,
	check_pool:    []u8,
	imports:       []Package_Import,
	import_starts: []source.Span,
	import_pool:   []u8,
	package_name:  string,
	package_span:  source.Span,
	package_name_span: source.Span,
	excluded:      bool,
	parse_stop:    u64,
	has_parse_stop: bool,
	front_raw:     []lexer.Token,
	front_input:   []parser.Input_Token,
	front_nodes:   []syntax.Node,
	front_digits:  []u8,
	front_literals: []u8,
	front_workspace: parser.Expression_Workspace,
	front_parsed: Parsed_Unit,
	front_outline: parser.File_Result,
	front_raw_count: int,
	front_input_count: int,
	front_upstream_errors: bool,
	finding_count: int,
	has_errors:    bool,
	parse_phase:   bool,
	complete:      bool,
	tool_failure:  string,
	allocator:     mem.Allocator,
}

@(private="package")
check_free :: proc(bundle: ^Check_Bundle) {
	if bundle.front_parsed != nil {destroy_parsed_unit(&bundle.front_parsed)}
	if bundle.front_workspace != nil {parser.destroy_expression_workspace(&bundle.front_workspace)}
	if bundle.front_raw != nil {delete(bundle.front_raw, bundle.allocator)}
	if bundle.front_input != nil {delete(bundle.front_input, bundle.allocator)}
	if bundle.front_nodes != nil {delete(bundle.front_nodes, bundle.allocator)}
	if bundle.front_digits != nil {delete(bundle.front_digits, bundle.allocator)}
	if bundle.front_literals != nil {delete(bundle.front_literals, bundle.allocator)}
	if bundle.snapshot != nil {source.destroy_snapshot(&bundle.snapshot)}
	if bundle.messages != nil {delete(bundle.messages, bundle.allocator)}
	for text in bundle.lexer_text[:bundle.lexer_text_count] {delete(text, bundle.allocator)}
	if bundle.lexer_text != nil {delete(bundle.lexer_text, bundle.allocator)}
	if bundle.parse_notes != nil {delete(bundle.parse_notes, bundle.allocator)}
	if bundle.parse_text != nil {delete(bundle.parse_text, bundle.allocator)}
	if bundle.outline_copy != nil {delete(bundle.outline_copy, bundle.allocator)}
	if bundle.check_labels != nil {delete(bundle.check_labels, bundle.allocator)}
	if bundle.check_notes != nil {delete(bundle.check_notes, bundle.allocator)}
	if bundle.check_pool != nil {delete(bundle.check_pool, bundle.allocator)}
	if bundle.imports != nil {delete(bundle.imports, bundle.allocator)}
	if bundle.import_starts != nil {delete(bundle.import_starts, bundle.allocator)}
	if bundle.import_pool != nil {delete(bundle.import_pool, bundle.allocator)}
	bundle^ = {}
}

@(private="package")
grow_lexer_buffers :: proc(user_data: rawptr, tokens: ^[]lexer.Token, messages: ^[]diagnostic.Message, token_count, message_count: int) -> bool {
	bundle := (^Check_Bundle)(user_data)
	return grow_buffer(tokens, token_count, bundle.allocator) &&
	       grow_buffer(messages, message_count, bundle.allocator)
}

@(private="package")
allocate_lexer_text :: proc(user_data: rawptr, byte_count: int) -> ([]u8, bool) {
	bundle := (^Check_Bundle)(user_data)
	if bundle.lexer_text_count == max(int) ||
	   !grow_buffer(&bundle.lexer_text, bundle.lexer_text_count + 1, bundle.allocator) {return nil, false}
	text, error := make([]u8, byte_count, bundle.allocator)
	if error != nil || len(text) != byte_count {return nil, false}
	bundle.lexer_text[bundle.lexer_text_count] = text
	bundle.lexer_text_count += 1
	return text, true
}

@(private="package")
decode_parser_text :: proc(snapshot: source.Snapshot, token: lexer.Token, output: []u8) -> (int, bool) {
	measured, error := literal.measure_text(snapshot, token)
	if error != .None || measured.has_errors {return 0, false}
	if measured.byte_count > len(output) {return measured.byte_count, true}
	decoded, decode_error := literal.decode_text(snapshot, token, output)
	if decode_error != .None || decoded.has_errors {return 0, false}
	return decoded.byte_count, true
}

@(private="package")
parser_literal_finding :: proc(snapshot: source.Snapshot, token: lexer.Token, lexical: []diagnostic.Message) -> (diagnostic.Message, bool) {
	#partial switch token.kind {
	case .Integer, .Float:
		result, error := literal.measure_number(snapshot, token)
		if error == .None && result.has_errors {return result.diagnostic, true}
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String, .Rune:
		result, error := literal.measure_text(snapshot, token)
		if error == .None && result.has_errors {
			for finding in lexical {
				if finding.code == "LEX009" && finding.primary.start == token.span.start {return {}, false}
			}
			return result.diagnostic, true
		}
	}
	return {}, false
}

@(private="package")
parser_reserved_name :: proc(snapshot: source.Snapshot, token: lexer.Token, allow_runtime: bool) -> bool {
	name, error := lexer.spelling(snapshot, token)
	return error == .None && (name == "builtin" || name == "intrinsics" || name == "runtime" && !allow_runtime)
}

@(private="package", require_results)
check_text :: proc(name, text: string, allocator: mem.Allocator, config: Build_Config, package_suffix := "", inspect_package := false, file_id := source.File_ID(1), keep_parsed := false, budget: ^diagnostic.Budget = nil, allow_runtime := false, import_context: ^Import_Context = nil, warnings_as_errors := false, options: Check_Options = {}) -> Check_Bundle {
	bundle := Check_Bundle{allocator = allocator}
	snapshot, snapshot_error := source.create_snapshot(file_id, name, text, allocator)
	if snapshot_error != .None {
		bundle.tool_failure = "snapshot"
		return bundle
	}
	bundle.snapshot = snapshot
	messages := make([]diagnostic.Message, 64, allocator)
	if messages == nil {
		bundle.tool_failure = "allocate"
		return bundle
	}
	bundle.messages = messages
	raw := make([]lexer.Token, 64, allocator)
	if raw == nil {bundle.tool_failure = "allocate"; return bundle}
	transferred := false
	defer if !transferred {delete(raw, allocator)}
	lexical, lexical_error := lexer.scan_growing(snapshot, &raw, &messages, grow_lexer_buffers, allocate_lexer_text, rawptr(&bundle))
	bundle.messages = messages
	if lexical_error != .None || lexical.token_count >= max(int) / 2 {
		bundle.tool_failure = "lex"
		if lexical_error == .Insufficient_Buffers {bundle.tool_failure = "allocate"}
		return bundle
	}
	token_cap := lexical.token_count + 1
	literal_cap := len(text) + 1
	if literal_cap < 8192 {literal_cap = 8192}
	input := make([]parser.Input_Token, token_cap, allocator)
	nodes := make([]syntax.Node, token_cap*2, allocator)
	digits := make([]u8, literal_cap, allocator)
	literals := make([]u8, literal_cap, allocator)
	if input == nil || nodes == nil || digits == nil || literals == nil {
		if input != nil {delete(input, allocator)}
		if nodes != nil {delete(nodes, allocator)}
		if digits != nil {delete(digits, allocator)}
		if literals != nil {delete(literals, allocator)}
		bundle.tool_failure = "allocate"
		return bundle
	}
	defer if !transferred {delete(input, allocator)}
	defer if !transferred {delete(nodes, allocator)}
	defer if !transferred {delete(digits, allocator)}
	defer if !transferred {delete(literals, allocator)}
	if inspect_package {
		empty := true
		for token in raw[:lexical.token_count] {
			#partial switch token.kind {
			case .Whitespace, .Newline, .Byte_Order_Mark, .EOF:
			case:
				empty = false
			}
		}
		if empty {
			bundle.excluded = true
			bundle.complete = true
			return bundle
		}
	}
	base := lexical.diagnostic_count
	if base > len(messages) {
		bundle.tool_failure = "lex"
		return bundle
	}
	normalized, normalize_error := parser.normalize_preallocated(snapshot, raw[:lexical.token_count], input, messages[base:])
	if normalize_error != .None {
		bundle.tool_failure = "normalize"
		return bundle
	}
	base += normalized.diagnostic_count
	if base > len(messages) {
		bundle.tool_failure = "normalize"
		return bundle
	}
	workspace: parser.Expression_Workspace
	defer if !transferred {parser.destroy_expression_workspace(&workspace)}
	outline_start := base
	bundle.parse_text = make([]u8, max(len(text), 4096), allocator)
	bundle.parse_notes = make([]string, len(messages), allocator)
	if bundle.parse_text == nil || bundle.parse_notes == nil {bundle.tool_failure = "allocate"; return bundle}
	outlined: parser.File_Result
	file_error: parser.Expression_Error
	tag_context := Tag_Context{allocator = allocator, config = config, selection = {selected = true}}
	defer free_tag_context(&tag_context)
	vet_applies := len(options.vet_packages) == 0
	if !vet_applies {
		for i in 0..<normalized.token_count - 1 {
			if input[i].kind != .Kw_Package {continue}
			name := input[i + 1]
			if name.kind == .Identifier {
				for pkg in options.vet_packages {
					if pkg == text[int(name.span.start):int(name.span.end)] {vet_applies = true; break}
				}
			}
			break
		}
	}
	file_options := parser.File_Options{
		strict_style = options.strict_style,
		vet_style = vet_applies && .Style in options.vet,
		vet_semicolon = vet_applies && .Semicolon in options.vet,
		vet_tabs = vet_applies && .Tabs in options.vet,
		vet_deprecated = vet_applies && .Deprecated in options.vet,
	}
	for {
		tag_context.selection = File_Selection{selected = true, failed_line = -1}
		import_finding: parser.Import_Finding
		if import_context != nil {
			import_context.count = 0
			import_finding = graph_inline_import
		}
		outlined, file_error = parser.parse_file(snapshot, raw[:lexical.token_count], input[:normalized.token_count], nodes, messages[base:], bundle.parse_notes, bundle.parse_text, decode_parser_text, allocator, messages[:lexical.diagnostic_count], parser_literal_finding, budget, parser_reserved_name, allow_runtime, import_finding, rawptr(import_context), inspect_tags, rawptr(&tag_context), warnings_as_errors, file_options)
		if file_error != .Insufficient_Buffers {break}
		grown := false
		switch outlined.exhausted {
		case .Nodes:
			if len(nodes) <= max(int) / 2 {grown = grow_buffer(&nodes, len(nodes) * 2, allocator)}
		case .Messages:
			if len(messages) <= max(int) / 2 {grown = grow_buffer(&messages, len(messages) * 2, allocator)}
		case .Notes:
			if len(bundle.parse_notes) <= max(int) / 2 {grown = grow_buffer(&bundle.parse_notes, len(bundle.parse_notes) * 2, allocator)}
		case .Text:
			if len(bundle.parse_text) <= max(int) / 2 {grown = grow_buffer(&bundle.parse_text, len(bundle.parse_text) * 2, allocator)}
		case .None:
		}
		bundle.messages = messages
		if !grown {
			bundle.tool_failure = "allocate"
			return bundle
		}
	}
	if file_error != .None {bundle.tool_failure = "parse"; return bundle}
	copy(messages[:outlined.diagnostic_count], messages[outline_start:outline_start + outlined.diagnostic_count])
	base, outline_start = 0, 0
	discharge_base := base + outlined.diagnostic_count
	if budget != nil && budget.stopped {
		if !sort_source_findings(messages[:discharge_base], text, allocator) {bundle.tool_failure = "allocate"; return bundle}
		bundle.finding_count = discharge_base
		bundle.has_errors, bundle.parse_phase, bundle.complete = true, true, true
		return bundle
	}
	extra := 16
	for node in nodes[:outlined.node_count] {
		#partial switch node.kind {
		case .Import_Declaration, .Literal_Expression:
			if extra > max(int) - 2 {bundle.tool_failure = "allocate"; return bundle}
			extra += 2
		case .File_Tag:
			size := int(node.span.end - node.span.start)
			if size > max(int) - extra {bundle.tool_failure = "allocate"; return bundle}
			extra += size
		}
	}
	if extra > max(int) - discharge_base || !grow_buffer(&messages, discharge_base + extra, allocator) {
		bundle.messages = messages
		bundle.tool_failure = "allocate"
		return bundle
	}
	bundle.messages = messages
	for i in outline_start + 1..<discharge_base {
		for j := i; j > outline_start; j -= 1 {
			left, right := messages[j - 1], messages[j]
			left_offset, right_offset := diagnostic.reference_offset(text, left), diagnostic.reference_offset(text, right)
			swap := left_offset > right_offset
			if left_offset == right_offset && left_offset == u64(len(text)) && left.code == "PAR001" && right.code != "PAR001" {swap = true}
			if !swap {break}
			messages[j - 1], messages[j] = right, left
		}
	}
	if inspect_package {
		for message in messages[outline_start:discharge_base] {
			if message.code == "PAR002" {
				bundle.finding_count = discharge_base
				bundle.has_errors, bundle.parse_phase, bundle.complete = true, true, true
				return bundle
			}
			if message.code == "PAR141" && (!bundle.has_parse_stop || message.primary.start < bundle.parse_stop) {
				bundle.has_parse_stop = true
				bundle.parse_stop = message.primary.start
			}
		}
	}
	if inspect_package {
		file := Package_File{name, snapshot, input[:normalized.token_count], raw[:lexical.token_count], nodes[:outlined.node_count], outlined, lexical.has_errors || normalized.has_errors}
		added, inspected := inspect_file(&bundle, file, tag_context.selection, messages[discharge_base:])
		if !inspected {
			bundle.tool_failure = "package"
			return bundle
		}
		base += added
		discharge_base += added
		if bundle.excluded {
			bundle.finding_count = discharge_base
			bundle.has_errors = discharge_base > 0
			bundle.complete = true
			return bundle
		}
	}
	package_grammar_only := false
	if package_suffix != "" {
		file := Package_File{name, snapshot, input[:normalized.token_count], raw[:lexical.token_count], nodes[:outlined.node_count], outlined, lexical.has_errors || normalized.has_errors}
		if !single_file_package_proven(file, package_suffix) {
			if !single_file_grammar_source_proven(file, package_suffix) {
				bundle.tool_failure = "package"
				return bundle
			}
			package_grammar_only = true
		}
	}
	if outlined.node_count > 0 && (!inspect_package || keep_parsed) {
		outline_copy := make([]syntax.Node, outlined.node_count, allocator)
		if outline_copy == nil {
			bundle.tool_failure = "allocate"
			return bundle
		}
		copy(outline_copy, nodes[:outlined.node_count])
		bundle.outline_copy = outline_copy
	}
	parsed: Parsed_Unit
	if !inspect_package || keep_parsed {
		parsed_ok: bool
		parsed, parsed_ok = create_parsed_unit(allocator)
		if !parsed_ok {
			bundle.tool_failure = "allocate"
			return bundle
		}
	}
	defer if !transferred && parsed != nil {destroy_parsed_unit(&parsed)}
	parse_errors := outlined.has_errors || lexical.has_errors || normalized.has_errors
	literal_owner := parsed if !parse_errors else nil
	unpublished_literal: source.Span
	result := unit_file(snapshot, input[:normalized.token_count], raw[:lexical.token_count], nodes[:outlined.node_count], digits, literals, literal_owner, messages[:discharge_base], &unpublished_literal)
	if !parse_errors {bundle.unpublished_literal = unpublished_literal}
	result.has_errors = result.has_errors || parse_errors
	if !result.api_ok || result.capacity_exceeded {
		bundle.tool_failure = "parse"
		return bundle
	}
	check_tail := discharge_base
	if inspect_package {
		if bundle.has_parse_stop {
			write := 0
			for message in messages[:check_tail] {
				if diagnostic.reference_offset(text, message) <= bundle.parse_stop {
					messages[write] = message
					write += 1
				}
			}
			check_tail = write
		}
	}
	if (result.literal_findings > 0 || lexical.diagnostic_count > 0) &&
	   !sort_source_findings(messages[:check_tail], text, allocator) {
		bundle.tool_failure = "allocate"
		return bundle
	}
	if package_grammar_only {
		reported_error := false
		for message in messages[:check_tail] {
			if message.severity == .Error {reported_error = true; break}
		}
		if !result.has_errors || !result.complete || result.literal_errors != result.literal_findings || !reported_error {
			bundle.tool_failure = "package"
			return bundle
		}
	}
	for message in messages[:check_tail] {
		if message.severity == .Error {bundle.parse_phase = true; break}
	}
	if !inspect_package && !result.has_errors && checker_options_requested(options) {
		bundle.tool_failure = "check-options"
		return bundle
	}
	checking_complete := true
	if !inspect_package && !result.has_errors && result.complete {
		workspace_error: parser.Expression_Error
		workspace, workspace_error = parser.create_expression_workspace(normalized.token_count, allocator)
		if workspace_error != .None {
			bundle.tool_failure = "workspace"
			return bundle
		}
		check_tail, checking_complete = check_semantics(&bundle, config, input[:normalized.token_count], raw[:lexical.token_count], outlined, workspace, nodes, digits, literals, parsed, check_tail, package_suffix != "", warnings_as_errors)
		if bundle.tool_failure != "" {return bundle}
		messages = bundle.messages
	}
	bundle.finding_count = check_tail
	bundle.has_errors = result.has_errors
	for message in messages[:base] {
		if message.severity == .Error {bundle.has_errors = true}
	}
	for i in discharge_base..<check_tail {
		if messages[i].severity == .Error {bundle.has_errors = true; break}
	}
	bundle.complete = result.complete && checking_complete
	if inspect_package && keep_parsed && !bundle.has_errors && bundle.complete {
		bundle.front_raw = raw
		bundle.front_input = input
		bundle.front_nodes = nodes
		bundle.front_digits = digits
		bundle.front_literals = literals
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
check_semantics :: proc(bundle: ^Check_Bundle, config: Build_Config, input: []parser.Input_Token, raw: []lexer.Token, outlined: parser.File_Result, workspace: parser.Expression_Workspace, nodes: []syntax.Node, digits, literals: []u8, parsed: Parsed_Unit, tail: int, package_mode, warnings_as_errors: bool) -> (int, bool) {
	description, valid_target := check_description_for_config(config)
	if !valid_target {
		bundle.tool_failure = "target"
		return tail, false
	}
	allocator := bundle.allocator
	if tail > max(int) - 2048 || !grow_buffer(&bundle.messages, tail + 2048, allocator) {
		bundle.tool_failure = "allocate"
		return tail, false
	}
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
	checked := check_unit(bundle.snapshot, input, raw, bundle.outline_copy, outlined, workspace, description, allocator, nodes, digits, literals, bundle.messages[tail:], check_labels, check_notes, check_pool, parsed)
	if checked.error != .None {
		bundle.tool_failure = "check"
		return tail, false
	}
	result_tail := tail + checked.diagnostics
	if warnings_as_errors {
		for i in tail..<result_tail {
			if bundle.messages[i].severity == .Warning {bundle.messages[i].severity = .Error}
		}
	}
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
check_retained :: proc(bundle: ^Check_Bundle, suffix: string, config: Build_Config, warnings_as_errors := false) {
	if bundle.front_parsed == nil || !bundle.complete || bundle.has_errors {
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
	file := Package_File{view.name, bundle.snapshot, input, raw, bundle.outline_copy, bundle.front_outline, bundle.front_upstream_errors}
	if !single_file_package_proven(file, suffix) {
		bundle.tool_failure = "package"
		return
	}
	workspace, workspace_error := parser.create_expression_workspace(bundle.front_input_count, bundle.allocator)
	if workspace_error != .None {
		bundle.tool_failure = "workspace"
		return
	}
	bundle.front_workspace = workspace
	tail, complete := check_semantics(bundle, config, input, raw, bundle.front_outline, bundle.front_workspace, bundle.front_nodes, bundle.front_digits, bundle.front_literals, bundle.front_parsed, bundle.finding_count, true, warnings_as_errors)
	if bundle.tool_failure != "" {return}
	for message in bundle.messages[bundle.finding_count:tail] {
		if message.severity == .Error {bundle.has_errors = true}
	}
	bundle.finding_count = tail
	bundle.complete = complete
}
