package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_checking_statement_parts :: proc(tree: syntax.Tree, snapshot: source.Snapshot, id: syntax.Node_ID) -> (string, syntax.Node_ID, Error) {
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
	spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
	switch spelling {
	case "bounds_check", "no_bounds_check", "type_assert", "no_type_assert":
		return spelling, body, .None
	}
	return "", 0, .Uncovered_Construct
}

@(private="package", require_results)
retained_checking_statement_inner :: proc(input: Retained_Check_Input) -> (Retained_Check_Input, Error) {
	name, body, error := retained_checking_statement_parts(input.tree, input.snapshot, input.node)
	if error != .None {return {}, error}
	nested := input
	nested.node = body
	switch name {
	case "bounds_check": nested.checking_policy.no_bounds_check = false
	case "no_bounds_check": nested.checking_policy.no_bounds_check = true
	case "type_assert": nested.checking_policy.no_type_assert = false
	case "no_type_assert": nested.checking_policy.no_type_assert = true
	}
	return nested, .None
}

@(private="package")
retained_stmt_checking :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	nested, error := retained_checking_statement_inner(input)
	if error == .Uncovered_Construct {return retained_uncovered_node(input, report)}
	if error != .None {return error}
	return check_retained_statement(nested, report)
}
