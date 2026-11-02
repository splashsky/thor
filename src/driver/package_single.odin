package driver

import "../source"
import "../syntax"

@(private="package", require_results)
single_file_source_facts :: proc(file: Package_File, suffix: string) -> (ok, has_directive: bool) {
	if suffix == "" || len(file.path) <= len(suffix) || file.path[len(file.path) - len(suffix):] != suffix {
		return false, false
	}
	base := 0
	for i in 0..<len(file.path) {
		if file.path[i] == '/' || file.path[i] == '\\' {base = i + 1}
	}
	if base >= len(file.path) - len(suffix) || file.path[base] == '.' {return false, false}
	for i in base..<len(file.path) - len(suffix) {
		if file.path[i] == '_' {return false, false}
	}
	if syntax.validate_tokens(file.snapshot, file.tokens) != .None {return false, false}
	for token in file.tokens {
		#partial switch token.kind {
		case .File_Tag, .Dollar, .Kw_Bit_Set, .Kw_Using, .Kw_Import, .Kw_Foreign:
			return false, false
		case .Hash:
			has_directive = true
		}
	}
	return true, has_directive
}

// Establishes file-selection facts without asserting semantic completeness.
@(require_results)
single_file_grammar_source_proven :: proc(file: Package_File, suffix: string) -> bool {
	ok, _ := single_file_source_facts(file, suffix)
	return ok
}

// Establishes only the written entry and file-selection facts; parsing and
// semantic checking remain separate obligations.
@(require_results)
single_file_package_proven :: proc(file: Package_File, suffix: string) -> bool {
	ok, has_directive := single_file_source_facts(file, suffix)
	if !ok || file.upstream_has_errors || file.outline.has_errors || file.outline.node_count <= 0 || file.outline.node_count > len(file.nodes) {
		return false
	}
	view, view_error := source.view(file.snapshot)
	if view_error != .None {return false}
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
			return !has_directive || single_file_assertion_body_proven(file, view.text, start, end) || single_file_prefix_signature_proven(file, view.text, start, end)
		}
	}
	return false
}

@(private="package", require_results)
single_file_prefix_signature_proven :: proc(file: Package_File, text: string, entry_start, entry_end: int) -> bool {
	tokens := file.tokens
	if entry_end != entry_start + 5 || tokens[entry_end - 1].kind != .Close_Brace {return false}
	for i in 0..<len(text) {
		if text[i] >= 0x7f {return false}
	}
	nodes := file.nodes[:file.outline.node_count]
	declarations, clauses, hashes, procedures := 0, 0, 0, 0
	names_seen: [18]string
	for token in tokens {
		if token.kind == .Hash {hashes += 1}
	}
	if hashes != 1 {return false}
	for node, i in nodes {
		if node.parent != 1 {continue}
		if node.kind == .Package_Clause {clauses += 1; continue}
		if node.kind != .Value_Declaration {return false}
		declarations += 1
		if declarations > len(names_seen) {return false}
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
		if names != 1 || values != 1 || name.span.start > name.span.end || name.span.end > u64(len(text)) {return false}
		word := text[name.span.start:name.span.end]
		for previous in names_seen[:declarations - 1] {
			if previous == word {return false}
		}
		names_seen[declarations - 1] = word
		if word == "main" {
			if int(value.tokens.start) != entry_start || int(value.tokens.end) != entry_end {return false}
			continue
		}
		if single_file_prefix_reserved_name(word) || len(word) > 64 {return false}
		at, start, end := int(name.tokens.end), int(value.tokens.start), int(value.tokens.end)
		if at < 0 || start < 0 || end > len(tokens) || at + 2 != start || start >= end {return false}
		if tokens[at].kind != .Colon || tokens[at + 1].kind != .Colon {return false}
		if tokens[start].kind != .Kw_Proc {
			if !single_file_prefix_support_type(file, text, start, end) {return false}
			continue
		}
		procedures += 1
		if procedures != 1 || start + 6 > end {return false}
		if tokens[start + 1].kind != .Open_Paren || tokens[start + 2].kind != .Hash || tokens[start + 3].kind != .Identifier {return false}
		prefix := tokens[start + 3].span
		if prefix.start > prefix.end || prefix.end > u64(len(text)) {return false}
		directive := text[prefix.start:prefix.end]
		if directive != "no_alias" && directive != "by_ptr" && directive != "no_capture" && directive != "any_int" {return false}
		type_start := start + 4
		named := false
		if tokens[type_start].kind == .Identifier && tokens[type_start + 1].kind == .Colon {
			param := tokens[type_start].span
			if param.start > param.end || param.end > u64(len(text)) {return false}
			param_name := text[param.start:param.end]
			if single_file_prefix_reserved_name(param_name) || len(param_name) > 64 {return false}
			named = true
			type_start += 2
		} else if tokens[end - 1].kind != .Close_Paren {
			return false
		}
		if type_start >= end {return false}
		if tokens[type_start].kind == .Assign {
			if !named || type_start + 5 != end || tokens[type_start + 2].kind != .Close_Paren || tokens[type_start + 3].kind != .Open_Brace || tokens[type_start + 4].kind != .Close_Brace {return false}
			value := tokens[type_start + 1]
			if value.span.start >= value.span.end || value.span.end > u64(len(text)) {return false}
			literal := text[value.span.start:value.span.end]
			digit := value.kind == .Integer && len(literal) == 1 && literal[0] >= '0' && literal[0] <= '9'
			nil_default := value.kind == .Identifier && literal == "nil"
			boolean_default := value.kind == .Identifier && (literal == "true" || literal == "false")
			if !digit && !nil_default && !boolean_default {return false}
		} else if !single_file_prefix_parameter_type(file, text, word, type_start, end, named) {return false}
		span := value.span
		if span.start > span.end || span.end > u64(len(text)) {return false}
		for b in int(span.start)..<int(span.end) {
			if text[b] < 0x20 || text[b] > 0x7e {return false}
		}
	}
	return declarations >= 2 && clauses == 1 && procedures == 1
}

