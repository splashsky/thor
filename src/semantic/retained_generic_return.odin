package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package", require_results)
retained_generic_return_error :: proc(input: Retained_Check_Input, id: syntax.Node_ID, header: ^Retained_Generic_Header) -> (bool, Error) {
	current := id
	inner: syntax.Node_ID
	node: syntax.Node
	for _ in 0..<64 {
		node_error: Error
		inner, node, node_error = retained_builtin_unparen(input.tree, current)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind != .Pointer_Type {break}
		prefix, prefix_error := syntax.first_child(input.tree, inner)
		if prefix_error != .None || prefix == 0 {return false, .Invalid_Value}
		prefix_node, prefix_node_error := syntax.node(input.tree, prefix)
		element, element_error := syntax.next_sibling(input.tree, prefix)
		if prefix_node_error != .None || element_error != .None || element == 0 ||
		   prefix_node.kind != .Operator || u64(prefix_node.tokens.end) != u64(prefix_node.tokens.start) + 1 {
			return false, .Invalid_Value
		}
		token, token_error := syntax.token(input.tree, prefix_node.tokens.start)
		after, after_error := syntax.next_sibling(input.tree, element)
		if token_error != .None || token.kind != .Pointer || token.span != prefix_node.span ||
		   after_error != .None || after != 0 {return false, .Invalid_Value}
		current = element
	}
	if node.kind != .Polymorphic_Type {return false, .None}
	operator, operator_error := syntax.first_child(input.tree, inner)
	if operator_error != .None || operator == 0 {return false, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	name, name_error := syntax.next_sibling(input.tree, operator)
	if operator_node_error != .None || name_error != .None || name == 0 {return false, .Invalid_Value}
	name_node, name_node_error := syntax.node(input.tree, name)
	after, after_error := syntax.next_sibling(input.tree, name)
	view, view_error := source.view(input.snapshot)
	if name_node_error != .None || after_error != .None || view_error != .None ||
	   operator_node.kind != .Operator || name_node.kind != .Name ||
	   source.validate_span(input.snapshot, name_node.span) != .None ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return false, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Dollar || token.span != operator_node.span {return false, .Invalid_Value}
	if after != 0 {return false, .None}
	text := view.text[int(name_node.span.start):int(name_node.span.end)]
	if text == "" || text == "_" {return false, .None}
	for previous in header.names {
		if previous.name == text {return false, .None}
	}
	if input.diagnostics == nil {return false, .None}
	prefix, suffix := "Undeclared polymorphic parameter '", "' in return type"
	if len(text) > max(int) - len(prefix) - len(suffix) {return false, .Too_Large}
	message := make([]u8, len(prefix) + len(text) + len(suffix), input.scratch)
	if message == nil {return false, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], text)
	copy(message[at:], suffix)
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = name_node.span, message = string(message),
	})
	return error == .None, error
}

@(private="package", require_results)
retained_generic_return_empty_loop :: proc(tree: syntax.Tree, block: syntax.Node_ID) -> (bool, Error) {
	loop, loop_error := syntax.first_child(tree, block)
	if loop_error != .None {return false, .Invalid_Value}
	if loop == 0 {return false, .None}
	loop_node, node_error := syntax.node(tree, loop)
	after_loop, after_error := syntax.next_sibling(tree, loop)
	if node_error != .None || after_error != .None {return false, .Invalid_Value}
	if loop_node.kind != .For_Statement || after_loop != 0 {return false, .None}
	operator, operator_error := syntax.first_child(tree, loop)
	if operator_error != .None || operator == 0 {return false, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(tree, operator)
	body, body_error := syntax.next_sibling(tree, operator)
	if operator_node_error != .None || body_error != .None || body == 0 {return false, .Invalid_Value}
	body_node, body_node_error := syntax.node(tree, body)
	after_body, after_body_error := syntax.next_sibling(tree, body)
	if body_node_error != .None || after_body_error != .None {return false, .Invalid_Value}
	if operator_node.kind != .Operator || body_node.kind != .Block_Statement || after_body != 0 ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return false, .None}
	token, token_error := syntax.token(tree, operator_node.tokens.start)
	if token_error != .None {return false, .Invalid_Value}
	if token.kind != .Kw_For || token.span != operator_node.span {return false, .None}
	child, child_error := syntax.first_child(tree, body)
	if child_error != .None {return false, .Invalid_Value}
	return child == 0, .None
}
