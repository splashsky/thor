package driver

import "core:mem"
import "../syntax"

@(private="package")
group_written_type :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> (string, bool) {
	node, ok := check_at(nodes, id)
	if !ok || node.span.end < node.span.start || node.span.end > u64(len(state.text)) { return "", false }
	start, end := int(node.tokens.start), int(node.tokens.end)
	if start < 0 || end < start || end > len(state.tokens) { return "", false }
	out := make([]u8, int(node.span.end - node.span.start), scratch)
	if out == nil { state.error = .Capacity; return "", false }
	at := 0
	for token in state.tokens[start:end] {
		if token.synthetic { continue }
		#partial switch token.kind {
		case .Whitespace, .Newline, .Line_Comment, .Block_Comment:
			continue
		case .Identifier, .Integer, .Kw_Typeid, .Pointer, .Open_Paren, .Close_Paren, .Open_Bracket, .Close_Bracket, .Dot, .Range:
		case:
			return "", false
		}
		if token.span.end < token.span.start || token.span.start < node.span.start || token.span.end > node.span.end { return "", false }
		at += copy(out[at:], state.text[token.span.start:token.span.end])
	}
	if at == 0 { return "", false }
	return string(out[:at]), true
}

@(private="package")
group_written_signature :: proc(state: ^Check_State, nodes: []syntax.Node, proc_type: syntax.Node_ID, info: ^Sig_Info, scratch: mem.Allocator) -> (string, bool) {
	node, ok := check_at(nodes, proc_type)
	if !ok || node.span.end < node.span.start || node.span.end > u64(len(state.text)) { return "", false }
	start, end := int(node.tokens.start), int(node.tokens.end)
	if start < 0 || end < start || end > len(state.tokens) { return "", false }
	for token in state.tokens[start:end] {
		if token.kind == .Kw_Using || token.kind == .Hash || token.kind == .Dollar { return "", false }
	}
	param_types: [32]string
	result_types: [32]string
	for i in 0..<info.param_count {
		part := info.params[i]
		if part.default != 0 || part.no_alias || part.by_ptr || part.no_capture || part.any_int { return "", false }
		written, written_ok := group_written_type(state, nodes, part.types, scratch)
		if !written_ok { return "", false }
		param_types[i] = written
	}
	for i in 0..<info.result_count {
		part := info.results[i]
		if part.default != 0 || part.no_alias || part.by_ptr || part.no_capture || part.any_int { return "", false }
		written, written_ok := group_written_type(state, nodes, part.types, scratch)
		if !written_ok { return "", false }
		result_types[i] = written
	}
	width := int(node.span.end - node.span.start)
	if width > max(int) - 128 || end - start > (max(int) - width - 128) / 4 { state.error = .Capacity; return "", false }
	out := make([]u8, width + 4 * (end - start) + 128, scratch)
	if out == nil { state.error = .Capacity; return "", false }
	at := copy(out, "proc(")
	for i in 0..<info.param_count {
		part := info.params[i]
		if i > 0 { at += copy(out[at:], ", ") }
		for j in 0..<part.name_count {
			if part.names[j].text == "" { continue }
			if j > 0 { at += copy(out[at:], ", ") }
			at += copy(out[at:], part.names[j].text)
		}
		if part.name_count > 0 && part.names[0].text != "" { at += copy(out[at:], ": ") }
		at += copy(out[at:], param_types[i])
	}
	at += copy(out[at:], ")")
	if info.result_count == 1 && info.results[0].name_count == 0 {
		at += copy(out[at:], " -> ")
		at += copy(out[at:], result_types[0])
	} else if info.result_count > 0 {
		at += copy(out[at:], " -> (")
		for i in 0..<info.result_count {
			part := info.results[i]
			if i > 0 { at += copy(out[at:], ", ") }
			for j in 0..<part.name_count {
				if j > 0 { at += copy(out[at:], ", ") }
				at += copy(out[at:], part.names[j].text)
			}
			at += copy(out[at:], ": ")
			at += copy(out[at:], result_types[i])
		}
		at += copy(out[at:], ")")
	}
	return string(out[:at]), true
}