// Proves one complete parameter type and an empty procedure body or type tail.
@(private="package", require_results)
single_file_prefix_parameter_type :: proc(file: Package_File, text, procedure_name: string, start, end: int, named: bool) -> bool {
	tokens := file.tokens
	if start < 0 || start >= end || end > len(tokens) {return false}
	at := start
	if tokens[at].kind == .Kw_Proc {
		if at + 3 > end || tokens[at + 1].kind != .Open_Paren || tokens[at + 2].kind != .Close_Paren {return false}
		at += 3
	} else if tokens[at].kind == .Kw_Typeid {
		at += 1
	} else {
		wrapped := false
		dynamic_array := false
		if tokens[at].kind == .Pointer {
			wrapped = true
			at += 1
		} else if tokens[at].kind == .Open_Bracket {
			wrapped = true
			if at + 2 >= end {return false}
			if tokens[at + 1].kind == .Kw_Dynamic && tokens[at + 2].kind == .Close_Bracket {
				at += 3
				dynamic_array = true
			} else if tokens[at + 1].kind == .Close_Bracket {
				at += 2
			} else if tokens[at + 2].kind == .Close_Bracket && tokens[at + 1].kind == .Pointer {
				at += 3
			} else if tokens[at + 2].kind == .Close_Bracket && tokens[at + 1].kind == .Integer {
				span := tokens[at + 1].span
				if span.start >= span.end || span.end > u64(len(text)) || span.end - span.start != 1 || text[span.start] < '0' || text[span.start] > '9' {return false}
				at += 3
			} else {return false}
		}
		if dynamic_array && at < end && tokens[at].kind == .Pointer {
			at += 1
		} else if dynamic_array && at + 2 < end && tokens[at].kind == .Open_Bracket && tokens[at + 1].kind == .Kw_Dynamic && tokens[at + 2].kind == .Close_Bracket {
			at += 3
		}
		if at >= end || tokens[at].kind != .Identifier {return false}
		span := tokens[at].span
		if span.start > span.end || span.end > u64(len(text)) {return false}
		type_name := text[span.start:span.end]
		if dynamic_array && !single_file_prefix_builtin_type(type_name) {return false}
		self_type := type_name == procedure_name
		if self_type && tokens[end - 1].kind != .Close_Brace {return false}
		if wrapped && !dynamic_array {
			if type_name != "int" && !self_type {return false}
		} else if !self_type && !single_file_prefix_builtin_type(type_name) && !single_file_prefix_support_name(file, text, type_name) {
			return false
		}
		at += 1
	}
	if at < end && tokens[at].kind == .Assign {
		if !named || at + 3 > end || tokens[at + 2].kind != .Close_Paren {return false}
		literal_body := at + 5 == end && tokens[at + 3].kind == .Open_Brace && tokens[at + 4].kind == .Close_Brace
		type_only := at + 3 == end && start + 1 == at && tokens[start].kind == .Kw_Typeid
		if !literal_body && !type_only {return false}
		if !single_file_prefix_typed_default_type(file, text, start, at) {return false}
		value := tokens[at + 1]
		if value.span.start >= value.span.end || value.span.end > u64(len(text)) {return false}
		literal := text[value.span.start:value.span.end]
		return (value.kind == .Integer && len(literal) == 1 && literal[0] >= '0' && literal[0] <= '9') || (value.kind == .Identifier && (literal == "nil" || literal == "true" || literal == "false"))
	}
	if at + 1 == end {return tokens[at].kind == .Close_Paren}
	return at + 3 == end && tokens[at].kind == .Close_Paren && tokens[at + 1].kind == .Open_Brace && tokens[at + 2].kind == .Close_Brace
}

