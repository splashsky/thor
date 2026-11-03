package parser

import "core:mem"

import "../diagnostic"
import "../lexer"
import "../source"
import "../syntax"

@(private="package")
Descent_Node :: struct {
	kind: syntax.Kind,
	start, end, first, next: int,
}

@(private="package")
Descent_Write_Frame :: struct {
	node, parent, child, output: int,
	entered: bool,
}

@(private="package")
Descent :: struct {
	snapshot: source.Snapshot,
	tokens: []Input_Token,
	raw: []lexer.Token,
	decode_text: proc(source.Snapshot, lexer.Token, []u8) -> (int, bool),
	literal_finding: Literal_Finding,
	reserved_name: Reserved_Name,
	allow_runtime: bool,
	import_finding: Import_Finding,
	import_context: rawptr,
	tag_findings: Tag_Findings,
	tag_context: rawptr,
	lexical: []diagnostic.Message,
	raw_cursor, continuation: int,
	budget: ^diagnostic.Budget,
	warnings_as_errors: bool,
	options: File_Options,
	deferred: []diagnostic.Message,
	deferred_count: int,
	position, previous: int,
	messages: []diagnostic.Message,
	message_count: int,
	notes: []string,
	note_count: int,
	text: []u8,
	text_count: int,
	nodes: []Descent_Node,
	allocator: mem.Allocator,
	node_count, expression_level, when_depth: int,
	fix_position, fix_count: int,
	has_fix, halted, fatal_token, capacity_exceeded, allow_range, stop_in, foreign_scope, allow_empty_operand: bool,
	last_published: bool,
	allocation_failed, too_large: bool,
	exhausted: File_Buffer,
}

@(private="package")
descent_publish :: proc(state: ^Descent, message: diagnostic.Message) {
	state.last_published = false
	if state.capacity_exceeded || state.fatal_token {return}
	if state.message_count >= len(state.messages) {
		state.capacity_exceeded = true
		state.exhausted = .Messages
		return
	}
	if !diagnostic.budget_accept(state.budget, message.severity) {
		state.halted = true
		return
	}
	state.messages[state.message_count] = message
	state.message_count += 1
	state.last_published = true
}

@(private="package")
descent_read_raw :: proc(state: ^Descent, end: int) {
	for state.raw_cursor <= end && state.raw_cursor < len(state.raw) && !state.capacity_exceeded && !state.halted {
		i := state.raw_cursor
		token := state.raw[i]
		if token.kind == .Backslash {
			if state.continuation < 0 {state.continuation = i}
		} else if token.kind != .Whitespace && token.kind != .Byte_Order_Mark && token.kind != .Newline && state.continuation >= 0 {
			position, _ := source.locate(state.snapshot, token.span.start)
			for j in state.continuation..<i {
				if state.raw[j].kind != .Backslash {continue}
				previous, _ := source.locate(state.snapshot, state.raw[j].span.start)
				if previous.line == position.line {
					point := source.Span{token.span.file, state.raw[j].span.end, state.raw[j].span.end}
					parts := [?]string{"Syntax Error: Expected a newline after \\"}
					descent_message(state, point, parts[:])
					if state.last_published {state.messages[state.message_count - 1].code = "PAR001"}
				}
			}
			state.continuation = -1
		}
		if token.diagnostic_start >= 0 && token.diagnostic_count >= 0 &&
		   token.diagnostic_start <= len(state.lexical) && token.diagnostic_count <= len(state.lexical) - token.diagnostic_start {
			for finding in state.lexical[token.diagnostic_start:token.diagnostic_start + token.diagnostic_count] {
				descent_publish(state, finding)
			}
		}
		state.raw_cursor += 1
		if token.kind == .Invalid && !state.halted && !state.capacity_exceeded {
			view, _ := source.view(state.snapshot)
			prefix := "Syntax Error: Failed to parse file: "
			start := state.text_count + len(prefix)
			parts := [?]string{prefix, view.name, "; invalid token found in file"}
			descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
			if state.last_published {
				for j in start..<start + len(view.name) {
					if state.text[j] == '\\' {state.text[j] = '/'}
				}
			}
			state.fatal_token, state.halted = true, true
		}
	}
}

@(private="package")
descent_literal_finding :: proc(state: ^Descent, position: int) {
	if state.literal_finding == nil || position < 0 || position >= len(state.tokens) {return}
	origin := int(state.tokens[position].origin)
	if origin < 0 || origin >= len(state.raw) {return}
	finding, found := state.literal_finding(state.snapshot, state.raw[origin], state.lexical)
	if found {descent_publish(state, finding)}
}

