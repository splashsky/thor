package parser

import "../source"
import "../lexer"
import "../syntax"
import "../diagnostic"

@(private="package")
Outline_State :: struct {
	tokens: []Input_Token,
	nodes: []syntax.Node,
	messages: []diagnostic.Message,
	workspace: []syntax.Token_Index,
	result: Outline_Result,
	publish: bool,
}

@(private="package")
outline_message :: proc(state: ^Outline_State, index: int, code, message, help: string) {
	if state.publish {
		state.messages[state.result.diagnostic_count] = diagnostic.Message{
			code = code, severity = .Error, primary = state.tokens[index].span,
			message = message, help = help,
		}
	}
	state.result.diagnostic_count += 1
	state.result.has_errors = true
}

// Same as `outline_message` but at a zero-width point: several
// reference-measured placement findings point at the statement head
// instead of spanning its first token.
@(private="package")
outline_point_message :: proc(state: ^Outline_State, index: int, code, message, help: string) {
	if state.publish {
		span := state.tokens[index].span
		state.messages[state.result.diagnostic_count] = diagnostic.Message{
			code = code, severity = .Error, primary = source.Span{span.file, span.start, span.start},
			message = message, help = help,
		}
	}
	state.result.diagnostic_count += 1
	state.result.has_errors = true
}

@(private="package", require_results)
outline_node :: proc(state: ^Outline_State, kind: syntax.Kind, parent: syntax.Node_ID, start, end: int) -> syntax.Node_ID {
	id := syntax.Node_ID(state.result.node_count + 1)
	if state.publish {
		span := state.tokens[start].span
		span.end = span.start
		if end > start {
			span.end = state.tokens[end - 1].span.end
		}
		state.nodes[state.result.node_count] = syntax.Node{kind, parent, span, {syntax.Token_Index(start), syntax.Token_Index(end)}}
	}
	state.result.node_count += 1
	return id
}

@(private="package", require_results)
closing_kind :: proc "contextless" (kind: lexer.Kind) -> lexer.Kind {
	#partial switch kind {
	case .Open_Paren: return .Close_Paren
	case .Open_Bracket: return .Close_Bracket
	case .Open_Brace: return .Close_Brace
	}
	return .Invalid
}

@(private="package", require_results)
region_end_bounded :: proc(state: ^Outline_State, start, bound: int) -> int {
	depth := 0
	for i := start; i < bound; i += 1 {
		token := state.tokens[i]
		if token.kind == .Semicolon && depth == 0 {
			// A body brace or a constraint clause on the next line
			// continues the declaration: procedure signatures keep
			// their trailing `where` and bodies with the outlined
			// item instead of splitting into orphan regions.
			if token.synthetic && (state.tokens[i + 1].kind == .Open_Brace || state.tokens[i + 1].kind == .Kw_Where) {
				continue
			}
			return i
		}
		if closing_kind(token.kind) != .Invalid {
			state.workspace[depth] = syntax.Token_Index(i)
			depth += 1
		} else if token.kind == .Close_Paren || token.kind == .Close_Bracket || token.kind == .Close_Brace {
			if depth == 0 {
				outline_message(state, i, "PAR011", "This closing delimiter has no matching opening delimiter.", "Remove it or add the matching opening delimiter.")
			} else {
				depth -= 1
				opening := state.tokens[int(state.workspace[depth])]
				if closing_kind(opening.kind) != token.kind {
					outline_message(state, i, "PAR011", "This closing delimiter does not match the opening delimiter.", "Use the closing delimiter that matches the opening delimiter.")
				}
			}
		}
	}
	for index in state.workspace[:depth] {
		outline_message(state, int(index), "PAR012", "This opening delimiter has no matching closing delimiter.", "Add the matching closing delimiter.")
	}
	return bound
}

@(private="package", require_results)
region_end :: proc(state: ^Outline_State, start: int) -> int {
	return region_end_bounded(state, start, len(state.tokens) - 1)
}