// Recognizes the bounded literal-default type syntax.
@(private="package", require_results)
single_file_prefix_typed_default_type :: proc(file: Package_File, text: string, start, end: int) -> bool {
	tokens := file.tokens
	if end == start + 1 {
		word := tokens[start]
		if word.kind == .Kw_Typeid {return true}
		return word.kind == .Identifier && word.span.start < word.span.end && word.span.end <= u64(len(text)) && single_file_prefix_builtin_type(text[word.span.start:word.span.end])
	}
	if end == start + 2 && tokens[start].kind == .Pointer {return single_file_prefix_token_word(file, text, start + 1, "int")}
	if end == start + 3 && tokens[start].kind == .Open_Bracket && tokens[start + 1].kind == .Close_Bracket {return single_file_prefix_token_word(file, text, start + 2, "int")}
	if end == start + 4 && tokens[start].kind == .Open_Bracket && tokens[start + 2].kind == .Close_Bracket {
		bound := tokens[start + 1]
		two := bound.kind == .Integer && bound.span.start < bound.span.end && bound.span.end <= u64(len(text)) && text[bound.span.start:bound.span.end] == "2"
		return (bound.kind == .Pointer || two) && single_file_prefix_token_word(file, text, start + 3, "int")
	}
	return end == start + 3 && tokens[start].kind == .Kw_Proc && tokens[start + 1].kind == .Open_Paren && tokens[start + 2].kind == .Close_Paren
}

// Resolves only names of independently proven pointer-type definitions.
@(private="package", require_results)
single_file_prefix_support_name :: proc(file: Package_File, text, name: string) -> bool {
	nodes := file.nodes[:file.outline.node_count]
	for node, i in nodes {
		if node.parent != 1 || node.kind != .Value_Declaration {continue}
		binding, value: syntax.Node
		names, values := 0, 0
		for child in nodes {
			if child.parent != syntax.Node_ID(i + 1) {continue}
			#partial switch child.kind {
			case .Name:
				binding = child
				names += 1
			case .Value_Region:
				value = child
				values += 1
			}
		}
		if names != 1 || values != 1 || binding.span.start > binding.span.end || binding.span.end > u64(len(text)) {continue}
		if text[binding.span.start:binding.span.end] != name {continue}
		at, start, end := int(binding.tokens.end), int(value.tokens.start), int(value.tokens.end)
		if at < 0 || at + 2 != start || start >= end || end > len(file.tokens) {return false}
		if file.tokens[at].kind != .Colon || file.tokens[at + 1].kind != .Colon {return false}
		return single_file_prefix_support_type(file, text, start, end)
	}
	return false
}

// Additional declarations are independent pointer-type definitions: they
// cannot change any type named by the proven signature.
@(private="package", require_results)
single_file_prefix_support_type :: proc(file: Package_File, text: string, start, end: int) -> bool {
	tokens := file.tokens
	if start < 0 || start >= end || end > len(tokens) {return false}
	if end == start + 2 && tokens[start].kind == .Pointer {
		return single_file_prefix_token_word(file, text, start + 1, "int")
	}
	if tokens[start].kind == .Kw_Distinct {
		if end == start + 2 {return single_file_prefix_token_word(file, text, start + 1, "rawptr")}
		if end == start + 3 && tokens[start + 1].kind == .Pointer {return single_file_prefix_token_word(file, text, start + 2, "int")}
		return false
	}
	if end == start + 7 && tokens[start].kind == .Kw_Union && tokens[start + 1].kind == .Open_Brace && tokens[start + 2].kind == .Pointer && tokens[start + 4].kind == .Comma && tokens[start + 6].kind == .Close_Brace {
		return single_file_prefix_token_word(file, text, start + 3, "int") && single_file_prefix_token_word(file, text, start + 5, "rawptr")
	}
	return false
}

