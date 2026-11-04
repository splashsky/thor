package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(require_results)
retained_check_foreign_variable_initializer :: proc(input: Retained_Check_Input, symbol: Symbol_ID, report: ^Uncovered_Report) -> (bool, Error) {
	member, member_error := retained_foreign_registered_member(input, symbol, report)
	if member_error != .None {return false, member_error}
	if member.kind != .Variable {return false, .Invalid_Kind}
	part, part_error := syntax.first_child(input.tree, input.node)
	if part_error != .None {return false, .Invalid_Value}
	values := syntax.Node_ID(0)
	for part != 0 {
		node, node_error := syntax.node(input.tree, part)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Expression_List {
			if values != 0 {return false, .Invalid_Value}
			values = part
		}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return false, .Invalid_Value}
	}
	if values == 0 {return true, .None}
	expression, expression_error := syntax.first_child(input.tree, values)
	if expression_error != .None {return false, .Invalid_Value}
	for ordinal := 0; expression != 0 && ordinal < member.declaration.collected.value_index; ordinal += 1 {
		expression, expression_error = syntax.next_sibling(input.tree, expression)
		if expression_error != .None {return false, .Invalid_Value}
	}
	if expression == 0 {return true, .None}
	name_node, name_error := syntax.node(input.tree, member.name)
	if name_error != .None {return false, .Invalid_Value}
	if input.diagnostics == nil {return false, retained_uncovered_node(input, report)}
	point := source.Span{name_node.span.file, name_node.span.start, name_node.span.start}
	diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM070", severity = .Error, primary = point,
		message = "A foreign variable declaration cannot have a default value",
	})
	if diagnostic_error != .None {return false, diagnostic_error}
	return false, .None
}
