package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Expression_Text :: struct {
	tree: syntax.Tree,
	view: source.View,
	output: []u8,
	count: int,
}

@(private="package")
retained_expression_diagnostic_text :: proc(input: Retained_Check_Input, id: syntax.Node_ID, output: []u8) -> (string, Error) {
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return "", .Invalid_Value}
	state := Retained_Expression_Text{tree = input.tree, view = view, output = output}
	error := retained_expression_text_write(&state, id, 0)
	if error != .None {return "", error}
	return string(output[:state.count]), .None
}

@(private="package")
retained_expression_text_append :: proc(state: ^Retained_Expression_Text, text: string) -> Error {
	if len(text) > len(state.output) - state.count {return .Too_Small}
	state.count += copy(state.output[state.count:], text)
	return .None
}

@(private="package")
retained_expression_text_operator :: proc(state: ^Retained_Expression_Text, id: syntax.Node_ID) -> (syntax.Token, Error) {
	node, error := syntax.node(state.tree, id)
	if error != .None || node.kind != .Operator || u64(node.tokens.end) != u64(node.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(state.tree, node.tokens.start)
	if token_error != .None || token.span != node.span {return {}, .Invalid_Value}
	return token, .None
}

@(private="package")
retained_expression_text_write :: proc(state: ^Retained_Expression_Text, id: syntax.Node_ID, depth: int) -> Error {
	if depth >= 64 {return .Invalid_Kind}
	node, error := syntax.node(state.tree, id)
	if error != .None || node.span.file != state.view.file || node.span.end < node.span.start ||
	   node.span.end > u64(len(state.view.text)) {return .Invalid_Value}
	#partial switch node.kind {
	case .Identifier_Expression, .Literal_Expression, .Name:
		child, child_error := syntax.first_child(state.tree, id)
		if child_error != .None || child != 0 || u64(node.tokens.end) != u64(node.tokens.start) + 1 {
			return .Invalid_Value
		}
		token, token_error := syntax.token(state.tree, node.tokens.start)
		if token_error != .None || token.span != node.span {return .Invalid_Value}
		return retained_expression_text_append(state, state.view.text[int(node.span.start):int(node.span.end)])
	case .Parenthesized_Expression:
		if u64(node.tokens.end) < u64(node.tokens.start) + 2 {return .Invalid_Value}
		open, open_error := syntax.token(state.tree, node.tokens.start)
		close, close_error := syntax.token(state.tree, syntax.Token_Index(u64(node.tokens.end) - 1))
		child, child_error := syntax.first_child(state.tree, id)
		if open_error != .None || close_error != .None || open.kind != .Open_Paren || close.kind != .Close_Paren ||
		   child_error != .None || child == 0 {return .Invalid_Value}
		next, next_error := syntax.next_sibling(state.tree, child)
		if next_error != .None || next != 0 {return .Invalid_Value}
		if append_error := retained_expression_text_append(state, "("); append_error != .None {return append_error}
		if child_write := retained_expression_text_write(state, child, depth + 1); child_write != .None {return child_write}
		return retained_expression_text_append(state, ")")
	case .Binary_Expression:
		left, left_error := syntax.first_child(state.tree, id)
		if left_error != .None || left == 0 {return .Invalid_Value}
		operator, operator_error := syntax.next_sibling(state.tree, left)
		if operator_error != .None || operator == 0 {return .Invalid_Value}
		right, right_error := syntax.next_sibling(state.tree, operator)
		if right_error != .None || right == 0 {return .Invalid_Value}
		next, next_error := syntax.next_sibling(state.tree, right)
		token, token_error := retained_expression_text_operator(state, operator)
		if next_error != .None || next != 0 || token_error != .None ||
		   token.span.file != state.view.file || token.span.end < token.span.start ||
		   token.span.end > u64(len(state.view.text)) {return .Invalid_Value}
		if left_write := retained_expression_text_write(state, left, depth + 1); left_write != .None {return left_write}
		if space_error := retained_expression_text_append(state, " "); space_error != .None {return space_error}
		if operator_write := retained_expression_text_append(state, state.view.text[int(token.span.start):int(token.span.end)]); operator_write != .None {
			return operator_write
		}
		if space_error := retained_expression_text_append(state, " "); space_error != .None {return space_error}
		return retained_expression_text_write(state, right, depth + 1)
	case .Selector_Expression:
		base, base_error := syntax.first_child(state.tree, id)
		if base_error != .None || base == 0 {return .Invalid_Value}
		operator, operator_error := syntax.next_sibling(state.tree, base)
		if operator_error != .None || operator == 0 {return .Invalid_Value}
		member, member_error := syntax.next_sibling(state.tree, operator)
		if member_error != .None || member == 0 {return .Invalid_Value}
		next, next_error := syntax.next_sibling(state.tree, member)
		member_node, member_node_error := syntax.node(state.tree, member)
		token, token_error := retained_expression_text_operator(state, operator)
		if next_error != .None || next != 0 || member_node_error != .None || member_node.kind != .Name ||
		   token_error != .None {return .Invalid_Value}
		if token.kind != .Dot {return .Invalid_Kind}
		if base_write := retained_expression_text_write(state, base, depth + 1); base_write != .None {return base_write}
		if append_error := retained_expression_text_append(state, "."); append_error != .None {return append_error}
		return retained_expression_text_write(state, member, depth + 1)
	case .Call_Expression:
		callee, callee_error := syntax.first_child(state.tree, id)
		if callee_error != .None || callee == 0 {return .Invalid_Value}
		args, args_error := syntax.next_sibling(state.tree, callee)
		if args_error != .None || args == 0 {return .Invalid_Value}
		next, next_error := syntax.next_sibling(state.tree, args)
		if next_error != .None || next != 0 {return .Invalid_Value}
		if callee_write := retained_expression_text_write(state, callee, depth + 1); callee_write != .None {return callee_write}
		return retained_expression_text_arguments(state, args, depth + 1)
	case .Named_Argument:
		name, name_error := syntax.first_child(state.tree, id)
		if name_error != .None || name == 0 {return .Invalid_Value}
		operator, operator_error := syntax.next_sibling(state.tree, name)
		if operator_error != .None || operator == 0 {return .Invalid_Value}
		value, value_error := syntax.next_sibling(state.tree, operator)
		if value_error != .None || value == 0 {return .Invalid_Value}
		next, next_error := syntax.next_sibling(state.tree, value)
		name_node, name_node_error := syntax.node(state.tree, name)
		token, token_error := retained_expression_text_operator(state, operator)
		if next_error != .None || next != 0 || name_node_error != .None || name_node.kind != .Identifier_Expression ||
		   token_error != .None || token.kind != .Assign {return .Invalid_Value}
		if name_write := retained_expression_text_write(state, name, depth + 1); name_write != .None {return name_write}
		if append_error := retained_expression_text_append(state, " = "); append_error != .None {return append_error}
		return retained_expression_text_write(state, value, depth + 1)
	case .Spread_Argument:
		operator, operator_error := syntax.first_child(state.tree, id)
		if operator_error != .None || operator == 0 {return .Invalid_Value}
		value, value_error := syntax.next_sibling(state.tree, operator)
		if value_error != .None || value == 0 {return .Invalid_Value}
		next, next_error := syntax.next_sibling(state.tree, value)
		token, token_error := retained_expression_text_operator(state, operator)
		if next_error != .None || next != 0 || token_error != .None || token.kind != .Range {return .Invalid_Value}
		return retained_expression_text_write(state, value, depth + 1)
	case .Or_Return_Expression, .Or_Branch_Expression:
		value, value_error := syntax.first_child(state.tree, id)
		if value_error != .None || value == 0 {return .Invalid_Value}
		operator, operator_error := syntax.next_sibling(state.tree, value)
		if operator_error != .None || operator == 0 {return .Invalid_Value}
		label, label_error := syntax.next_sibling(state.tree, operator)
		token, token_error := retained_expression_text_operator(state, operator)
		if label_error != .None || token_error != .None {return .Invalid_Value}
		word := ""
		if node.kind == .Or_Return_Expression {
			if token.kind != .Kw_Or_Return || label != 0 {return .Invalid_Value}
			word = " or_return"
		} else if token.kind == .Kw_Or_Break {
			word = " or_break"
		} else if token.kind == .Kw_Or_Continue {
			word = " or_continue"
		} else {
			return .Invalid_Value
		}
		if value_write := retained_expression_text_write(state, value, depth + 1); value_write != .None {return value_write}
		if append_error := retained_expression_text_append(state, word); append_error != .None {return append_error}
		if label == 0 {return .None}
		label_node, label_node_error := syntax.node(state.tree, label)
		next, next_error := syntax.next_sibling(state.tree, label)
		if label_node_error != .None || label_node.kind != .Name || next_error != .None || next != 0 {return .Invalid_Value}
		if space_error := retained_expression_text_append(state, " "); space_error != .None {return space_error}
		return retained_expression_text_write(state, label, depth + 1)
	case:
		return .Invalid_Kind
	}
}