@(private="package", require_results)
single_file_prefix_token_word :: proc(file: Package_File, text: string, index: int, word: string) -> bool {
	if index < 0 || index >= len(file.tokens) || file.tokens[index].kind != .Identifier {return false}
	span := file.tokens[index].span
	return span.start <= span.end && span.end <= u64(len(text)) && text[span.start:span.end] == word
}

@(private="package", require_results)
single_file_prefix_builtin_type :: proc "contextless" (word: string) -> bool {
	return word == "int" || word == "i32" || word == "bool" || word == "b32" || word == "f32" || word == "string" || word == "rawptr" || word == "uintptr" || word == "cstring" || word == "any"
}

@(private="package", require_results)
single_file_prefix_reserved_name :: proc "contextless" (word: string) -> bool {
	return word == "" || word == "_" || word == "true" || word == "false" || word == "nil" || word == "context" || single_file_prefix_builtin_type(word)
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
	if single_file_local_boolean_assertion_proven(file, text, start, end) {return true}
	if single_file_local_runtime_assertion_proven(file, text, start, end) {return true}
	if single_file_assertion_initializer_proven(file, text, start, end) {return true}
	if single_file_assertion_value_proven(file, text, start, end) {return true}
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
			if value.kind == .Integer && len(word) == 1 && word[0] >= '0' && word[0] <= '9' && close + 2 < end - 1 && (tokens[close].kind == .Equal || tokens[close].kind == .Not_Equal) && tokens[close + 1].kind == .Integer && tokens[close + 2].kind == .Close_Paren {
				operator, right := tokens[close].span, tokens[close + 1].span
				if right.start > right.end || right.end > u64(len(text)) || right.end - right.start != 1 || text[right.start] < '0' || text[right.start] > '9' {return false}
				if operator.start != value.span.end + 1 || right.start != operator.end + 1 || text[value.span.end] != ' ' || text[operator.end] != ' ' {return false}
				nonboolean = false
				close += 2
			}
		}
		multiline_message: source.Span
		if !invalid_form && tokens[close].kind == .Comma {
			if close + 2 >= end - 1 {return false}
			message_at := close + 1
			groups := 0
			for message_at < end - 1 && tokens[message_at].kind == .Open_Paren {
				groups += 1
				if groups > 64 {return false}
				message_at += 1
			}
			if message_at >= end - 1 {return false}
			message := tokens[message_at]
			multiline := message.kind == .Multiline_String || message.kind == .Multiline_Raw_String
			if message.kind != .String && message.kind != .Raw_String && !multiline {
				if groups != 0 || !nonboolean || (message.kind != .Identifier && message.kind != .Integer && message.kind != .Rune) {return false}
			}
			if message.span.start > message.span.end || message.span.end > u64(len(text)) {return false}
			for i in int(message.span.start)..<int(message.span.end) {
				if multiline && (text[i] == '\n' || text[i] == '\r' || text[i] == '\t') {continue}
				if text[i] < 0x20 || text[i] > 0x7e || text[i] == '\\' {return false}
			}
			if multiline {multiline_message = message.span}
			close = message_at + 1
			for _ in 0..<groups {
				if close >= end - 1 || tokens[close].kind != .Close_Paren {return false}
				close += 1
			}
		}
		if tokens[close].kind != .Close_Paren {return false}
		call_start, call_end := tokens[at].span.start, tokens[close].span.end
		if call_start > call_end || call_end > u64(len(text)) {return false}
		for i in int(call_start)..<int(call_end) {
			if u64(i) >= multiline_message.start && u64(i) < multiline_message.end && (text[i] == '\n' || text[i] == '\r' || text[i] == '\t') {continue}
			if text[i] >= 0x7f || text[i] == '\n' || text[i] == '\r' || ((invalid_form || nonboolean) && text[i] < 0x20) {return false}
		}
		count += 1
		at = close + 1
		if at < end - 1 && tokens[at].kind != .Semicolon {return false}
	}
	return count > 0
}

