package parser

import "core:mem"

import "../diagnostic"
import "../lexer"
import "../source"
import "../syntax"

Text_Decoder :: proc(source.Snapshot, lexer.Token, []u8) -> (int, bool)
Literal_Finding :: proc(source.Snapshot, lexer.Token, []diagnostic.Message) -> (diagnostic.Message, bool)
Reserved_Name :: proc(source.Snapshot, lexer.Token, bool) -> bool
Import_Finding :: proc(rawptr, string, source.Span, source.Span) -> (diagnostic.Message, bool, bool)
Tag_Findings :: proc(rawptr, source.Snapshot, []lexer.Token, []Input_Token, int) -> ([]diagnostic.Message, bool, bool)

File_Options :: struct {
	strict_style: bool,
	vet_style: bool,
	vet_semicolon: bool,
	vet_tabs: bool,
	vet_deprecated: bool,
}

@(require_results)
parse_file :: proc(snapshot: source.Snapshot, raw: []lexer.Token, tokens: []Input_Token, output: []syntax.Node, messages: []diagnostic.Message, notes: []string, text: []u8, decode: Text_Decoder, allocator: mem.Allocator, lexical: []diagnostic.Message = nil, literal_finding: Literal_Finding = nil, budget: ^diagnostic.Budget = nil, reserved_name: Reserved_Name = nil, allow_runtime := false, import_finding: Import_Finding = nil, import_context: rawptr = nil, tag_findings: Tag_Findings = nil, tag_context: rawptr = nil, warnings_as_errors := false, options: File_Options = {}) -> (File_Result, Expression_Error) {
	initial_budget: diagnostic.Budget
	if budget != nil {initial_budget = budget^}
	success := false
	defer if !success && budget != nil {budget^ = initial_budget}
	validation := syntax.validate_tokens(snapshot, tokens)
	if validation == .Invalid_Source {return {}, .Invalid_Source}
	if validation != .None {return {}, .Invalid_Stream}
	view, _ := source.view(snapshot)
	if !valid_stream(snapshot, raw, u64(len(view.text))) || decode == nil {return {}, .Invalid_Stream}
	for token in tokens {
		if int(token.origin) >= len(raw) {return {}, .Invalid_Stream}
		original := raw[int(token.origin)]
		if !token.synthetic && (token.kind != original.kind || token.span != original.span) {return {}, .Invalid_Stream}
	}
	if literal_finding != nil {
		next_finding := 0
		for token in raw {
			if token.diagnostic_start != next_finding || token.diagnostic_count < 0 ||
			   token.diagnostic_count > len(lexical) - next_finding {return {}, .Invalid_Stream}
			next_finding += token.diagnostic_count
		}
		if next_finding != len(lexical) {return {}, .Invalid_Stream}
	}
	if allocator.procedure == nil {return {}, .Invalid_Allocator}
	if len(tokens) > max(int) / size_of(Descent_Node) || len(tokens) > max(int) / size_of(diagnostic.Message) ||
	   u64(len(tokens)) > u64(max(u32)) {return {}, .Too_Large}
	count := max(64, len(tokens))
	nodes, node_error := make([]Descent_Node, count, allocator)
	if node_error != nil || len(nodes) != count {return {}, .Allocation_Failed}
	deferred, deferred_error := make([]diagnostic.Message, len(tokens), allocator)
	if deferred_error != nil || len(deferred) != len(tokens) {delete(nodes, allocator); return {}, .Allocation_Failed}
	defer delete(deferred, allocator)
	state := Descent{snapshot = snapshot, raw = raw, tokens = tokens, nodes = nodes, messages = messages, notes = notes, text = text, decode_text = decode, allocator = allocator, lexical = lexical, literal_finding = literal_finding, continuation = -1, budget = budget, deferred = deferred, reserved_name = reserved_name, allow_runtime = allow_runtime, import_finding = import_finding, import_context = import_context, tag_findings = tag_findings, tag_context = tag_context, warnings_as_errors = warnings_as_errors, options = options}
	defer delete(state.nodes, allocator)
	descent_read_raw(&state, int(tokens[0].origin))
	root := descent_file(&state)
	if !state.halted {
		for finding in state.deferred[:state.deferred_count] {
			descent_publish(&state, finding)
			if state.halted || state.capacity_exceeded {break}
		}
	}
	if state.allocation_failed {return {}, .Allocation_Failed}
	if state.too_large {return {}, .Too_Large}
	if state.capacity_exceeded {
		if state.exhausted == .None {return {}, .Invalid_Source}
		return {exhausted = state.exhausted}, .Insufficient_Buffers
	}
	if tokens[state.position].kind == .Kw_Package {
		header_error := false
		for message in messages[:state.message_count] {
			if message.code == "PAR002" {header_error = true; break}
		}
		if header_error {
			write := 0
			for message in messages[:state.message_count] {
				if message.code == "PAR001" && message.primary.start > tokens[state.position].span.start {continue}
				messages[write] = message
				write += 1
			}
			state.message_count = write
		}
	}
	continuations := 0
	for message in messages[:state.message_count] {
		if message.code == "PAR001" {continuations += 1}
	}
	points: []u64
	if continuations > 0 {
		points, _ = make([]u64, continuations, allocator)
		if len(points) != continuations {return {}, .Allocation_Failed}
		defer delete(points, allocator)
		at := 0
		for message in messages[:state.message_count] {
			if message.code == "PAR001" {points[at] = message.primary.start; at += 1}
		}
	}
	write := 0
	for message in messages[:state.message_count] {
		suppress := false
		offset := diagnostic.reference_offset(view.text, message)
		if continuations > 0 && len(message.code) >= 3 && message.code[:3] == "PAR" &&
		   message.code != "PAR001" && message.code != "PAR148" && offset < u64(len(view.text)) {
			low, high := 0, continuations
			for low < high {
				mid := low + (high - low) / 2
				if points[mid] < offset {low = mid + 1} else {high = mid}
			}
			suppress = low < continuations && points[low] == offset
		}
		if suppress {continue}
		messages[write] = message
		write += 1
	}
	state.message_count = write
	if state.node_count > max(int) / size_of(Descent_Write_Frame) {return {}, .Too_Large}
	stack, stack_error := make([]Descent_Write_Frame, state.node_count, allocator)
	if stack_error != nil || len(stack) != state.node_count {return {}, .Allocation_Failed}
	defer delete(stack, allocator)
	written, ok := descent_write_nodes(&state, root, output, stack)
	if !ok {return {exhausted = .Nodes}, .Insufficient_Buffers}
	has_errors := false
	for message in messages[:state.message_count] {
		if message.severity == .Error {has_errors = true; break}
	}
	success = true
	return {node_count = written, diagnostic_count = state.message_count, has_errors = has_errors, complete = true}, .None
}

@(private="package", require_results)
is_import_string :: proc "contextless" (kind: lexer.Kind) -> bool {
	return kind == .String || kind == .Raw_String || kind == .Multiline_String || kind == .Multiline_Raw_String
}
