package semantic

import "../syntax"

@(private="package")
retained_expr_partial :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	hash, hash_error := syntax.first_child(input.tree, input.node)
	if hash_error != .None || hash == 0 {return {}, .Invalid_Value}
	name, name_error := syntax.next_sibling(input.tree, hash)
	if name_error != .None || name == 0 {return {}, .Invalid_Value}
	value, value_error := syntax.next_sibling(input.tree, name)
	if value_error != .None || value == 0 {return {}, .Invalid_Value}
	extra, extra_error := syntax.next_sibling(input.tree, value)
	if extra_error != .None || extra != 0 {return {}, .Invalid_Value}
	nested := input
	nested.node = value
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return {}, check_error}
	if operand.mode != .Value || operand.type == 0 {return retained_expr_uncovered(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	base, base_error := retained_underlying_type(data.artifact, operand.type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	if info.kind != .Array && info.kind != .Slice && info.kind != .Struct {
		return retained_expr_uncovered(input, report)
	}
	operand.call_falls_through = false
	operand.provenance = {input.node, node.span}
	return operand, .None
}
