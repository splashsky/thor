package semantic

import "../syntax"

@(private="package")
retained_builtin_soa_unzip :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	argument, argument_error := syntax.node(input.tree, first)
	if argument_error != .None {return {}, .Invalid_Value}
	if !retained_is_expression(argument.kind) || argument.kind == .Named_Argument || argument.kind == .Spread_Argument {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	nested := input
	nested.node, nested.expected_type = first, 0
	_, pre_error := check_retained_expression(nested, report)
	if pre_error != .None {return {}, pre_error}
	value, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	#partial switch value.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	base, base_error := retained_underlying_type(data.artifact, value.type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	if info.kind != .Struct || !info.retained_soa || !info.retained_soa_slice {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	elements := make([dynamic]Tuple_Element, 0, 0, input.scratch)
	defer delete(elements)
	found_length := false
	for symbol in artifact.symbols {
		if symbol.scope != info.members {continue}
		if symbol.kind != .Variable || found_length {return {}, retained_uncovered_builtin(input, id, report)}
		if member_name(artifact, symbol) == "__$len" {
			found_length = true
			continue
		}
		field, field_error := type_info(data.artifact, symbol.type)
		if field_error != .None {return {}, field_error}
		if field.kind != .Multi_Pointer {return {}, retained_uncovered_builtin(input, id, report)}
		slice, slice_error := artifact_slice(data.artifact, field.elem_a)
		if slice_error != .None {return {}, slice_error}
		if reserve(&elements, len(elements) + 1) != nil {return {}, .Allocation_Failed}
		append(&elements, Tuple_Element{type = slice})
	}
	if !found_length || len(elements) < 2 {return {}, retained_uncovered_builtin(input, id, report)}
	tuple, tuple_error := artifact_tuple(data.artifact, elements[:])
	if tuple_error != .None {return {}, tuple_error}
	return Retained_Operand{mode = .Value, type = tuple, provenance = {input.node, node.span}}, .None
}
