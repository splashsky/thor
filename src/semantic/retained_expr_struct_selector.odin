package semantic

import "../syntax"

@(private="package")
retained_struct_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base_id: syntax.Node_ID, member_name: string) -> (Retained_Operand, Error) {
	nested := input
	nested.node = base_id
	nested.expected_type = 0
	base, check_error := check_retained_expression(nested, report)
	if check_error != .None {return {}, check_error}
	if base.mode == .Invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if (base.mode != .Value && base.mode != .Variable) || base.type == 0 {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	type, type_error := retained_underlying_type(data.artifact, base.type)
	if type_error != .None {return {}, type_error}
	info, info_error := type_info(data.artifact, type)
	if info_error != .None {return {}, info_error}
	indirect := info.kind == .Pointer
	if indirect {
		type, type_error = retained_underlying_type(data.artifact, info.elem_a)
		if type_error != .None {return {}, type_error}
		info, info_error = type_info(data.artifact, type)
		if info_error != .None {return {}, info_error}
	}
	if info.kind != .Struct || !info.retained_struct || info.members == 0 {
		return retained_expr_uncovered(input, report)
	}
	symbol, lookup_error := lookup_name(data.artifact, info.members, member_name)
	if lookup_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if lookup_error != .None {return {}, lookup_error}
	field, field_error := symbol_info(data.artifact, symbol)
	if field_error != .None {return {}, field_error}
	if field.scope != info.members || field.kind != .Variable || field.type == 0 || field.private {
		return retained_expr_uncovered(input, report)
	}
	mode := Addressing_Mode.Value
	if indirect || base.mode == .Variable {mode = .Variable}
	return {mode = mode, type = field.type, symbol = symbol, provenance = {input.node, node.span}}, .None
}
