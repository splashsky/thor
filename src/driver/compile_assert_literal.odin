package driver

import "core:mem"

import "../semantic"
import "../syntax"

@(private="package")
check_compile_assert_literal :: proc(state: ^Check_State, call: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	walker := state.or_walker
	if walker == nil || walker.assertion_name == "" || state.generic_record != nil {return {ok = false}}
	nodes := state.active
	kids: [2]syntax.Node_ID
	if check_children(nodes, id, kids[:]) != 2 {return {ok = false}}
	callee, callee_ok := check_at(nodes, kids[0])
	if !callee_ok || callee.kind != .Basic_Directive {return {ok = false}}
	directive: [2]syntax.Node_ID
	if check_children(nodes, kids[0], directive[:]) != 2 {return {ok = false}}
	name, name_ok := check_at(nodes, directive[1])
	if !name_ok || name.kind != .Name {return {ok = false}}
	text, text_ok := check_node_text(state, name)
	if !text_ok || text != "assert" {return {ok = false}}
	list, list_ok := check_at(nodes, kids[1])
	if !list_ok || list.kind != .Argument_List {return {ok = false}}
	args: [2]syntax.Node_ID
	arg_count := check_children(nodes, kids[1], args[:])
	if arg_count < 0 || arg_count > 2 {return {ok = false}}
	named_only := arg_count > 0
	for i in 0..<arg_count {
		arg, arg_ok := check_at(nodes, args[i])
		if !arg_ok {return {ok = false}}
		if arg.kind != .Named_Argument {named_only = false}
	}
	if arg_count == 0 || named_only {
		call_text, call_ok := check_node_text(state, call)
		if !call_ok {return {ok = false}}
		for i in 0..<len(call_text) {
			if call_text[i] < 0x20 || call_text[i] > 0x7e {return {ok = false}}
		}
		if arg_count == 0 {
			if !check_report(state, call.span, "SEM038", "'#assert' expects either 1 or 2 arguments, got 0") {return {ok = false}}
		} else {
			found, err := semantic.check_builtin_field_call(call.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, found, err) {return {ok = false}}
		}
		walker.reported = true
		return {spelling = call_text, poisoned = true, ok = true}
	}
	argument, argument_ok := check_at(nodes, args[0])
	if !argument_ok || (argument.kind != .Identifier_Expression && argument.kind != .Literal_Expression) {return {ok = false}}
	condition, condition_ok := check_node_text(state, argument)
	if !condition_ok {return {ok = false}}
	if argument.kind == .Literal_Expression || condition == "nil" {
		if arg_count == 2 {
			second, second_ok := check_at(nodes, args[1])
			if !second_ok || second.kind == .Named_Argument {return {ok = false}}
		}
		call_text, call_ok := check_node_text(state, call)
		if !call_ok {return {ok = false}}
		for i in 0..<len(call_text) {
			if call_text[i] < 0x20 || call_text[i] > 0x7e {return {ok = false}}
		}
		value := check_eval(state, args[0], scratch)
		if !value.ok || state.error != .None {return {ok = false}}
		message, message_ok := check_pool_compose(state, "'", condition, "' is not a constant boolean")
		if !message_ok {state.error = .Capacity; return {ok = false}}
		if !check_report(state, call.span, "SEM038", message) {return {ok = false}}
		walker.reported = true
		return {spelling = call_text, poisoned = true, ok = true}
	}
	if condition != "true" && condition != "false" {return {ok = false}}
	message_text := ""
	if arg_count == 2 {
		message, message_ok := check_at(nodes, args[1])
		if !message_ok || message.kind != .Literal_Expression || int(message.tokens.start) >= len(state.tokens) {return {ok = false}}
		kind := state.tokens[int(message.tokens.start)].kind
		if kind != .String && kind != .Raw_String {return {ok = false}}
		message_text, message_ok = check_node_text(state, message)
		if !message_ok {return {ok = false}}
		for i in 0..<len(message_text) {
			if message_text[i] < 0x20 || message_text[i] > 0x7e {return {ok = false}}
		}
		checked := check_eval(state, args[1], scratch)
		if !checked.ok || state.error != .None {return {ok = false}}
	}
	value := check_eval(state, args[0], scratch)
	if !value.ok || state.error != .None {return {ok = false}}
	call_text, call_ok := check_node_text(state, call)
	if !call_ok {return {ok = false}}
	value.spelling = call_text
	if condition == "false" {
		message := "Compile time assertion: false"
		if arg_count == 2 {
			composed, message_ok := check_pool_compose(state, "Compile time assertion: false (", message_text, ")")
			if !message_ok {state.error = .Capacity; return {ok = false}}
			message = composed
		}
		note, note_ok := check_pool_compose(state, "\tCalled within '", walker.assertion_name, "' :: proc()")
		if !note_ok {state.error = .Capacity; return {ok = false}}
		if !check_report_notes(state, call.span, "SEM038", message, note, "") {return {ok = false}}
		walker.reported = true
	}
	return value
}

@(private="package")
check_unreachable_assert_literal :: proc(walker: ^Body_Walker, nodes: []syntax.Node, id: syntax.Node_ID) {
	statement, ok := check_at(nodes, id)
	if !ok || statement.kind != .Expression_Statement {return}
	kids: [3]syntax.Node_ID
	if check_children(nodes, id, kids[:]) != 1 {return}
	current := kids[0]
	for _ in 0..<64 {
		node, node_ok := check_at(nodes, current)
		if !node_ok {return}
		if node.kind == .Call_Expression {
			_ = check_compile_assert_literal(walker.state, node, current, walker.scratch)
			return
		}
		if node.kind != .Expression_List && node.kind != .Parenthesized_Expression {return}
		count := check_children(nodes, current, kids[:])
		if count < 0 {return}
		current = 0
		for i in 0..<count {
			child, child_ok := check_at(nodes, kids[i])
			if !child_ok {return}
			if child.kind == .Operator {continue}
			if current != 0 {return}
			current = kids[i]
		}
		if current == 0 {return}
	}
}
