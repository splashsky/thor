package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_entity_form :: proc(tree: syntax.Tree, id: syntax.Node_ID, depth: int) -> (bool, Error) {
	if depth >= 128 {return false, .None}
	node, node_error := syntax.node(tree, id)
	if node_error != .None {return false, .Invalid_Value}
	#partial switch node.kind {
	case .Identifier_Expression, .Selector_Expression:
		return true, .None
	case .Parenthesized_Expression:
		child, child_error := syntax.first_child(tree, id)
		if child_error != .None || child == 0 {return false, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, child)
		if next_error != .None || next != 0 {return false, .Invalid_Value}
		return retained_builtin_entity_form(tree, child, depth + 1)
	case .Conditional_Expression:
		children: [5]syntax.Node_ID
		children[0], node_error = syntax.first_child(tree, id)
		if node_error != .None || children[0] == 0 {return false, .Invalid_Value}
		for i in 1..<len(children) {
			children[i], node_error = syntax.next_sibling(tree, children[i - 1])
			if node_error != .None || children[i] == 0 {return false, .Invalid_Value}
		}
		next, next_error := syntax.next_sibling(tree, children[4])
		operator, operator_error := syntax.node(tree, children[1])
		if next_error != .None || next != 0 || operator_error != .None ||
		   operator.kind != .Operator || u64(operator.tokens.end) != u64(operator.tokens.start) + 1 {
			return false, .Invalid_Value
		}
		token, token_error := syntax.token(tree, operator.tokens.start)
		if token_error != .None || token.span != operator.span {return false, .Invalid_Value}
		if token.kind != .Kw_When {return false, .None}
		left, left_error := retained_builtin_entity_form(tree, children[0], depth + 1)
		if left_error != .None || !left {return left, left_error}
		return retained_builtin_entity_form(tree, children[4], depth + 1)
	case:
		return false, .None
	}
}

@(private="package")
retained_check_builtin_callee :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, callee: Retained_Operand, arguments: syntax.Node_ID) -> Error {
	if callee.builtin != Builtin_ID(Builtin_Kind.Expand_Values) {return .None}
	callee_id, callee_error := syntax.first_child(input.tree, input.node)
	if callee_error != .None || callee_id == 0 {return .Invalid_Value}
	has_entity, entity_error := retained_builtin_entity_form(input.tree, callee_id, 0)
	if entity_error != .None {return entity_error}
	if !has_entity {return retained_uncovered_node(input, report)}
	if callee.symbol == 0 {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	name, name_error := symbol_name(data.artifact, callee.symbol)
	if name_error != .None {return name_error}
	if name != "expand_to_tuple" {return .None}
	first, first_error := syntax.first_child(input.tree, arguments)
	if first_error != .None {return .Invalid_Value}
	is_named := false
	for argument := first; argument != 0; {
		node, node_error := syntax.node(input.tree, argument)
		if node_error != .None {return .Invalid_Value}
		if argument == first {
			is_named = node.kind == .Named_Argument
		} else if (node.kind == .Named_Argument) != is_named {
			return retained_uncovered_node(input, report)
		}
		argument, first_error = syntax.next_sibling(input.tree, argument)
		if first_error != .None {return .Invalid_Value}
	}
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = callee.provenance.span,
		message = "'expand_to_tuple' has been replaced with 'expand_values'",
	})
}