@(private="package", require_results)
descent_token_text :: proc(state: ^Descent, index: int) -> string {
	token := state.tokens[index]
	if token.synthetic {return "newline"}
	#partial switch token.kind {
	case .EOF: return "EOF"
	case .Identifier: return "identifier"
	case .Integer: return "integer"
	case .Float: return "float"
	case .Imaginary: return "imaginary"
	case .Rune: return "rune"
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String: return "string"
	}
	view, error := source.view(state.snapshot)
	if error != .None {return ""}
	return view.text[int(token.span.start):int(token.span.end)]
}

@(private="package")
descent_message :: proc(state: ^Descent, point: source.Span, parts: []string, severity := diagnostic.Severity.Error, deferred := false) {
	state.last_published = false
	if state.capacity_exceeded || state.fatal_token {return}
	promoted := severity == .Warning && state.warnings_as_errors
	if !deferred && state.message_count >= len(state.messages) {
		state.capacity_exceeded = true
		state.exhausted = .Messages
		return
	}
	size := 0
	for part in parts {
		part_size := len(part)
		if promoted && len(part) >= len("Syntax Warning:") && part[:len("Syntax Warning:")] == "Syntax Warning:" {
			part_size += len("Syntax Error:") - len("Syntax Warning:")
		}
		if part_size > len(state.text) - state.text_count - size {
			state.capacity_exceeded = true
			state.exhausted = .Text
			return
		}
		size += part_size
	}
	start := state.text_count
	for part in parts {
		if promoted && len(part) >= len("Syntax Warning:") && part[:len("Syntax Warning:")] == "Syntax Warning:" {
			state.text_count += copy(state.text[state.text_count:], "Syntax Error:")
			state.text_count += copy(state.text[state.text_count:], part[len("Syntax Warning:"):])
		} else {
			state.text_count += copy(state.text[state.text_count:], part)
		}
	}
	message := diagnostic.Message{
		code = "PAR149" if deferred else "PAR147",
		severity = .Error if promoted else severity,
		primary = point,
		message = string(state.text[start:state.text_count]),
	}
	if deferred && state.deferred != nil {
		if state.deferred_count >= len(state.deferred) {state.too_large = true; return}
		state.deferred[state.deferred_count] = message
		state.deferred_count += 1
	} else {
		descent_publish(state, message)
	}
}

@(private="package")
descent_token_end_message :: proc(state: ^Descent, token: Input_Token, parts: []string) {
	descent_message(state, token.span, parts)
	if state.last_published {state.messages[state.message_count - 1].code = "PAR150"}
}

@(private="package")
descent_note :: proc(state: ^Descent, parts: []string) {
	if state.capacity_exceeded || !state.last_published {return}
	if state.note_count >= len(state.notes) {
		state.capacity_exceeded = true
		state.exhausted = .Notes
		return
	}
	size := 0
	for part in parts {
		if len(part) > len(state.text) - state.text_count - size {
			state.capacity_exceeded = true
			state.exhausted = .Text
			return
		}
		size += len(part)
	}
	start := state.text_count
	for part in parts {state.text_count += copy(state.text[state.text_count:], part)}
	state.notes[state.note_count] = string(state.text[start:state.text_count])
	first := state.note_count - len(state.messages[state.message_count - 1].notes)
	state.messages[state.message_count - 1].notes = state.notes[first:state.note_count + 1]
	state.note_count += 1
}

@(private="package")
descent_advance :: proc(state: ^Descent) {
	state.previous = state.position
	if state.tokens[state.position].kind != .EOF {state.position += 1}
	if len(state.raw) > 0 {descent_read_raw(state, int(state.tokens[state.position].origin))}
	for state.expression_level > 0 && state.tokens[state.position].synthetic {
		state.previous = state.position
		state.position += 1
		if len(state.raw) > 0 {descent_read_raw(state, int(state.tokens[state.position].origin))}
	}
}

