package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Procedure_Inline_Policy :: enum {
	Default,
	Force_Inline,
	Force_No_Inline,
}

@(private="package")
Retained_Procedure_Inline_Entry :: struct {
	symbol: Symbol_ID,
	policy: Retained_Procedure_Inline_Policy,
}

@(private="package", require_results)
retained_procedure_value :: proc(input: Retained_Check_Input, value: syntax.Node_ID, report: ^Uncovered_Report) -> (syntax.Node_ID, Retained_Procedure_Inline_Policy, Error) {
	current, node, error := retained_builtin_unparen(input.tree, value)
	if error != .None {return 0, .Default, error}
	policy := Retained_Procedure_Inline_Policy.Default
	for node.kind == .Call_Policy_Expression {
		uncovered := input
		uncovered.node = current
		if policy != .Default {return 0, .Default, retained_uncovered_node(uncovered, report)}
		hash, hash_error := syntax.first_child(input.tree, current)
		if hash_error != .None || hash == 0 {return 0, .Default, .Invalid_Value}
		name, name_error := syntax.next_sibling(input.tree, hash)
		if name_error != .None || name == 0 {return 0, .Default, .Invalid_Value}
		child, child_error := syntax.next_sibling(input.tree, name)
		if child_error != .None || child == 0 {return 0, .Default, .Invalid_Value}
		after, after_error := syntax.next_sibling(input.tree, child)
		hash_node, hash_node_error := syntax.node(input.tree, hash)
		name_node, name_node_error := syntax.node(input.tree, name)
		view, view_error := source.view(input.snapshot)
		if after_error != .None || after != 0 || hash_node_error != .None || name_node_error != .None ||
		   view_error != .None || hash_node.kind != .Operator || name_node.kind != .Name ||
		   hash_node.tokens.end != hash_node.tokens.start + 1 || name_node.span.file != view.file ||
		   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
			return 0, .Default, .Invalid_Value
		}
		token, token_error := syntax.token(input.tree, hash_node.tokens.start)
		if token_error != .None || token.kind != .Hash || token.span != hash_node.span {return 0, .Default, .Invalid_Value}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		switch spelling {
		case "force_inline": policy = .Force_Inline
		case "force_no_inline": policy = .Force_No_Inline
		case: return 0, .Default, retained_uncovered_node(uncovered, report)
		}
		current, node, error = retained_builtin_unparen(input.tree, child)
		if error != .None {return 0, .Default, error}
	}
	if node.kind != .Procedure_Expression {
		uncovered := input
		uncovered.node = current
		return 0, .Default, retained_uncovered_node(uncovered, report)
	}
	return current, policy, .None
}

@(private="package", require_results)
retained_record_procedure_inline_policy :: proc(checker: Retained_Checker, symbol: Symbol_ID, policy: Retained_Procedure_Inline_Policy) -> Error {
	data := (^Retained_Checker_Data)(checker)
	found := false
	for entry in data.declarations {
		if entry.collected.symbol == symbol {found = true; break}
	}
	if !found {return .Unresolved}
	for entry in data.inline_policies {
		if entry.symbol != symbol {continue}
		if entry.policy != policy {return .Invalid_Value}
		return .None
	}
	if policy == .Default {return .None}
	if len(data.inline_policies) == max(int) {return .Too_Large}
	if data.inline_policies == nil {
		items, allocation_error := make([dynamic]Retained_Procedure_Inline_Entry, 0, 4, data.allocator)
		if allocation_error != nil || cap(items) < 4 {delete(items); return .Allocation_Failed}
		data.inline_policies = items
	}
	if reserve(&data.inline_policies, len(data.inline_policies) + 1) != nil {return .Allocation_Failed}
	append(&data.inline_policies, Retained_Procedure_Inline_Entry{symbol, policy})
	return .None
}

@(private="package", require_results)
retained_declaration_is_procedure :: proc(tree: syntax.Tree, value_region: syntax.Node_ID, index: int) -> (bool, Error) {
	if value_region == 0 {return false, .None}
	list, list_error := syntax.first_child(tree, value_region)
	if list_error != .None || list == 0 {return false, .Invalid_Value}
	list_node, node_error := syntax.node(tree, list)
	list_next, list_next_error := syntax.next_sibling(tree, list)
	if node_error != .None || list_node.kind != .Expression_List || list_next_error != .None || list_next != 0 {
		return false, .Invalid_Value
	}
	return retained_declaration_list_is_procedure(tree, list, index)
}

@(private="package", require_results)
retained_declaration_list_is_procedure :: proc(tree: syntax.Tree, list: syntax.Node_ID, index: int) -> (bool, Error) {
	expression, expression_error := syntax.first_child(tree, list)
	if expression_error != .None {return false, .Invalid_Value}
	for ordinal := 0; expression != 0 && ordinal < index; ordinal += 1 {
		expression, expression_error = syntax.next_sibling(tree, expression)
		if expression_error != .None {return false, .Invalid_Value}
	}
	if expression == 0 {return false, .None}
	return retained_expression_is_procedure(tree, expression)
}

@(private="package", require_results)
retained_expression_is_procedure :: proc(tree: syntax.Tree, expression: syntax.Node_ID) -> (bool, Error) {
	current := expression
	for {
		node, error := syntax.node(tree, current)
		if error != .None {return false, .Invalid_Value}
		if node.kind == .Call_Policy_Expression {
			operator, operator_error := syntax.first_child(tree, current)
			if operator_error != .None || operator == 0 {return false, .Invalid_Value}
			name, name_error := syntax.next_sibling(tree, operator)
			if name_error != .None || name == 0 {return false, .Invalid_Value}
			value, value_error := syntax.next_sibling(tree, name)
			if value_error != .None || value == 0 {return false, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(tree, operator)
			name_node, name_node_error := syntax.node(tree, name)
			policy_next, policy_next_error := syntax.next_sibling(tree, value)
			if operator_node_error != .None || operator_node.kind != .Operator ||
			   name_node_error != .None || name_node.kind != .Name ||
			   policy_next_error != .None || policy_next != 0 {return false, .Invalid_Value}
			current = value
			continue
		}
		if node.kind != .Parenthesized_Expression {return node.kind == .Procedure_Expression, .None}
		child, child_error := syntax.first_child(tree, current)
		if child_error != .None || child == 0 {return false, .Invalid_Value}
		child_next, child_next_error := syntax.next_sibling(tree, child)
		if child_next_error != .None || child_next != 0 {return false, .Invalid_Value}
		current = child
	}
}
