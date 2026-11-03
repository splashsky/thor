package parser

import "core:mem"

import "../diagnostic"
import "../lexer"
import "../source"
import "../syntax"

Text_Decoder :: proc(source.Snapshot, lexer.Token, []u8) -> (int, bool)

@(require_results)
parse_file :: proc(snapshot: source.Snapshot, raw: []lexer.Token, tokens: []Input_Token, output: []syntax.Node, messages: []diagnostic.Message, notes: []string, text: []u8, decode: Text_Decoder, allocator: mem.Allocator) -> (File_Result, Expression_Error) {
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
	if allocator.procedure == nil {return {}, .Invalid_Allocator}
	if len(tokens) > max(int) / size_of(Descent_Node) || u64(len(tokens)) > u64(max(u32)) {return {}, .Too_Large}
	count := max(64, len(tokens))
	nodes, node_error := make([]Descent_Node, count, allocator)
	if node_error != nil || len(nodes) != count {return {}, .Allocation_Failed}
	state := Descent{snapshot = snapshot, raw = raw, tokens = tokens, nodes = nodes, messages = messages, notes = notes, text = text, decode_text = decode, allocator = allocator}
	defer delete(state.nodes, allocator)
	continuations := -1
	for token, i in raw {
		if token.kind == .Backslash {
			if continuations < 0 {continuations = i}
			continue
		}
		if token.kind == .Whitespace || token.kind == .Byte_Order_Mark || token.kind == .Newline {continue}
		if continuations >= 0 {
			position, _ := source.locate(snapshot, token.span.start)
			for j in continuations..<i {
				if raw[j].kind != .Backslash {continue}
				previous, _ := source.locate(snapshot, raw[j].span.start)
				if previous.line == position.line {
					point := source.Span{raw[j].span.file, raw[j].span.end, raw[j].span.end}
					parts := [?]string{"Syntax Error: Expected a newline after \\"}
					descent_message(&state, point, parts[:])
					if !state.capacity_exceeded {state.messages[state.message_count - 1].code = "PAR001"}
				}
			}
			continuations = -1
		}
	}
	root := descent_file(&state)
	if state.allocation_failed {return {}, .Allocation_Failed}
	if state.too_large {return {}, .Too_Large}
	if state.capacity_exceeded {
		if state.exhausted == .None {return {}, .Invalid_Source}
		return {exhausted = state.exhausted}, .Insufficient_Buffers
	}
	if state.halted {
		write := 0
		for message in messages[:state.message_count] {
			if message.code == "PAR149" {continue}
			messages[write] = message
			write += 1
		}
		state.message_count = write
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
	continuations = 0
	for message in messages[:state.message_count] {
		if message.code != "PAR001" {break}
		continuations += 1
	}
	write := continuations
	for message in messages[continuations:state.message_count] {
		low, high := 0, continuations
		for low < high {
			mid := low + (high - low) / 2
			if messages[mid].primary.start < message.primary.start {low = mid + 1} else {high = mid}
		}
		if low < continuations && messages[low].primary.start == message.primary.start &&
		   message.primary.start < u64(len(view.text)) && message.code != "PAR148" {
			continue
		}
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
	return {node_count = written, diagnostic_count = state.message_count, has_errors = has_errors, complete = true}, .None
}

@(private="package", require_results)
is_import_string :: proc "contextless" (kind: lexer.Kind) -> bool {
	return kind == .String || kind == .Raw_String || kind == .Multiline_String || kind == .Multiline_Raw_String
}
