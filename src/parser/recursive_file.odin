package parser

import "core:mem"

import "../diagnostic"
import "../lexer"
import "../source"
import "../syntax"

Text_Decoder :: proc(source.Snapshot, lexer.Token, []u8) -> (int, bool)

@(require_results)
parse_recursive_file :: proc(snapshot: source.Snapshot, raw: []lexer.Token, tokens: []Input_Token, output: []syntax.Node, messages: []diagnostic.Message, text: []u8, decode: Text_Decoder, allocator: mem.Allocator) -> (File_Result, Expression_Error) {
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
	if len(tokens) > (max(int) - 16) / 12 || u64(len(tokens)) > (u64(max(u32)) - 16) / 12 {return {}, .Too_Large}
	count := len(tokens)*12 + 16
	if count > max(int) / size_of(Descent_Node) || count > max(int) / size_of(Descent_Write_Frame) {return {}, .Too_Large}
	nodes, node_error := make([]Descent_Node, count, allocator)
	if node_error != nil || len(nodes) != count {return {}, .Allocation_Failed}
	defer delete(nodes, allocator)
	stack, stack_error := make([]Descent_Write_Frame, count, allocator)
	if stack_error != nil || len(stack) != count {return {}, .Allocation_Failed}
	defer delete(stack, allocator)
	state := Descent{snapshot = snapshot, raw = raw, tokens = tokens, nodes = nodes, messages = messages, text = text, decode_text = decode}
	root := descent_file(&state)
	if state.capacity_exceeded {return {}, .Insufficient_Buffers}
	written, ok := descent_write_nodes(&state, root, output, stack)
	if !ok {return {}, .Insufficient_Buffers}
	return {node_count = written, diagnostic_count = state.message_count, has_errors = state.message_count > 0, complete = true}, .None
}