@(private="package")
descent_literal_newline :: proc(state: ^Descent, ignore_style := false) {
	if !state.tokens[state.position].synthetic {return}
	next := state.tokens[state.position + 1]
	if next.kind != .Open_Brace && next.kind != .Kw_Else && next.kind != .Kw_Where {return}
	current_location, current_error := source.locate(state.snapshot, state.tokens[state.position].span.start)
	next_location, next_error := source.locate(state.snapshot, next.span.start)
	if current_error == .None && next_error == .None && next_location.line <= current_location.line + 1 {
		if state.options.strict_style && !ignore_style && next.kind != .Kw_Where {
			descent_error(state, state.position + 1, "Syntax Error: With '-strict-style' the attached brace style (1TBS) is enforced")
		}
		descent_advance(state)
	}
}

@(private="package")
descent_expect :: proc(state: ^Descent, expected: lexer.Kind, spelling: string) {
	if state.halted || state.capacity_exceeded {return}
	token := state.tokens[state.position]
	if token.kind != expected {
		point := source.Span{token.span.file, token.span.start, token.span.start}
		parts := [?]string{"Syntax Error: Expected '", spelling, "', got '", descent_token_text(state, state.position), "'"}
		descent_message(state, point, parts[:])
		if expected == .Identifier && lexer.classify_word(descent_token_text(state, state.position)) == token.kind {
			word := descent_token_text(state, state.position)
			if token.kind == .Kw_Context {
				note := [?]string{"\tSuggestion: '", word, "' is a keyword, would 'ctx' suffice?"}
				descent_note(state, note[:])
			} else if token.kind == .Kw_Package {
				note := [?]string{"\tSuggestion: '", word, "' is a keyword, would 'pkg' suffice?"}
				descent_note(state, note[:])
			} else {
				note := [?]string{"\tNote: '", word, "' is a keyword"}
				descent_note(state, note[:])
			}
		}
		if token.kind == .EOF {
			state.halted = true
			return
		}
	}
	descent_advance(state)
}

@(private="package", require_results)
descent_recovery_starter :: proc "contextless" (kind: lexer.Kind) -> bool {
	#partial switch kind {
	case .Kw_Package, .Kw_Foreign, .Kw_Import, .Kw_If, .Kw_For, .Kw_When,
	     .Kw_Return, .Kw_Switch, .Kw_Defer, .Kw_Using, .Kw_Break,
	     .Kw_Continue, .Kw_Fallthrough, .Hash:
		return true
	}
	return false
}

@(private="package")
descent_next_statement :: proc(state: ^Descent) {
	for {
		kind := state.tokens[state.position].kind
		if kind == .EOF || kind == .Semicolon {return}
		if descent_recovery_starter(kind) {
			if !state.has_fix || state.position > state.fix_position {
				state.has_fix = true
				state.fix_position, state.fix_count = state.position, 0
				return
			}
			if state.position == state.fix_position && state.fix_count < 6 {
				state.fix_count += 1
				return
			}
		}
		descent_advance(state)
	}
}

@(private="package")
descent_separator :: proc(state: ^Descent) {
	if state.halted || state.capacity_exceeded {return}
	token := state.tokens[state.position]
	if token.kind == .Semicolon {
		descent_advance(state)
		if !token.synthetic && (state.options.strict_style || state.options.vet_semicolon) {
			before, before_error := source.locate(state.snapshot, token.span.start)
			current := state.tokens[state.position]
			after, after_error := source.locate(state.snapshot, current.span.start)
			if before_error == .None && after_error == .None &&
			   (after.line > before.line || after.line == before.line &&
			    (current.kind == .Close_Brace || current.kind == .Close_Paren || current.kind == .EOF)) {
				point := source.Span{token.span.file, token.span.start, token.span.start}
				descent_message(state, point, []string{"Syntax Error: Found unneeded semicolon"})
			}
		}
		return
	}
	if token.kind == .EOF {return}
	previous := state.tokens[state.previous]
	before, before_error := source.locate(state.snapshot, previous.span.start)
	current, current_error := source.locate(state.snapshot, token.span.start)
	if before_error != .None || current_error != .None {return}
	if token.kind == .Close_Brace || token.kind == .Close_Paren {
		if before.line == current.line {return}
	}
	if previous.kind == .Semicolon || before.line != current.line {return}
	parts := [?]string{"Syntax Error: Expected ';', got ", descent_token_text(state, state.position)}
	descent_token_end_message(state, previous, parts[:])
	descent_next_statement(state)
}