@(private="package")
outline_package :: proc(state: ^Outline_State, text: string, start, end: int, first: bool) {
	id := outline_node(state, .Package_Clause, 1, start, end)
	if !first {
		outline_message(state, start, "PAR005", "A package clause must appear once, at the beginning of the file.", "Keep the package clause before the file's declarations.")
	}
	if start + 1 == end || state.tokens[start + 1].kind != .Identifier {
		message := "Syntax Error: Expected 'identifier' after package, got"
		#partial switch state.tokens[start + 1].kind {
		case .Integer: message = "Syntax Error: Expected 'identifier' after package, got 'integer'"
		case .Float: message = "Syntax Error: Expected 'identifier' after package, got 'float'"
		case .Imaginary: message = "Syntax Error: Expected 'identifier' after package, got 'imaginary'"
		case .Rune: message = "Syntax Error: Expected 'identifier' after package, got 'rune'"
		case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String: message = "Syntax Error: Expected 'identifier' after package, got 'string'"
		case .EOF: message = "Syntax Error: Expected 'identifier' after package, got 'EOF'"
		}
		outline_message(state, start + 1, "PAR003", message, "")
		return
	}
	name := state.tokens[start + 1]
	_ = outline_node(state, .Name, id, start + 1, start + 2)
	if text[int(name.span.start):int(name.span.end)] == "_" {
		outline_point_message(state, start + 1, "PAR003", "Syntax Error: Invalid package name '_'", "")
	}
	if end > start + 2 {
		message := expected_separator_message(state.tokens[start + 2].kind) if first else ""
		if message == "" {
			outline_message(state, start + 2, "PAR004", "The package name must be followed by a statement separator.", "Start declarations on the next line or add a semicolon.")
		} else {
			outline_message(state, start + 2, "PAR004", message, "Start declarations on the next line or add a semicolon.")
			if state.publish {
				state.messages[state.result.diagnostic_count - 1].primary = source.Span{name.span.file, name.span.end, name.span.end}
			}
		}
	}
}

@(private="package", require_results)
is_import_string :: proc "contextless" (kind: lexer.Kind) -> bool {
	return kind == .String || kind == .Raw_String || kind == .Multiline_String || kind == .Multiline_Raw_String
}

@(private="package")
outline_import :: proc(state: ^Outline_State, start, end: int, parent: syntax.Node_ID = 1) {
	id := outline_node(state, .Import_Declaration, parent, start, end)
	i := start
	if state.tokens[i].kind == .Kw_Using {
		outline_message(state, i, "PAR008", "An import cannot be introduced with 'using'.", "Use the import name explicitly.")
		i += 1
	}
	i += 1
	if i < end && state.tokens[i].kind == .Identifier {
		_ = outline_node(state, .Name, id, i, i + 1)
		i += 1
	}
	if i == end || !is_import_string(state.tokens[i].kind) {
		outline_message(state, i, "PAR006", "The import needs a quoted path.", "Write a quoted import path after the optional import name.")
		return
	}
	_ = outline_node(state, .Value_Region, id, i, i + 1)
	if i + 1 < end {
		outline_message(state, i + 1, "PAR007", "Unexpected tokens follow the import path.", "End the import after its path.")
	}
}

@(private="package", require_results)
declaration_colon :: proc "contextless" (tokens: []Input_Token, start, end: int) -> int {
	i := start
	if i < end && tokens[i].kind == .Kw_Using {
		i += 1
	}
	for i < end && tokens[i].kind == .Identifier {
		i += 1
		if i < end && tokens[i].kind == .Colon {
			return i
		}
		if i == end || tokens[i].kind != .Comma {
			break
		}
		i += 1
	}
	return -1
}

@(private="package")
outline_declaration :: proc(state: ^Outline_State, start, end, colon: int, parent: syntax.Node_ID = 1) {
	id := outline_node(state, .Value_Declaration, parent, start, end)
	for i in start..<colon {
		if state.tokens[i].kind == .Identifier {
			_ = outline_node(state, .Name, id, i, i + 1)
		}
	}
	type_start := colon + 1
	separator := end
	depth := 0
	for i in type_start..<end {
		kind := state.tokens[i].kind
		if depth == 0 && (kind == .Colon || kind == .Assign) {
			separator = i
			break
		}
		if closing_kind(kind) != .Invalid {
			depth += 1
		} else if (kind == .Close_Paren || kind == .Close_Bracket || kind == .Close_Brace) && depth > 0 {
			depth -= 1
		}
	}
	if separator > type_start {
		_ = outline_node(state, .Type_Region, id, type_start, separator)
	}
	if separator < end {
		if separator + 1 == end {
			outline_point_message(state, end, "PAR010", "Syntax Error: Expected an operand", "")
		} else {
			_ = outline_node(state, .Value_Region, id, separator + 1, end)
		}
	} else if type_start == end {
		outline_point_message(state, end, "PAR009", "Syntax Error: Missing variable type or initialization", "")
	}
}

