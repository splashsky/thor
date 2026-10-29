package driver

import "../source"
import "../syntax"

// Establishes only the written entry and file-selection facts; parsing and
// semantic checking remain separate obligations.
@(require_results)
single_file_package_proven :: proc(file: Package_File, suffix: string) -> bool {
	if suffix == "" || len(file.path) <= len(suffix) || file.path[len(file.path) - len(suffix):] != suffix {
		return false
	}
	base := 0
	for i in 0..<len(file.path) {
		if file.path[i] == '/' || file.path[i] == '\\' {base = i + 1}
	}
	if base >= len(file.path) - len(suffix) || file.path[base] == '.' {return false}
	for i in base..<len(file.path) - len(suffix) {
		if file.path[i] == '_' {return false}
	}
	if file.upstream_has_errors || file.outline.has_errors || file.outline.node_count <= 0 || file.outline.node_count > len(file.nodes) {
		return false
	}
	if syntax.validate_tokens(file.snapshot, file.tokens) != .None {return false}
	view, view_error := source.view(file.snapshot)
	if view_error != .None {return false}
	has_directive := false
	for token in file.tokens {
		#partial switch token.kind {
		case .File_Tag, .Dollar, .Kw_Bit_Set, .Kw_Using, .Kw_Import, .Kw_Foreign:
			return false
		case .Hash:
			has_directive = true
		}
	}
	nodes := file.nodes[:file.outline.node_count]
	if nodes[0].kind != .File {return false}
	for node, i in nodes {
		if node.kind != .Value_Declaration || node.parent != 1 {continue}
		name, value: syntax.Node
		names, values := 0, 0
		for child in nodes {
			if child.parent != syntax.Node_ID(i + 1) {continue}
			#partial switch child.kind {
			case .Name:
				name = child
				names += 1
			case .Value_Region:
				value = child
				values += 1
			}
		}
		if names != 1 || values != 1 || name.span.end > u64(len(view.text)) || name.span.start > name.span.end {continue}
		if view.text[name.span.start:name.span.end] != "main" {continue}
		at, start, end := int(name.tokens.end), int(value.tokens.start), int(value.tokens.end)
		if at + 2 != start || start + 4 > end || end > len(file.tokens) {continue}
		if file.tokens[at].kind != .Colon || file.tokens[at + 1].kind != .Colon {continue}
		if file.tokens[start].kind == .Kw_Proc && file.tokens[start + 1].kind == .Open_Paren && file.tokens[start + 2].kind == .Close_Paren && file.tokens[start + 3].kind == .Open_Brace {
			return !has_directive || single_file_assertion_body_proven(file, view.text, start, end)
		}
	}
	return false
}

@(private="package", require_results)
single_file_assertion_body_proven :: proc(file: Package_File, text: string, start, end: int) -> bool {
	tokens := file.tokens
	if start < 0 || end > len(tokens) || end <= start + 4 || tokens[end - 1].kind != .Close_Brace {return false}
	declarations := 0
	for node in file.nodes[:file.outline.node_count] {
		if node.parent != 1 {continue}
		if node.kind == .Package_Clause {continue}
		if node.kind != .Value_Declaration {return false}
		declarations += 1
	}
	if declarations != 1 {return false}
	for token, i in tokens {
		if token.kind == .Hash && (i < start + 4 || i >= end - 1) {return false}
	}
	at := start + 4
	count := 0
	for at < end - 1 {
		if tokens[at].kind == .Semicolon {at += 1; continue}
		if at + 4 > end - 1 || tokens[at].kind != .Hash || tokens[at + 1].kind != .Identifier || tokens[at + 2].kind != .Open_Paren {return false}
		name := tokens[at + 1].span
		if name.end > u64(len(text)) || name.start > name.end || text[name.start:name.end] != "assert" {return false}
		close := at + 3
		invalid_form := tokens[close].kind == .Close_Paren
		nonboolean := false
		if !invalid_form {
			if close + 1 >= end - 1 {return false}
			value := tokens[close]
			if value.kind != .Identifier && value.kind != .Integer && value.kind != .Float && value.kind != .Rune && value.kind != .String && value.kind != .Raw_String {return false}
			close += 1
			if tokens[close].kind == .Assign {
				invalid_form = true
				if value.kind != .Identifier || close + 2 >= end - 1 || tokens[close + 1].kind != .Identifier {return false}
				value = tokens[close + 1]
				close += 2
			}
			if value.span.end > u64(len(text)) || value.span.start > value.span.end {return false}
			word := text[value.span.start:value.span.end]
			if value.kind == .Identifier {
				if word != "true" && word != "false" && (invalid_form || word != "nil") {return false}
				nonboolean = word == "nil" && !invalid_form
			} else {
				nonboolean = true
				if len(word) > 1024 {return false}
				for i in int(value.span.start)..<int(value.span.end) {
					if text[i] < 0x20 || text[i] > 0x7e || text[i] == '\\' {return false}
					if value.kind == .Float && (text[i] == 'e' || text[i] == 'E') {return false}
				}
			}
		}
		if !invalid_form && tokens[close].kind == .Comma {
			if close + 2 >= end - 1 {return false}
			message := tokens[close + 1]
			if message.kind != .String && message.kind != .Raw_String {
				if !nonboolean || (message.kind != .Identifier && message.kind != .Integer && message.kind != .Rune) {return false}
			}
			if message.span.start > message.span.end || message.span.end > u64(len(text)) {return false}
			for i in int(message.span.start)..<int(message.span.end) {
				if text[i] < 0x20 || text[i] > 0x7e || text[i] == '\\' {return false}
			}
			close += 2
		}
		if tokens[close].kind != .Close_Paren {return false}
		call_start, call_end := tokens[at].span.start, tokens[close].span.end
		if call_start > call_end || call_end > u64(len(text)) {return false}
		for i in int(call_start)..<int(call_end) {
			if text[i] >= 0x7f || text[i] == '\n' || text[i] == '\r' || ((invalid_form || nonboolean) && text[i] < 0x20) {return false}
		}
		count += 1
		at = close + 1
		if at < end - 1 && tokens[at].kind != .Semicolon {return false}
	}
	return count > 0
}