@(private="package", require_results)
descent_node :: proc(state: ^Descent, kind: syntax.Kind, start, end: int, children: []int = nil) -> int {
	if state.node_count >= len(state.nodes) {
		if state.allocator.procedure == nil {
			state.capacity_exceeded = true
			return 0
		}
		if u64(state.node_count) >= u64(max(u32)) || len(state.nodes) > max(int) / 2 {
			state.too_large = true
			state.capacity_exceeded = true
			return 0
		}
		size := min(max(64, len(state.nodes) * 2), int(max(u32)))
		if size > max(int) / size_of(Descent_Node) {
			state.too_large = true
			state.capacity_exceeded = true
			return 0
		}
		grown, error := make([]Descent_Node, size, state.allocator)
		if error != nil || len(grown) != size {
			state.allocation_failed = true
			state.capacity_exceeded = true
			return 0
		}
		copy(grown, state.nodes)
		delete(state.nodes, state.allocator)
		state.nodes = grown
	}
	state.node_count += 1
	id := state.node_count
	state.nodes[id - 1] = Descent_Node{kind = kind, start = start, end = end}
	last := 0
	for child in children {
		if child == 0 {continue}
		if last == 0 {state.nodes[id - 1].first = child} else {state.nodes[last - 1].next = child}
		state.nodes[child - 1].next = 0
		last = child
	}
	return id
}

@(private="package")
descent_append :: proc(state: ^Descent, first, last: ^int, child: int) {
	if child == 0 {return}
	if first^ == 0 {first^ = child} else {state.nodes[last^ - 1].next = child}
	state.nodes[child - 1].next = 0
	last^ = child
}

@(private="package", require_results)
descent_list :: proc(state: ^Descent, kind: syntax.Kind, start, end, first: int) -> int {
	node := descent_node(state, kind, start, end)
	if node != 0 {state.nodes[node - 1].first = first}
	return node
}

@(private="package", require_results)
descent_expression_end :: proc(state: ^Descent, id: int) -> u64 {
	node := state.nodes[id - 1]
	selected := 0
	#partial switch node.kind {
	case .Procedure_Type:
		for child := node.first; child != 0; child = state.nodes[child - 1].next {
			kind := state.nodes[child - 1].kind
			if kind == .Parameter_List || kind == .Result_List {selected = child}
		}
	case .Parameter_List, .Result_List, .Name_List, .Parameter_Declaration:
		for child := node.first; child != 0; child = state.nodes[child - 1].next {
			kind := state.nodes[child - 1].kind
			if kind != .Operator && kind != .Parameter_Prefix_List {selected = child}
		}
	case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Array_Type, .Dynamic_Array_Type,
	     .Fixed_Dynamic_Array_Type, .Map_Type, .Matrix_Type, .Distinct_Type, .Variadic_Type,
	     .Typeid_Specialization, .Polymorphic_Type, .Helper_Type, .Type_Directive:
		for child := node.first; child != 0; child = state.nodes[child - 1].next {
			if state.nodes[child - 1].kind != .Operator {selected = child}
		}
	case .Call_Policy_Expression:
		return descent_expression_span(state, id).end
	case .Invalid:
		return state.tokens[node.end].span.end
	case:
		if node.end > node.start {return state.tokens[node.end - 1].span.end}
		return state.tokens[node.start].span.end
	}
	if selected != 0 {return descent_expression_end(state, selected)}
	return state.tokens[node.start].span.end
}

@(private="package", require_results)
descent_expression_span :: proc(state: ^Descent, id: int) -> source.Span {
	node := state.nodes[id - 1]
	start := node.start
	if node.kind == .Call_Policy_Expression && node.first != 0 {
		name := state.nodes[node.first - 1].next
		if name != 0 {
			start = state.nodes[name - 1].start
			value := state.nodes[name - 1].next
			target := value
			for target != 0 {
				kind := state.nodes[target - 1].kind
				if kind == .Parenthesized_Expression || kind == .Or_Return_Expression || kind == .Or_Branch_Expression {
					target = state.nodes[target - 1].first
				} else {break}
			}
			if target != 0 && (state.nodes[target - 1].kind == .Call_Expression || state.nodes[target - 1].kind == .Procedure_Expression) {
				return descent_expression_span(state, value)
			}
			span := state.tokens[start].span
			end := state.tokens[node.end]
			span.end = max(span.start, end.span.end)
			if end.synthetic {
				view, _ := source.view(state.snapshot)
				if span.end < u64(len(view.text)) && view.text[int(span.end)] == '\n' {span.end += 1}
			}
			return span
		}
	}
	span := state.tokens[start].span
	span.end = max(span.start, descent_expression_end(state, id))
	return span
}