@(private="package", require_results)
outline_process :: proc(snapshot: source.Snapshot, tokens: []Input_Token, workspace: []syntax.Token_Index, upstream_has_errors: bool, nodes: []syntax.Node, messages: []diagnostic.Message, publish: bool) -> (Outline_Result, Outline_Error) {
	validation := syntax.validate_tokens(snapshot, tokens)
	if validation == .Invalid_Source {
		return {}, .Invalid_Source
	} else if validation != .None {
		return {}, .Invalid_Stream
	}
	if len(tokens) > (max(int) - 1) / 4 || u64(len(tokens)) > (u64(max(u32)) - 1) / 4 {
		return {}, .Too_Large
	}
	if len(workspace) < len(tokens) {
		return {}, .Insufficient_Workspace
	}
	view, _ := source.view(snapshot)
	state := Outline_State{tokens = tokens, nodes = nodes, messages = messages, workspace = workspace, publish = publish}
	state.result.has_errors = upstream_has_errors
	state.result.node_count = 1
	if publish {
		nodes[0] = syntax.Node{kind = .File, span = {view.file, 0, u64(len(view.text))}, tokens = {0, syntax.Token_Index(len(tokens))}}
	}
	i := 0
	for tokens[i].kind == .File_Tag {i += 1}
	first_package := tokens[i].kind == .Kw_Package
	if !first_package {
		message := "Syntax Error: Expected a package declaration at the beginning of the file"
		for token in tokens[i:] {
			if token.kind == .Kw_Package {
				message = "Syntax Error: Expected only comments or lines starting with '#+' before the package declaration"
				break
			}
		}
		outline_point_message(&state, i, "PAR002", message, "")
		for token in tokens {state.result.has_errors = state.result.has_errors || token.kind == .Invalid}
		return state.result, .None
	}
	for j in 0..<i {_ = outline_node(&state, .File_Tag, 1, j, j + 1)}
	for tokens[i].kind != .EOF {
		kind := tokens[i].kind
		if kind == .Semicolon {
			i += 1
			continue
		}
		if kind == .File_Tag {
			// The leading loop already kept every tag before the package
			// clause. Any tag here or inside a branch follows it, which the
			// reference rejects with file scope.
			outline_point_message(&state, i, "PAR141", "Syntax Error: Lines starting with #+ (file tags) are only allowed before the package line.", "")
			_ = outline_node(&state, .File_Tag, 1, i, i + 1)
			i += 1
			continue
		}
		if kind == .At {
			i = outline_attributed(&state, i)
			first_package = false
			continue
		}
		if kind == .Kw_When {
			i = outline_file_when(&state, view.text, i)
			first_package = false
			continue
		}
		end := region_end(&state, i)
		if kind == .Kw_Package {
			outline_package(&state, view.text, i, end, first_package)
		} else {
			outline_file_item(&state, view.text, i, end, 1, false)
		}
		first_package = false
		i = end
	}
	for token in tokens {
		state.result.has_errors = state.result.has_errors || token.kind == .Invalid
	}
	return state.result, .None
}

@(require_results)
measure_outline :: proc(snapshot: source.Snapshot, tokens: []Input_Token, workspace: []syntax.Token_Index, upstream_has_errors: bool) -> (Outline_Result, Outline_Error) {
	return outline_process(snapshot, tokens, workspace, upstream_has_errors, nil, nil, false)
}

@(require_results)
outline :: proc(snapshot: source.Snapshot, tokens: []Input_Token, workspace: []syntax.Token_Index, upstream_has_errors: bool, nodes: []syntax.Node, messages: []diagnostic.Message) -> (Outline_Result, Outline_Error) {
	required, error := measure_outline(snapshot, tokens, workspace, upstream_has_errors)
	if error != .None {
		return required, error
	}
	if len(nodes) < required.node_count || len(messages) < required.diagnostic_count {
		return required, .Insufficient_Buffers
	}
	return outline_process(snapshot, tokens, workspace, upstream_has_errors, nodes, messages, true)
}
