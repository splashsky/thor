package parser

import "../source"
import "../lexer"

@(private="package", require_results)
basic_directive_name :: proc "contextless" (data: ^Expression_Data, snapshot: source.Snapshot) -> string {
	if expression_peek(data) != .Hash || data.position + 1 >= data.end || data.tokens[data.position + 1].kind != .Identifier {return ""}
	view, _ := source.view(snapshot)
	span := data.tokens[data.position + 1].span
	return view.text[int(span.start):int(span.end)]
}

@(private="package", require_results)
basic_directive_known :: proc "contextless" (name: string) -> bool {
	switch name {
	case "file", "directory", "line", "procedure", "location", "caller_location",
	     "caller_expression", "branch_location", "assert", "panic", "defined",
	     "config", "exists", "load", "load_hash", "load_directory", "hash": return true
	}
	return false
}

@(private="package", require_results)
directive_known_name :: proc "contextless" (name: string) -> bool {
	if name == "" {return false}
	if basic_directive_known(name) {return true}
	if checking_kind(name) != .Unknown {return true}
	if control_directive_kind(name) != .Unknown {return true}
	if call_policy_kind(name) != .Unknown {return true}
	if unroll_directive_known(name) {return true}
	if type_directive_kind(name) != .Unknown {return true}
	return false
}

@(private="package", require_results)
basic_directive_node :: proc(data: ^Expression_Data) -> int {
	start := data.position
	hash := expression_node(data, .Operator, start, start + 1)
	name := expression_node(data, .Name, start + 1, start + 2)
	data.position += 2
	children := [?]int{hash, name}
	return expression_node(data, .Basic_Directive, start, data.position, children[:])
}

@(private="package", require_results)
expression_basic_directive_operand :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	if kind != .Hash || !basic_directive_known(basic_directive_name(data, snapshot)) {return false}
	frame.left = basic_directive_node(data)
	frame.phase = .Tail
	frame.postfix = true
	return true
}

@(private="package", require_results)
expression_basic_directive_statement :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	if frame.phase == .Statement_Directive_Call {
		children := [?]int{data.returned}
		node := expression_node(data, .Expression_Statement, frame.start, data.position, children[:])
		statement_complete(data, frame, node)
		return true
	}
	if frame.phase != .Statement_Start || frame.statement.header || kind != .Hash {return false}
	name := basic_directive_name(data, snapshot)
	if name != "assert" && name != "panic" {return false}
	frame.phase = .Statement_Directive_Call
	start := data.position
	node := basic_directive_node(data)
	expression_push(data, 8, false, false)
	child := &data.frames[data.depth - 1]
	child.start, child.left, child.directive_call_only = start, node, true
	if expression_peek(data) == .Open_Paren {
		_ = expression_postfix_tail(data, child, .Open_Paren)
	} else {
		expression_message(data, "PAR121", "This directive statement needs a parenthesized argument list.", "Write '(' immediately after the directive name, then its arguments and ')'.")
		expression_finish(data, node)
	}
	return true
}
