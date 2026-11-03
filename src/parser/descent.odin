package parser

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
	position, previous: int,
	messages: []diagnostic.Message,
	message_count: int,
	text: []u8,
	text_count: int,
	nodes: []Descent_Node,
	node_count, expression_level: int,
	fix_position, fix_count: int,
	has_fix, halted, capacity_exceeded: bool,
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
descent_message :: proc(state: ^Descent, point: source.Span, parts: []string) {
	if state.capacity_exceeded {return}
	if state.message_count >= len(state.messages) {
		state.capacity_exceeded = true
		return
	}
	size := 0
	for part in parts {
		if len(part) > len(state.text) - state.text_count - size {
			state.capacity_exceeded = true
			return
		}
		size += len(part)
	}
	start := state.text_count
	for part in parts {state.text_count += copy(state.text[state.text_count:], part)}
	state.messages[state.message_count] = diagnostic.Message{
		code = "PAR147",
		severity = .Error,
		primary = point,
		message = string(state.text[start:state.text_count]),
	}
	state.message_count += 1
}

@(private="package")
descent_advance :: proc(state: ^Descent) {
	state.previous = state.position
	if state.tokens[state.position].kind != .EOF {state.position += 1}
	for state.expression_level > 0 && state.tokens[state.position].synthetic {
		state.previous = state.position
		state.position += 1
	}
}

@(private="package")
descent_expect :: proc(state: ^Descent, expected: lexer.Kind, spelling: string) {
	token := state.tokens[state.position]
	if token.kind != expected {
		point := source.Span{token.span.file, token.span.start, token.span.start}
		parts := [?]string{"Syntax Error: Expected '", spelling, "', got '", descent_token_text(state, state.position), "'"}
		descent_message(state, point, parts[:])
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
	token := state.tokens[state.position]
	if token.kind == .Semicolon {
		descent_advance(state)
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
	point := source.Span{previous.span.file, previous.span.end, previous.span.end}
	parts := [?]string{"Syntax Error: Expected ';', got ", descent_token_text(state, state.position)}
	descent_message(state, point, parts[:])
	descent_next_statement(state)
}

@(private="package", require_results)
descent_node :: proc(state: ^Descent, kind: syntax.Kind, start, end: int, children: []int = nil) -> int {
	if state.node_count >= len(state.nodes) {
		state.capacity_exceeded = true
		return 0
	}
	state.node_count += 1
	id := state.node_count
	state.nodes[id - 1] = Descent_Node{kind = kind, start = start, end = end}
	last := 0
	for child in children {
		if child == 0 {continue}
		if last == 0 {state.nodes[id - 1].first = child} else {state.nodes[last - 1].next = child}
		last = child
	}
	return id
}

@(private="package", require_results)
descent_binary_precedence :: proc "contextless" (kind: lexer.Kind) -> int {
	#partial switch kind {
	case .Logical_Or: return 3
	case .Logical_And: return 4
	case .Equal, .Not_Equal, .Less, .Greater, .Less_Equal, .Greater_Equal: return 5
	case .Add, .Subtract, .Or, .Xor, .Kw_In, .Kw_Not_In: return 6
	case .Multiply, .Divide, .Remainder, .Modulo, .And, .And_Not, .Shift_Left, .Shift_Right: return 7
	}
	return 0
}

@(private="package", require_results)
descent_operand :: proc(state: ^Descent) -> int {
	start := state.position
	kind := state.tokens[start].kind
	if expression_unary(kind) {
		operator := descent_node(state, .Operator, start, start + 1)
		descent_advance(state)
		value := descent_expression(state, 8)
		children := [?]int{operator, value}
		return descent_node(state, .Unary_Expression, start, state.position, children[:])
	}
	if kind == .Open_Paren {
		state.expression_level += 1
		descent_advance(state)
		value := descent_expression(state, 1)
		state.expression_level -= 1
		descent_expect(state, .Close_Paren, ")")
		children := [?]int{value}
		return descent_node(state, .Parenthesized_Expression, start, state.position, children[:])
	}
	if expression_literal(kind) || kind == .Identifier || kind == .Kw_Context || kind == .Kw_Typeid {
		descent_advance(state)
		node_kind := syntax.Kind.Literal_Expression if expression_literal(kind) else syntax.Kind.Identifier_Expression
		return descent_node(state, node_kind, start, start + 1)
	}
	token := state.tokens[start]
	point := source.Span{token.span.file, token.span.start, token.span.start}
	parts := [?]string{"Syntax Error: Expected an operand"}
	descent_message(state, point, parts[:])
	descent_next_statement(state)
	return 0
}

@(private="package", require_results)
descent_expression :: proc(state: ^Descent, minimum: int) -> int {
	left := descent_operand(state)
	if left == 0 || state.halted || state.capacity_exceeded {return left}
	for {
		precedence := descent_binary_precedence(state.tokens[state.position].kind)
		if precedence < minimum || precedence == 0 {return left}
		start := state.nodes[left - 1].start
		operator := descent_node(state, .Operator, state.position, state.position + 1)
		descent_advance(state)
		right := descent_expression(state, precedence + 1)
		children := [?]int{left, operator, right}
		left = descent_node(state, .Binary_Expression, start, state.position, children[:])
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