@(private="package")
descent_error :: proc(state: ^Descent, index: int, text: string) {
	token := state.tokens[index]
	point := source.Span{token.span.file, token.span.start, token.span.start}
	parts := [?]string{text}
	descent_message(state, point, parts[:])
}

@(private="package", require_results)
descent_list_separator :: proc(state: ^Descent) -> bool {
	token := state.tokens[state.position]
	if token.kind == .Comma {
		descent_advance(state)
		return true
	}
	if token.kind != .Semicolon {return false}
	if state.options.strict_style || state.options.vet_style || !token.synthetic ||
	   (state.tokens[state.position + 1].kind != .Close_Paren && state.tokens[state.position + 1].kind != .Close_Brace) {
		previous := state.tokens[state.previous]
		parts := [?]string{"Syntax Error: Expected a comma, got a ", descent_token_text(state, state.position)}
		descent_token_end_message(state, previous, parts[:])
	}
	descent_advance(state)
	return true
}

@(private="package")
descent_enforce_tabs :: proc(state: ^Descent) {
	if !state.options.vet_tabs {return}
	current := state.tokens[state.position]
	previous := state.tokens[state.previous]
	before, before_error := source.locate(state.snapshot, previous.span.start)
	after, after_error := source.locate(state.snapshot, current.span.start)
	view, view_error := source.view(state.snapshot)
	if before_error != .None || after_error != .None || view_error != .None || before.line >= after.line {return}
	start := int(current.span.start)
	for start > int(previous.span.start) && view.text[start - 1] != '\n' {start -= 1}
	for c in view.text[start:int(current.span.start)] {
		if c == '/' {break}
		if c == ' ' {
			descent_error(state, state.position, "Syntax Error: With '-vet-tabs', tabs must be used for indentation")
			break
		}
	}
}

@(private="package", require_results)
descent_call :: proc(state: ^Descent, callee: int) -> int {
	start := state.nodes[callee - 1].start
	list_start := state.position
	level := state.expression_level
	state.expression_level = 0
	descent_expect(state, .Open_Paren, "(")
	first, last := 0, 0
	seen_spread := false
	for state.tokens[state.position].kind != .Close_Paren && state.tokens[state.position].kind != .EOF && !state.halted && !state.capacity_exceeded {
		before := state.position
		kind := state.tokens[before].kind
		if kind == .Comma {descent_error(state, before, "Syntax Error: Expected an expression not ,")}
		if kind == .Assign {descent_error(state, before, "Syntax Error: Expected an expression not =")}
		spread := 0
		if kind == .Range {
			spread = descent_node(state, .Operator, before, before + 1)
			descent_advance(state)
		}
		value := descent_expression(state, 1)
		if state.tokens[state.position].kind != .Assign && seen_spread && value != 0 {
			node := state.nodes[value - 1]
			span := state.tokens[node.start].span
			if node.end > node.start {span.end = state.tokens[node.end - 1].span.end}
			parts := [?]string{"Syntax Error: Positional arguments are not allowed after '..'"}
			descent_message(state, span, parts[:])
		}
		if spread != 0 && state.tokens[state.position].kind == .Assign {
			descent_error(state, before, "Syntax Error: '..' must be applied to value rather than the field name")
		}
		if spread != 0 {
			children := [?]int{spread, value}
			value = descent_node(state, .Spread_Argument, before, state.position, children[:])
		}
		if state.tokens[state.position].kind == .Assign {
			operator := descent_node(state, .Operator, state.position, state.position + 1)
			descent_advance(state)
			right := descent_expression(state, 1)
			children := [?]int{value, operator, right}
			value = descent_node(state, .Named_Argument, before, state.position, children[:])
		}
		descent_append(state, &first, &last, value)
		if spread != 0 {seen_spread = true}
		if !descent_list_separator(state) {break}
		if state.position == before {
			descent_advance(state)
		}
	}
	state.expression_level = level
	descent_expect(state, .Close_Paren, ")")
	list := descent_list(state, .Argument_List, list_start, state.position, first)
	children := [?]int{callee, list}
	return descent_node(state, .Call_Expression, start, state.position, children[:])
}

