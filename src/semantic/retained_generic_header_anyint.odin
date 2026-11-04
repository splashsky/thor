package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_generic_any_int_header_type :: proc(input: Retained_Check_Input, id: syntax.Node_ID, header: ^Retained_Generic_Header) -> (string, bool, Error) {
	inner, node, error := retained_builtin_unparen(input.tree, id)
	if error != .None {return "", false, error}
	name_id := inner
	if node.kind == .Polymorphic_Type {
		operator, operator_error := syntax.first_child(input.tree, inner)
		if operator_error != .None || operator == 0 {return "", false, .Invalid_Value}
		name, name_error := syntax.next_sibling(input.tree, operator)
		if name_error != .None || name == 0 {return "", false, .Invalid_Value}
		name_id = name
	} else if node.kind != .Identifier_Expression {
		return "", false, .None
	}
	name_node, name_error := syntax.node(input.tree, name_id)
	view, view_error := source.view(input.snapshot)
	if name_error != .None || view_error != .None || source.validate_span(input.snapshot, name_node.span) != .None {
		return "", false, .Invalid_Value
	}
	name := view.text[int(name_node.span.start):int(name_node.span.end)]
	for previous in header.names {
		if previous.name == name && previous.type_parameter {return name, true, .None}
	}
	return "", false, .None
}
