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

@(private="package", require_results)
retained_control_directive_scoped :: proc(input: Retained_Check_Input, id: syntax.Node_ID) -> (syntax.Node_ID, bool, Error) {
	name, body, error := retained_control_directive_parts(input.tree, input.snapshot, id)
	if error != .None {return 0, false, error}
	if name != "reverse" && name != "partial" {return 0, false, .None}
	target := body
	for {
		node, node_error := syntax.node(input.tree, target)
		if node_error != .None {return 0, false, .Invalid_Value}
		if node.kind != .Checking_Statement {
			if name == "reverse" && node.kind != .Range_For_Statement ||
			   name == "partial" && node.kind != .Switch_Statement && node.kind != .Type_Switch_Statement {
				return 0, false, .None
			}
			break
		}
		_, target, error = retained_checking_statement_parts(input.tree, input.snapshot, target)
		if error == .Uncovered_Construct {return 0, false, .None}
		if error != .None {return 0, false, error}
	}
	return body, true, .None
}

@(private="package")
retained_stmt_control_directive :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	body, scoped, error := retained_control_directive_scoped(input, input.node)
	if error != .None {return error}
	if !scoped {return retained_uncovered_node(input, report)}
	nested := input
	nested.node = body
	return check_retained_statement(nested, report)
}

@(private="package", require_results)
retained_statement_has_directive :: proc(input: Retained_Check_Input, wanted: string) -> (bool, Error) {
	node, error := syntax.node(input.tree, input.node)
	if error != .None {return false, .Invalid_Value}
	current := input.node
	for parent := node.parent; parent != 0; {
		wrapper, wrapper_error := syntax.node(input.tree, parent)
		if wrapper_error != .None {return false, .Invalid_Value}
		if wrapper.kind == .Checking_Statement {
			_, body, parts_error := retained_checking_statement_parts(input.tree, input.snapshot, parent)
			if parts_error == .Uncovered_Construct {return false, parts_error}
			if parts_error != .None {return false, parts_error}
			if body != current {return false, .Invalid_Value}
		} else if wrapper.kind == .Control_Directive_Statement {
			name, body, parts_error := retained_control_directive_parts(input.tree, input.snapshot, parent)
			if parts_error != .None {return false, parts_error}
			if body != current {return false, .Invalid_Value}
			return name == wanted, .None
		} else {
			return false, .None
		}
		current, parent = parent, wrapper.parent
	}
	return false, .None
}