@(private="package", require_results)
descent_subscript :: proc(state: ^Descent, base: int) -> int {
	start := state.nodes[base - 1].start
	subscript_start := state.position
	allow_range := state.allow_range
	state.allow_range = false
	defer state.allow_range = allow_range
	state.expression_level += 1
	descent_advance(state)
	lower, operator, upper := 0, 0, 0
	kind := state.tokens[state.position].kind
	if kind == .Close_Bracket {
		descent_error(state, state.position, "Syntax Error: Expected an operand, got ]")
	} else if kind != .Colon && kind != .Range && kind != .Range_Half && kind != .Range_Full && kind != .EOF {
		lower = descent_expression(state, 1)
	}
	kind = state.tokens[state.position].kind
	node_kind := syntax.Kind.Index_Expression
	if kind == .Colon || kind == .Comma || kind == .Range || kind == .Range_Half || kind == .Range_Full {
		if kind == .Range || kind == .Range_Half || kind == .Range_Full {
			descent_error(state, state.position, "Syntax Error: Expected a colon, not a range")
		}
		node_kind = .Matrix_Index_Expression if kind == .Comma else .Slice_Expression
		operator = descent_node(state, .Operator, state.position, state.position + 1)
		descent_advance(state)
		if state.tokens[state.position].kind != .Close_Bracket && state.tokens[state.position].kind != .EOF {
			upper = descent_expression(state, 1)
		}
	}
	state.expression_level -= 1
	descent_expect(state, .Close_Bracket, "]")
	if node_kind == .Matrix_Index_Expression && (lower == 0 || upper == 0) {
		descent_error(state, subscript_start, "Syntax Error: Matrix index expressions require both row and column indices")
	}
	sub_children := [?]int{lower, operator, upper}
	sub := descent_node(state, .Subscript, subscript_start, state.position, sub_children[:])
	children := [?]int{base, sub}
	return descent_node(state, node_kind, start, state.position, children[:])
}

@(private="package", require_results)
descent_postfix :: proc(state: ^Descent, initial: int, lhs := false) -> int {
	left := initial
	is_lhs := lhs
	for left != 0 && !state.halted && !state.capacity_exceeded {
		start := state.nodes[left - 1].start
		kind := state.tokens[state.position].kind
		#partial switch kind {
		case .Open_Paren:
			left = descent_call(state, left)
		case .Open_Bracket:
			left = descent_subscript(state, left)
		case .Open_Brace:
			if is_lhs || state.expression_level < 0 || !descent_literal_type(state, left) {return left}
			left = descent_composite(state, left)
		case .Dot, .Arrow:
			operator := descent_node(state, .Operator, state.position, state.position + 1)
			descent_advance(state)
			if kind == .Dot && state.tokens[state.position].kind == .Question {
				question := descent_node(state, .Operator, state.position, state.position + 1)
				descent_advance(state)
				children := [?]int{left, operator, question}
				left = descent_node(state, .Type_Assertion_Expression, start, state.position, children[:])
			} else if kind == .Dot && state.tokens[state.position].kind == .Open_Paren {
				type_start := state.position
				descent_advance(state)
				value := descent_type(state)
				descent_expect(state, .Close_Paren, ")")
				type_children := [?]int{value}
				type_node := descent_node(state, .Type_Argument, type_start, state.position, type_children[:])
				children := [?]int{left, operator, type_node}
				left = descent_node(state, .Type_Assertion_Expression, start, state.position, children[:])
			} else if kind == .Arrow {
				name := descent_node(state, .Name, state.position, state.position + 1)
				descent_expect(state, .Identifier, "identifier")
				children := [?]int{left, operator, name}
				left = descent_node(state, .Selector_Expression, start, state.position, children[:])
			} else if state.tokens[state.position].kind != .Identifier {
				descent_error(state, state.position, "Syntax Error: Expected a selector")
				descent_advance(state)
				children := [?]int{left, operator}
				left = descent_node(state, .Invalid, start, state.position, children[:])
			} else {
				name := descent_node(state, .Name, state.position, state.position + 1)
				descent_advance(state)
				children := [?]int{left, operator, name}
				left = descent_node(state, .Selector_Expression, start, state.position, children[:])
			}
		case .Pointer, .Kw_Or_Return, .Kw_Or_Break, .Kw_Or_Continue:
			operator := descent_node(state, .Operator, state.position, state.position + 1)
			descent_advance(state)
			label := 0
			if (kind == .Kw_Or_Break || kind == .Kw_Or_Continue) && state.tokens[state.position].kind == .Identifier {
				label = descent_node(state, .Name, state.position, state.position + 1)
				descent_advance(state)
			}
			node_kind := syntax.Kind.Dereference_Expression
			if kind == .Kw_Or_Return {node_kind = .Or_Return_Expression}
			if kind == .Kw_Or_Break || kind == .Kw_Or_Continue {node_kind = .Or_Branch_Expression}
			children := [?]int{left, operator, label}
			left = descent_node(state, node_kind, start, state.position, children[:])
		case:
			return left
		}
		is_lhs = false
	}
	return left
}

