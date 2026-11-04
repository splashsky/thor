package semantic

import "../syntax"

@(private="package", require_results)
retained_generic_concrete_any_int :: proc(input: Retained_Check_Input, type_node: syntax.Node_ID, bindings: []Retained_Polymorphic_Syntax_Binding = nil) -> (bool, Error) {
	polymorphic, polymorphic_error := retained_generic_call_polymorphic_count(input, type_node)
	if polymorphic_error != .None {return false, polymorphic_error}
	if polymorphic != 0 {return false, .None}
	inner, node, shape_error := retained_builtin_unparen(input.tree, type_node)
	if shape_error != .None {return false, shape_error}
	if node.kind == .Identifier_Expression {
		name, name_error := retained_generic_syntax_identifier(input, inner)
		if name_error != .None {return false, name_error}
		for binding in bindings {
			if binding.name == name {return false, .None}
		}
		for binding in input.polymorphic_bindings {
			if binding.name == name {return false, .None}
		}
	}
	type_input := input
	type_input.node, type_input.diagnostics = type_node, nil
	local_report: Uncovered_Report
	type, type_error := retained_resolve_type(type_input, &local_report)
	if type_error == .Uncovered_Construct || type_error == .Unresolved {return false, .None}
	if type_error != .None {return false, type_error}
	return is_any_int_parameter_type((^Retained_Checker_Data)(input.checker).artifact, type)
}