// A bare assertion directive in a single blank assignment has no package
// dependencies and is checked as a value by the normal body walker.
@(private="package", require_results)
single_file_assertion_value_proven :: proc(file: Package_File, text: string, start, end: int) -> bool {
	for i in 0..<len(text) {
		if text[i] >= 0x7f {return false}
	}
	tokens := file.tokens
	at := start + 4
	if at + 4 > end - 1 || tokens[at].kind != .Identifier || tokens[at + 1].kind != .Assign || tokens[at + 2].kind != .Hash || tokens[at + 3].kind != .Identifier {return false}
	blank, directive := tokens[at].span, tokens[at + 3].span
	if blank.start > blank.end || blank.end > u64(len(text)) || directive.start > directive.end || directive.end > u64(len(text)) {return false}
	if text[blank.start:blank.end] != "_" || text[directive.start:directive.end] != "assert" {return false}
	at += 4
	for at < end - 1 && tokens[at].kind == .Semicolon {at += 1}
	return at == end - 1
}

// One integer initializer cannot accept the boolean result of a successful
// assertion. The following blank assignment uses the declared local name.
@(private="package", require_results)
single_file_assertion_initializer_proven :: proc(file: Package_File, text: string, start, end: int) -> bool {
	for i in 0..<len(text) {
		if text[i] >= 0x7f {return false}
	}
	tokens := file.tokens
	at := start + 4
	if at + 9 >= end - 1 || tokens[at].kind != .Identifier || tokens[at + 1].kind != .Colon || tokens[at + 2].kind != .Identifier || tokens[at + 3].kind != .Assign || tokens[at + 4].kind != .Hash || tokens[at + 5].kind != .Identifier || tokens[at + 6].kind != .Open_Paren || tokens[at + 7].kind != .Identifier {return false}
	name, type_name, directive, condition := tokens[at].span, tokens[at + 2].span, tokens[at + 5].span, tokens[at + 7].span
	for part in ([4]source.Span{name, type_name, directive, condition}) {
		if part.start > part.end || part.end > u64(len(text)) {return false}
	}
	word := text[name.start:name.end]
	if len(word) > 64 || single_file_prefix_reserved_name(word) || word == "main" || word == "assert" {return false}
	if text[type_name.start:type_name.end] != "int" || text[directive.start:directive.end] != "assert" || text[condition.start:condition.end] != "true" {return false}
	close := at + 8
	if tokens[close].kind == .Comma {
		if close + 2 >= end - 1 {return false}
		message := tokens[close + 1]
		if message.kind != .String && message.kind != .Raw_String {return false}
		if message.span.start > message.span.end || message.span.end > u64(len(text)) || message.span.end - message.span.start > 1024 {return false}
		close += 2
	}
	if tokens[close].kind != .Close_Paren {return false}
	call_start, call_end := tokens[at + 4].span.start, tokens[close].span.end
	if call_start > call_end || call_end > u64(len(text)) {return false}
	for i in int(call_start)..<int(call_end) {
		if text[i] < 0x20 || text[i] > 0x7e || text[i] == '\\' {return false}
	}
	at = close + 1
	if at >= end - 1 || tokens[at].kind != .Semicolon {return false}
	for at < end - 1 && tokens[at].kind == .Semicolon {at += 1}
	if at + 3 > end - 1 || tokens[at].kind != .Identifier || tokens[at + 1].kind != .Assign || tokens[at + 2].kind != .Identifier {return false}
	blank, used := tokens[at].span, tokens[at + 2].span
	if blank.start > blank.end || blank.end > u64(len(text)) || used.start > used.end || used.end > u64(len(text)) {return false}
	if text[blank.start:blank.end] != "_" || text[used.start:used.end] != word {return false}
	at += 3
	for at < end - 1 && tokens[at].kind == .Semicolon {at += 1}
	return at == end - 1
}

