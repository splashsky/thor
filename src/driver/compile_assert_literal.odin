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
	if !argument_ok || (argument.kind != .Identifier_Expression && argument.kind != .Literal_Expression && argument.kind != .Binary_Expression) {return {ok = false}}
	condition, condition_ok := check_node_text(state, argument)
	if !condition_ok {return {ok = false}}
	nil_boolean := false
	if argument.kind == .Identifier_Expression && condition == "nil" {
		_, nil_boolean = check_assert_local_boolean(state, condition)
		if state.error != .None {return {ok = false}}
	}
	if argument.kind == .Literal_Expression || (condition == "nil" && !nil_boolean) {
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
	truth := condition == "true"
	binary := argument.kind == .Binary_Expression
	identifier := !binary && condition != "true" && condition != "false"
	binary_value: Check_Value
	if binary {
		if arg_count == 2 {
			second, second_ok := check_at(nodes, args[1])
			if !second_ok || second.kind == .Named_Argument {return {ok = false}}
		}
		call_text, call_ok := check_node_text(state, call)
		if !call_ok {return {ok = false}}
		for i in 0..<len(call_text) {
			if call_text[i] < 0x20 || call_text[i] > 0x7e {return {ok = false}}
		}
		binary_value = check_eval(state, args[0], scratch)
		if !binary_value.ok || state.error != .None {return {ok = false}}
		if binary_value.deferred {return {spelling = call_text, deferred = true, ok = true}}
		taken := semantic.Body_When.Unknown
		if !binary_value.poisoned && !binary_value.is_type && !binary_value.is_nil {
			taken_error: semantic.Error
			taken, taken_error = semantic.check_when_taken(state.artifact, binary_value.operand, state.description)
			if taken_error != .None {state.error = .Artifact_Failure; return {ok = false}}
		}
		if taken == .Unknown {
			message, message_ok := check_pool_compose(state, "'", condition, "' is not a constant boolean")
			if !message_ok {state.error = .Capacity; return {ok = false}}
			if !check_report(state, call.span, "SEM038", message) {return {ok = false}}
			walker.reported = true
			return {spelling = call_text, poisoned = true, ok = true}
		}
		truth = taken == .True
	}
	shadowed := false
	if !identifier && !binary {
		found, lookup_error := semantic.lookup_name(state.artifact, state.scope, condition)
		if lookup_error != .None && lookup_error != .Unresolved {state.error = .Artifact_Failure; return {ok = false}}
		if found != 0 {
			visible, _, visible_ok := check_skip_block_var(state, found, condition)
			if !visible_ok {state.error = .Artifact_Failure; return {ok = false}}
			shadowed = visible != 0
		} else {
			shadowed = check_select_pending(state, condition)
		}
		if shadowed {
			if arg_count == 2 {
				second, second_ok := check_at(nodes, args[1])
				if !second_ok || second.kind == .Named_Argument {return {ok = false}}
			}
			call_text, call_ok := check_node_text(state, call)
			if !call_ok {return {ok = false}}
			for i in 0..<len(call_text) {
				if call_text[i] < 0x20 || call_text[i] > 0x7e {return {ok = false}}
			}
			checked := check_eval(state, args[0], scratch)
			if !checked.ok || state.error != .None {return {ok = false}}
			if checked.deferred {return {spelling = call_text, deferred = true, ok = true}}
			if checked.poisoned {return {ok = false}}
			taken := semantic.Body_When.Unknown
			if !checked.is_type && !checked.is_nil {
				taken_error: semantic.Error
				taken, taken_error = semantic.check_when_taken(state.artifact, checked.operand, state.description)
				if taken_error != .None {state.error = .Artifact_Failure; return {ok = false}}
			}
			if taken == .Unknown {
				message, message_ok := check_pool_compose(state, "'", condition, "' is not a constant boolean")
				if !message_ok {state.error = .Capacity; return {ok = false}}
				if !check_report(state, call.span, "SEM038", message) {return {ok = false}}
				if checked.is_type {
					type_message, type_ok := check_pool_compose(state, "'", condition, "' is not an expression but a type")
					if !type_ok {state.error = .Capacity; return {ok = false}}
					if !check_report(state, argument.span, "SEM038", type_message) {return {ok = false}}
				}
				walker.reported = true
				return {spelling = call_text, poisoned = true, ok = true}
			}
			truth = taken == .True
		}
	}
	if identifier {
		if len(condition) > 1024 {return {ok = false}}
		call_text, call_ok := check_node_text(state, call)
		if !call_ok {return {ok = false}}
		for i in 0..<len(call_text) {
			if call_text[i] < 0x20 || call_text[i] > 0x7e {return {ok = false}}
		}
		known: bool
		truth, known = check_assert_local_boolean(state, condition)
		if !known || state.error != .None {return {ok = false}}
	}
	message_text := ""
	if arg_count == 2 {
		message, message_ok := check_at(nodes, args[1])
		if !message_ok || message.kind != .Literal_Expression || int(message.tokens.start) >= len(state.tokens) {return {ok = false}}
		kind := state.tokens[int(message.tokens.start)].kind
		if kind != .String && kind != .Raw_String {return {ok = false}}
		message_text, message_ok = check_node_text(state, message)
		if !message_ok {return {ok = false}}
		if (identifier || shadowed) && len(message_text) > 1024 {return {ok = false}}
		for i in 0..<len(message_text) {
			if message_text[i] < 0x20 || message_text[i] > 0x7e {return {ok = false}}
		}
		checked := check_eval(state, args[1], scratch)
		if !checked.ok || state.error != .None {return {ok = false}}
	}
	value: Check_Value
	if binary {
		value = binary_value
	} else if shadowed {
		folded := "true" if truth else "false"
		constant, constant_error := semantic.artifact_constant_boolean(state.artifact, 0, folded)
		if constant_error != .None || constant == 0 {state.error = .Artifact_Failure; return {ok = false}}
		value = Check_Value{operand = {constant = constant}, folded = folded, ok = true}
	} else {
		value = check_eval(state, args[0], scratch)
		if !value.ok || state.error != .None {return {ok = false}}
	}
	if identifier && (value.deferred || value.poisoned || value.is_type || value.is_nil) {return {ok = false}}
	call_text, call_ok := check_node_text(state, call)
	if !call_ok {return {ok = false}}
	value.spelling = call_text
	if !truth {
		message := "Compile time assertion: false"
		if condition != "false" {
			composed, message_ok := check_pool_compose(state, "Compile time assertion: ", condition, "")
			if !message_ok {state.error = .Capacity; return {ok = false}}
			message = composed
		}
		if arg_count == 2 {
			prefix := "Compile time assertion: false ("
			if condition != "false" {
				prefix_text, prefix_ok := check_pool_compose(state, message, " (", "")
				if !prefix_ok {state.error = .Capacity; return {ok = false}}
				prefix = prefix_text
			}
			composed, message_ok := check_pool_compose(state, prefix, message_text, ")")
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

@(private="package", require_results)
check_assert_local_boolean :: proc(state: ^Check_State, name: string) -> (truth, known: bool) {
	walker := state.or_walker
	if walker == nil || walker.body_root == 0 {return false, false}
	symbol, lookup_error := semantic.lookup_name(state.artifact, state.scope, name)
	if lookup_error == .Unresolved || (lookup_error == .None && symbol == 0) {return false, false}
	if lookup_error != .None {state.error = .Artifact_Failure; return false, false}
	scope, scope_error := semantic.symbol_scope(state.artifact, symbol)
	if scope_error != .None {state.error = .Artifact_Failure; return false, false}
	if scope != walker.body_scope {return false, false}
	stored, stored_ok := state.const_values[symbol]
	if !stored_ok || stored.type != 0 || stored.constant == 0 {return false, false}
	nodes := walker.active
	names := 0
	for node in nodes {
		if node.kind != .Name {continue}
		word, word_ok := check_node_text(state, node)
		if !word_ok {return false, false}
		if word == name {
			parent, parent_ok := check_at(nodes, node.parent)
			if parent_ok && parent.kind == .Basic_Directive {continue}
			names += 1
		}
	}
	if names != 1 {return false, false}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(nodes, walker.body_root, kids[:])
	if count < 0 {return false, false}
	for i in 0..<count {
		node, node_ok := check_at(nodes, kids[i])
		if !node_ok || node.kind != .Local_Declaration {continue}
		decl_names, decl_type, values, _, is_const, split_ok := body_classify_local(state, nodes, kids[i])
		if !split_ok || !is_const || decl_type != 0 || values == 0 {continue}
		name_kids: [BODY_KIDS]syntax.Node_ID
		if body_child_ids(nodes, decl_names, name_kids[:]) != 1 {continue}
		name_node, name_ok := check_at(nodes, name_kids[0])
		if !name_ok {return false, false}
		word, word_ok := check_node_text(state, name_node)
		if !word_ok || word != name {continue}
		value_kids: [BODY_KIDS]syntax.Node_ID
		if body_expr_ids(nodes, values, value_kids[:]) != 1 {return false, false}
		value, value_ok := check_at(nodes, value_kids[0])
		if !value_ok || value.kind != .Identifier_Expression {return false, false}
		literal, literal_ok := check_node_text(state, value)
		if !literal_ok || (literal != "true" && literal != "false") || !body_boolean_unshadowed(walker, nodes, literal) {return false, false}
		taken, taken_error := semantic.check_when_taken(state.artifact, stored, state.description)
		if taken_error != .None {state.error = .Artifact_Failure; return false, false}
		if (literal == "true" && taken != .True) || (literal == "false" && taken != .False) {return false, false}
		return literal == "true", true
	}
	return false, false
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