@(private="package")
retained_expression_text_arguments :: proc(state: ^Retained_Expression_Text, id: syntax.Node_ID, depth: int) -> Error {
	if depth >= 64 {return .Invalid_Kind}
	node, error := syntax.node(state.tree, id)
	if error != .None || node.kind != .Argument_List || u64(node.tokens.end) < u64(node.tokens.start) + 2 {
		return .Invalid_Value
	}
	open, open_error := syntax.token(state.tree, node.tokens.start)
	close_index := u64(node.tokens.end) - 1
	close, close_error := syntax.token(state.tree, syntax.Token_Index(close_index))
	if open_error != .None || close_error != .None || open.kind != .Open_Paren || close.kind != .Close_Paren {
		return .Invalid_Value
	}
	if append_error := retained_expression_text_append(state, "("); append_error != .None {return append_error}
	current, child_error := syntax.first_child(state.tree, id)
	if child_error != .None {return .Invalid_Value}
	cursor := u64(node.tokens.start) + 1
	first := true
	for current != 0 {
		argument, argument_error := syntax.node(state.tree, current)
		if argument_error != .None || u64(argument.tokens.start) != cursor || u64(argument.tokens.end) > close_index {
			return .Invalid_Value
		}
		if !first {
			if separator_error := retained_expression_text_append(state, ", "); separator_error != .None {return separator_error}
		}
		if argument_write := retained_expression_text_write(state, current, depth + 1); argument_write != .None {return argument_write}
		first = false
		cursor = u64(argument.tokens.end)
		next, next_error := syntax.next_sibling(state.tree, current)
		if next_error != .None {return .Invalid_Value}
		if cursor < close_index {
			comma, comma_error := syntax.token(state.tree, syntax.Token_Index(cursor))
			if comma_error != .None || comma.kind != .Comma {return .Invalid_Value}
			cursor += 1
		} else if next != 0 {return .Invalid_Value}
		current = next
	}
	if cursor != close_index {return .Invalid_Value}
	return retained_expression_text_append(state, ")")
}