@(private="package", require_results)
descent_binary_precedence :: proc "contextless" (kind: lexer.Kind, allow_range: bool) -> int {
	#partial switch kind {
	case .Question, .Kw_If, .Kw_When, .Kw_Or_Else: return 1
	case .Range, .Range_Half, .Range_Full: return 2 if allow_range else 0
	case .Logical_Or: return 3
	case .Logical_And: return 4
	case .Equal, .Not_Equal, .Less, .Greater, .Less_Equal, .Greater_Equal: return 5
	case .Add, .Subtract, .Or, .Xor, .Kw_In, .Kw_Not_In: return 6
	case .Multiply, .Divide, .Remainder, .Modulo, .And, .And_Not, .Shift_Left, .Shift_Right: return 7
	}
	return 0
}

@(private="package", require_results)
descent_operand :: proc(state: ^Descent, lhs := false) -> int {
	start := state.position
	kind := state.tokens[start].kind
	if kind == .Increment || kind == .Decrement {
		operator := descent_node(state, .Operator, start, start + 1)
		token := state.tokens[start]
		parts := [?]string{"Syntax Error: Unary '", descent_token_text(state, start), "' operator is not supported"}
		descent_message(state, {token.span.file, token.span.start, token.span.start}, parts[:])
		descent_advance(state)
		value := descent_expression(state, 8, lhs)
		children := [?]int{operator, value}
		return descent_node(state, .Unary_Expression, start, state.position, children[:])
	}
	if expression_unary(kind) {
		operator := descent_node(state, .Operator, start, start + 1)
		descent_advance(state)
		if kind == .Not && state.tokens[state.position].synthetic {descent_advance(state)}
		value := descent_expression(state, 8, lhs)
		children := [?]int{operator, value}
		return descent_node(state, .Unary_Expression, start, state.position, children[:])
	}
	if kind == .Open_Paren {
		level := state.expression_level
		state.expression_level = max(level, 0) + 1
		descent_advance(state)
		value := descent_expression(state, 1)
		state.expression_level = level
		descent_expect(state, .Close_Paren, ")")
		children := [?]int{value}
		group := descent_node(state, .Parenthesized_Expression, start, state.position, children[:])
		return descent_postfix(state, group, lhs)
	}
	if expression_literal(kind) || kind == .Identifier || kind == .Kw_Context || kind == .Kw_Typeid {
		descent_advance(state)
		if expression_literal(kind) {descent_literal_finding(state, start)}
		node_kind := syntax.Kind.Literal_Expression if expression_literal(kind) else syntax.Kind.Identifier_Expression
		leaf := descent_node(state, node_kind, start, start + 1)
		return descent_postfix(state, leaf, lhs)
	}
	if kind == .Kw_Proc {return descent_postfix(state, descent_procedure(state), lhs)}
	if kind == .Kw_Asm {return descent_postfix(state, descent_asm(state), lhs)}
	if kind == .Kw_Cast || kind == .Kw_Transmute {return descent_cast(state, lhs)}
	if kind == .Dollar {return descent_postfix(state, descent_polymorphic(state), lhs)}
	if kind == .Hash {return descent_postfix(state, descent_directive_expression(state), lhs)}
	if kind == .Open_Brace && !lhs {return descent_postfix(state, descent_composite(state, 0), lhs)}
	if kind == .Kw_Struct || kind == .Kw_Union || kind == .Kw_Enum || kind == .Kw_Bit_Field {
		return descent_postfix(state, descent_aggregate(state), lhs)
	}
	if kind == .Pointer || kind == .Open_Bracket || kind == .Kw_Map || kind == .Kw_Matrix || kind == .Kw_Bit_Set || kind == .Kw_Distinct {
		return descent_postfix(state, descent_type_constructor(state), lhs)
	}
	if kind == .Dot {
		operator := descent_node(state, .Operator, start, start + 1)
		descent_advance(state)
		name := descent_node(state, .Name, state.position, state.position + 1)
		descent_expect(state, .Identifier, "identifier")
		children := [?]int{operator, name}
		selection := descent_node(state, .Implicit_Selector_Expression, start, state.position, children[:])
		return selection
	}
	if state.allow_empty_operand {return 0}
	token := state.tokens[start]
	point := source.Span{token.span.file, token.span.start, token.span.start}
	parts := [?]string{"Syntax Error: Expected an operand"}
	descent_message(state, point, parts[:])
	descent_next_statement(state)
	bad := descent_node(state, .Invalid, start, state.position)
	return descent_postfix(state, bad, lhs)
}

