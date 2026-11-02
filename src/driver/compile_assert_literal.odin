package driver

import "core:mem"

import "../semantic"
import "../syntax"

@(private="package")
check_compile_assert_literal :: proc(state: ^Check_State, call: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	walker := state.or_walker
	if walker == nil {return {ok = false}}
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
	args: [BODY_KIDS]syntax.Node_ID
	arg_count := check_children(nodes, kids[1], args[:])
	if arg_count < 0 {return {ok = false}}
	named_only := arg_count > 0
	positional_only := true
	for i in 0..<arg_count {
		arg, arg_ok := check_at(nodes, args[i])
		if !arg_ok {return {ok = false}}
		if arg.kind != .Named_Argument {named_only = false}
		if arg.kind == .Named_Argument {positional_only = false}
	}
	if arg_count == 0 || named_only {
		call_text, call_ok := check_node_text(state, call)
		if !call_ok {return {ok = false}}
		if arg_count == 0 {
			if !check_report(state, call.span, "SEM038", "'#assert' expects either 1 or 2 arguments, got 0") {return {ok = false}}
		} else {
			found, err := semantic.check_builtin_field_call(call.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, found, err) {return {ok = false}}
		}
		walker.reported = true
		return {spelling = call_text, poisoned = true, ok = true}
	}
	if arg_count > 2 && positional_only {
		call_text, call_ok := check_node_text(state, call)
		if !call_ok {return {ok = false}}
		digits: [20]u8
		count_text, count_ok := check_proc_digits(u64(arg_count), digits[:])
		if !count_ok {state.error = .Capacity; return {ok = false}}
		message, message_ok := check_pool_compose(state, "'#assert' expects either 1 or 2 arguments, got ", count_text, "")
		if !message_ok {state.error = .Capacity; return {ok = false}}
		if !check_report(state, call.span, "SEM038", message) {return {ok = false}}
		walker.reported = true
		first := check_eval(state, args[0], scratch)
		if state.error != .None {return {ok = false}}
		if first.deferred {return {spelling = call_text, deferred = true, ok = true}}
		if !first.ok {walker.incomplete = true}
		return {spelling = call_text, poisoned = true, ok = true}
	}
	if walker.assertion_name == "" || state.generic_record != nil || arg_count > 2 {return {ok = false}}
	argument, argument_ok := check_at(nodes, args[0])
	if !argument_ok || argument.kind == .Named_Argument {return {ok = false}}
	condition, condition_ok := check_node_text(state, argument)
	call_text, call_ok := check_node_text(state, call)
	if !condition_ok || !call_ok {return {ok = false}}
	if rendered, rendered_ok := default_expression_spelling(state, nodes, args[0], scratch); rendered_ok {condition = rendered}
	if state.error != .None {return {ok = false}}
	value := check_eval(state, args[0], scratch)
	if !value.ok || state.error != .None {return {ok = false}}
	if value.deferred {return {spelling = call_text, deferred = true, ok = true}}
	if value.call_proc != 0 {
		count, count_ok := check_call_result_count(state, value.call_proc)
		if !count_ok {return {ok = false}}
		if count == 0 && !check_gate_call_value(state, &value, argument.span) {return {ok = false}}
	}
	taken: semantic.Body_When = .Unknown
	if !value.poisoned && !value.gated && !value.is_type && !value.is_nil && (value.operand.type != 0 || value.operand.constant != 0) {
		taken_error: semantic.Error
		taken, taken_error = semantic.check_when_taken(state.artifact, value.operand, state.description)
		if taken_error != .None {state.error = .Artifact_Failure; return {ok = false}}
	}
	if taken == .Unknown {
		message, message_ok := check_pool_compose(state, "'", condition, "' is not a constant boolean")
		if !message_ok || !check_report(state, call.span, "SEM038", message) {return {ok = false}}
		if value.is_type {
			type_message, type_ok := check_pool_compose(state, "'", condition, "' is not an expression but a type")
			if !type_ok || !check_report(state, argument.span, "SEM038", type_message) {return {ok = false}}
		}
		walker.reported = true
		return {spelling = call_text, poisoned = true, ok = true}
	}
	message_text := ""
	if arg_count == 2 {
		message, message_ok := check_at(nodes, args[1])
		if !message_ok || message.kind == .Named_Argument {return {ok = false}}
		message_text, message_ok = check_node_text(state, message)
		if !message_ok {return {ok = false}}
		inner_id := body_unwrap_value(nodes, args[1])
		inner, inner_ok := check_at(nodes, inner_id)
		valid := inner_ok && inner.kind == .Literal_Expression && int(inner.tokens.start) < len(state.tokens)
		if valid {
			kind := state.tokens[int(inner.tokens.start)].kind
			valid = kind == .String || kind == .Raw_String || kind == .Multiline_String || kind == .Multiline_Raw_String
		}
		if !valid {
			if inner_ok {message_text, message_ok = check_node_text(state, inner)}
			if !message_ok {return {ok = false}}
			if rendered, rendered_ok := default_expression_spelling(state, nodes, inner_id, scratch); rendered_ok {message_text = rendered}
			if state.error != .None {return {ok = false}}
			diagnostic, diagnostic_ok := check_pool_compose(state, "'", message_text, "' is not a constant string")
			if !diagnostic_ok || !check_report(state, call.span, "SEM038", diagnostic) {return {ok = false}}
			walker.reported = true
			return {spelling = call_text, poisoned = true, ok = true}
		}
		if rendered, rendered_ok := default_expression_spelling(state, nodes, args[1], scratch); rendered_ok {message_text = rendered}
		if state.error != .None {return {ok = false}}
		checked := check_eval(state, args[1], scratch)
		if !checked.ok || state.error != .None {return {ok = false}}
	}
	value.spelling = call_text
	if taken == .False {
		message, message_ok := check_pool_compose(state, "Compile time assertion: ", condition, "")
		if !message_ok {state.error = .Capacity; return {ok = false}}
		if arg_count == 2 {
			prefix, prefix_ok := check_pool_compose(state, message, " (", "")
			if !prefix_ok {state.error = .Capacity; return {ok = false}}
			message, message_ok = check_pool_compose(state, prefix, message_text, ")")
			if !message_ok {state.error = .Capacity; return {ok = false}}
		}
		note, note_ok := check_pool_compose(state, "\tCalled within '", walker.assertion_name, "' :: proc()")
		if !note_ok || !check_report_notes(state, call.span, "SEM038", message, note, "") {return {ok = false}}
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
			parts: [2]syntax.Node_ID
			if check_children(nodes, current, parts[:]) != 2 {return}
			callee, callee_ok := check_at(nodes, parts[0])
			if !callee_ok || callee.kind != .Basic_Directive {return}
			directive: [2]syntax.Node_ID
			if check_children(nodes, parts[0], directive[:]) != 2 {walker.incomplete = true; return}
			name, name_ok := check_at(nodes, directive[1])
			if !name_ok {walker.incomplete = true; return}
			text, text_ok := check_node_text(walker.state, name)
			if !text_ok {walker.incomplete = true; return}
			if text != "assert" {return}
			value := check_compile_assert_literal(walker.state, node, current, walker.scratch)
			if !value.ok {walker.incomplete = true}
			if value.deferred {walker.deferred = true}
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