// One local integer variable followed by a comparison assertion has no
// package-level name dependencies. Its ignored message is a single token.
@(private="package", require_results)
single_file_local_runtime_assertion_proven :: proc(file: Package_File, text: string, start, end: int) -> bool {
	for i in 0..<len(text) {
		if text[i] >= 0x7f {return false}
	}
	tokens := file.tokens
	at := start + 4
	if at + 4 >= end - 1 || tokens[at].kind != .Identifier || tokens[at + 1].kind != .Colon || tokens[at + 2].kind != .Assign || tokens[at + 3].kind != .Integer {return false}
	name, initial := tokens[at].span, tokens[at + 3].span
	if name.start > name.end || name.end > u64(len(text)) || initial.start > initial.end || initial.end > u64(len(text)) {return false}
	word := text[name.start:name.end]
	if len(word) > 64 || single_file_prefix_reserved_name(word) || word == "main" || word == "assert" {return false}
	if initial.end - initial.start != 1 || text[initial.start] < '0' || text[initial.start] > '9' {return false}
	at += 4
	if tokens[at].kind != .Semicolon {return false}
	for at < end - 1 && tokens[at].kind == .Semicolon {at += 1}
	if at + 6 >= end - 1 || tokens[at].kind != .Hash || tokens[at + 1].kind != .Identifier || tokens[at + 2].kind != .Open_Paren || tokens[at + 3].kind != .Identifier {return false}
	directive, left := tokens[at + 1].span, tokens[at + 3].span
	if directive.start > directive.end || directive.end > u64(len(text)) || left.start > left.end || left.end > u64(len(text)) {return false}
	if text[directive.start:directive.end] != "assert" || text[left.start:left.end] != word {return false}
	operator, right := tokens[at + 4], tokens[at + 5]
	if (operator.kind != .Equal && operator.kind != .Not_Equal) || right.kind != .Integer {return false}
	if right.span.start > right.span.end || right.span.end > u64(len(text)) || right.span.end - right.span.start != 1 || text[right.span.start] < '0' || text[right.span.start] > '9' {return false}
	if operator.span.start != left.end + 1 || right.span.start != operator.span.end + 1 || text[left.end] != ' ' || text[operator.span.end] != ' ' {return false}
	close := at + 6
	if tokens[close].kind == .Comma {
		if close + 2 >= end - 1 {return false}
		message := tokens[close + 1]
		if message.kind != .Identifier && message.kind != .Integer && message.kind != .String && message.kind != .Raw_String {return false}
		if message.span.start > message.span.end || message.span.end > u64(len(text)) || message.span.end - message.span.start > 1024 {return false}
		close += 2
	}
	if tokens[close].kind != .Close_Paren {return false}
	call_start, call_end := tokens[at].span.start, tokens[close].span.end
	if call_start > call_end || call_end > u64(len(text)) {return false}
	for i in int(call_start)..<int(call_end) {
		if text[i] < 0x20 || text[i] > 0x7e || text[i] == '\\' {return false}
	}
	at = close + 1
	for at < end - 1 && tokens[at].kind == .Semicolon {at += 1}
	return at == end - 1
}

@(private="package", require_results)
single_file_local_boolean_assertion_proven :: proc(file: Package_File, text: string, start, end: int) -> bool {
	for i in 0..<len(text) {
		if text[i] >= 0x7f {return false}
	}
	tokens := file.tokens
	decl_name, arg_name := "", ""
	declarations, calls := 0, 0
	at := start + 4
	for at < end - 1 {
		if tokens[at].kind == .Semicolon {at += 1; continue}
		if tokens[at].kind == .Identifier {
			if at + 3 >= end - 1 || tokens[at + 1].kind != .Colon || tokens[at + 2].kind != .Colon || tokens[at + 3].kind != .Identifier {return false}
			name, value := tokens[at].span, tokens[at + 3].span
			if name.start > name.end || name.end > u64(len(text)) || value.start > value.end || value.end > u64(len(text)) {return false}
			decl_name = text[name.start:name.end]
			word := text[value.start:value.end]
			if decl_name == "_" || decl_name == "true" || decl_name == "false" || len(decl_name) > 1024 || (word != "true" && word != "false") {return false}
			declarations += 1
			at += 4
		} else if tokens[at].kind == .Hash {
			if at + 4 >= end - 1 || tokens[at + 1].kind != .Identifier || tokens[at + 2].kind != .Open_Paren || tokens[at + 3].kind != .Identifier || tokens[at + 4].kind != .Close_Paren {return false}
			name, arg := tokens[at + 1].span, tokens[at + 3].span
			if name.start > name.end || name.end > u64(len(text)) || arg.start > arg.end || arg.end > u64(len(text)) {return false}
			if text[name.start:name.end] != "assert" {return false}
			arg_name = text[arg.start:arg.end]
			call_start, call_end := tokens[at].span.start, tokens[at + 4].span.end
			if call_start > call_end || call_end > u64(len(text)) {return false}
			for i in int(call_start)..<int(call_end) {
				if text[i] < 0x20 || text[i] > 0x7e {return false}
			}
			calls += 1
			at += 5
		} else {
			return false
		}
		if at < end - 1 && tokens[at].kind != .Semicolon {return false}
	}
	return declarations == 1 && calls == 1 && decl_name == arg_name
}