@(private="package", require_results)
descent_expression :: proc(state: ^Descent, minimum: int, lhs := false) -> int {
	if state.halted || state.capacity_exceeded {return 0}
	is_lhs := lhs
	left := descent_operand(state, is_lhs)
	if left == 0 || state.halted || state.capacity_exceeded {return left}
	for {
		kind := state.tokens[state.position].kind
		if state.stop_in && state.expression_level < 0 && (kind == .Kw_In || kind == .Kw_Not_In) {return left}
		precedence := descent_binary_precedence(kind, state.allow_range)
		if precedence < minimum || precedence == 0 {return left}
		if kind == .Kw_If || kind == .Kw_When {
			before, before_error := source.locate(state.snapshot, state.tokens[state.previous].span.start)
			current, current_error := source.locate(state.snapshot, state.tokens[state.position].span.start)
			if before_error == .None && current_error == .None && before.line < current.line && state.expression_level <= 0 {return left}
		}
		start := state.nodes[left - 1].start
		operator := descent_node(state, .Operator, state.position, state.position + 1)
		if kind == .Range {
			descent_error(state, state.position, "Syntax Error: '..' for ranges are not allowed, did you mean '..<' or '..='?")
		}
		descent_advance(state)
		if kind == .Question || kind == .Kw_If || kind == .Kw_When {
			middle := descent_expression(state, 1, is_lhs)
			separator := 0
			expected := lexer.Kind.Colon if kind == .Question else lexer.Kind.Kw_Else
			if state.tokens[state.position].kind == expected {separator = descent_node(state, .Operator, state.position, state.position + 1)}
			if kind == .Question {descent_expect(state, .Colon, ":")} else {descent_expect(state, .Kw_Else, "else")}
			right := descent_expression(state, 1, is_lhs)
			children := [?]int{left, operator, middle, separator, right}
			left = descent_node(state, .Conditional_Expression, start, state.position, children[:])
		} else {
			right := descent_expression(state, precedence + 1)
			children := [?]int{left, operator, right}
			node_kind := syntax.Kind.Binary_Expression
			if kind == .Kw_Or_Else {node_kind = .Or_Else_Expression}
			if kind == .Range || kind == .Range_Half || kind == .Range_Full {node_kind = .Range_Expression}
			left = descent_node(state, node_kind, start, state.position, children[:])
		}
		is_lhs = false
		if state.halted || state.capacity_exceeded {return left}
	}
}

@(private="package", require_results)
descent_write_nodes :: proc(state: ^Descent, root: int, output: []syntax.Node, stack: []Descent_Write_Frame) -> (int, bool) {
	if root == 0 || len(stack) == 0 {return 0, false}
	view, error := source.view(state.snapshot)
	if error != .None {return 0, false}
	stack[0] = {node = root}
	depth, count := 1, 0
	for depth > 0 {
		frame := &stack[depth - 1]
		node := state.nodes[frame.node - 1]
		if !frame.entered {
			if count == len(output) {return 0, false}
			span := state.tokens[node.start].span
			span.end = span.start
			if node.end > node.start {span.end = state.tokens[node.end - 1].span.end}
			if node.kind == .File {span = {view.file, 0, u64(len(view.text))}}
			output[count] = {node.kind, syntax.Node_ID(frame.parent), span, {syntax.Token_Index(node.start), syntax.Token_Index(node.end)}}
			count += 1
			frame.output = count
			frame.child = node.first
			frame.entered = true
		}
		if frame.child == 0 {
			depth -= 1
			continue
		}
		if depth == len(stack) {return 0, false}
		child := frame.child
		frame.child = state.nodes[child - 1].next
		stack[depth] = {node = child, parent = frame.output}
		depth += 1
	}
	return count, true
}
