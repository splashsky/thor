package semantic

import "../syntax"

@(private="package", require_results)
retained_local_declaration_value_node :: proc(input: Retained_Check_Input, declaration: Collected_Declaration, type_node: ^syntax.Node_ID, report: ^Uncovered_Report) -> (syntax.Node_ID, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	node, node_error := syntax.node(input.tree, declaration.declaration)
	if node_error != .None || node.kind != .Local_Declaration || node.span.file != declaration.file {return 0, .Invalid_Value}
	symbol := artifact.symbols[int(declaration.symbol) - 1]
	names, names_error := syntax.first_child(input.tree, declaration.declaration)
	if names_error != .None || names == 0 {return 0, .Invalid_Value}
	names_node, names_node_error := syntax.node(input.tree, names)
	if names_node_error != .None {return 0, .Invalid_Value}
	if names_node.kind != .Name_List {return 0, retained_uncovered_node(input, report)}
	name, name_error := syntax.first_child(input.tree, names)
	if name_error != .None {return 0, .Invalid_Value}
	count := 0
	matched := false
	for name != 0 {
		part, part_error := syntax.node(input.tree, name)
		if part_error != .None {return 0, .Invalid_Value}
		if part.kind != .Name {return 0, retained_uncovered_node(input, report)}
		if count == declaration.value_index && part.span == symbol.span {matched = true}
		count += 1
		name, name_error = syntax.next_sibling(input.tree, name)
		if name_error != .None {return 0, .Invalid_Value}
	}
	if !matched {return 0, .Invalid_Value}
	first, first_error := syntax.next_sibling(input.tree, names)
	if first_error != .None || first == 0 {return 0, .Invalid_Value}
	first_node, first_node_error := syntax.node(input.tree, first)
	if first_node_error != .None {return 0, .Invalid_Value}
	if first_node.kind != .Operator || first_node.tokens.end != first_node.tokens.start + 1 {
		return 0, retained_uncovered_node(input, report)
	}
	token, token_error := syntax.token(input.tree, first_node.tokens.start)
	if token_error != .None {return 0, .Invalid_Value}
	if token.kind != .Colon {return 0, retained_uncovered_node(input, report)}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return 0, .Invalid_Value}
	second_node, second_node_error := syntax.node(input.tree, second)
	if second_node_error != .None {return 0, .Invalid_Value}
	if second_node.kind != .Operator {
		type_node^ = second
		second, second_error = syntax.next_sibling(input.tree, second)
		if second_error != .None || second == 0 {return 0, .Invalid_Value}
		second_node, second_node_error = syntax.node(input.tree, second)
		if second_node_error != .None {return 0, .Invalid_Value}
	}
	if second_node.kind != .Operator || second_node.tokens.end != second_node.tokens.start + 1 {
		return 0, retained_uncovered_node(input, report)
	}
	token, token_error = syntax.token(input.tree, second_node.tokens.start)
	if token_error != .None {return 0, .Invalid_Value}
	if token.kind != .Colon {return 0, retained_uncovered_node(input, report)}
	values, values_error := syntax.next_sibling(input.tree, second)
	if values_error != .None || values == 0 {return 0, .Invalid_Value}
	list, list_error := syntax.node(input.tree, values)
	if list_error != .None {return 0, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, values)
	if next_error != .None {return 0, .Invalid_Value}
	if list.kind != .Expression_List || next != 0 {return 0, retained_uncovered_node(input, report)}
	expression, expression_error := syntax.first_child(input.tree, values)
	if expression_error != .None {return 0, .Invalid_Value}
	target := syntax.Node_ID(0)
	values_count := 0
	for expression != 0 {
		if values_count == declaration.value_index {target = expression}
		values_count += 1
		expression, expression_error = syntax.next_sibling(input.tree, expression)
		if expression_error != .None {return 0, .Invalid_Value}
	}
	if values_count != count || target == 0 {return 0, retained_uncovered_node(input, report)}
	return target, .None
}
