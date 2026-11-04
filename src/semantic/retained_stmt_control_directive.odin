package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_control_directive_parts :: proc(tree: syntax.Tree, snapshot: source.Snapshot, id: syntax.Node_ID) -> (string, syntax.Node_ID, Error) {
	hash, hash_error := syntax.first_child(tree, id)
	if hash_error != .None || hash == 0 {return "", 0, .Invalid_Value}
	name, name_error := syntax.next_sibling(tree, hash)
	if name_error != .None || name == 0 {return "", 0, .Invalid_Value}
	body, body_error := syntax.next_sibling(tree, name)
	if body_error != .None || body == 0 {return "", 0, .Invalid_Value}
	next, next_error := syntax.next_sibling(tree, body)
	hash_node, hash_node_error := syntax.node(tree, hash)
	name_node, name_node_error := syntax.node(tree, name)
	view, view_error := source.view(snapshot)
	if next_error != .None || next != 0 || hash_node_error != .None || name_node_error != .None ||
	   view_error != .None || hash_node.kind != .Operator || name_node.kind != .Name ||
	   u64(hash_node.tokens.end) != u64(hash_node.tokens.start) + 1 ||
	   name_node.span.file != view.file || name_node.span.end < name_node.span.start ||
	   name_node.span.end > u64(len(view.text)) {
		return "", 0, .Invalid_Value
	}
	token, token_error := syntax.token(tree, hash_node.tokens.start)
	if token_error != .None || token.kind != .Hash || token.span != hash_node.span {return "", 0, .Invalid_Value}
	return view.text[int(name_node.span.start):int(name_node.span.end)], body, .None
}

@(private="package")
retained_stmt_control_directive :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	name, body, error := retained_control_directive_parts(input.tree, input.snapshot, input.node)
	if error != .None {return error}
	if name != "reverse" {return retained_uncovered_node(input, report)}
	target := body
	for {
		node, node_error := syntax.node(input.tree, target)
		if node_error != .None {return .Invalid_Value}
		if node.kind != .Checking_Statement {
			if node.kind != .Range_For_Statement {return retained_uncovered_node(input, report)}
			break
		}
		_, target, error = retained_checking_statement_parts(input.tree, input.snapshot, target)
		if error == .Uncovered_Construct {return retained_uncovered_node(input, report)}
		if error != .None {return error}
	}
	nested := input
	nested.node = body
	return check_retained_statement(nested, report)
}
