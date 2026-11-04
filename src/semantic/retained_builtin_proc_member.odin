package semantic

import "../syntax"
import "../target"

@(private="package")
retained_builtin_proc_member_type :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	type, error := retained_builtin_type_argument(input, id, report, first)
	if error != .None {return {}, error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, type, &path, 0) {return {}, retained_uncovered_builtin(input, id, report)}
	base, base_error := retained_underlying_type(data.artifact, type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	if info.kind != .Proc || !info.retained_proc {return {}, retained_uncovered_builtin(input, id, report)}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = second, 0
	index, index_error := check_retained_expression(nested, report)
	if index_error != .None {return {}, index_error}
	if index.mode != .Constant || index.type == 0 || index.exact == 0 || u64(index.exact) > u64(len(data.values)) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	class, class_error := retained_value_class(data.artifact, index.type)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class != .Integer || !target.valid_description(input.description) {return {}, retained_uncovered_builtin(input, id, report)}
	value := data.values[int(index.exact) - 1].value
	destination, destination_error := retained_exact_destination(input.description, .Int)
	if destination_error != .None {return {}, destination_error}
	digits: [32]u8
	_, convert_error := exact_convert(value, destination, digits[:], input.scratch)
	if convert_error == .Invalid_Kind || convert_error == .Invalid_Value || convert_error == .Overflow || convert_error == .Truncates {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if convert_error != .None {return {}, convert_error}
	scope := info.params if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Parameter_Type) else info.results
	count: u64
	for symbol in artifact.symbols {
		if symbol.scope != scope {continue}
		text := render_u64(count, digits[:])
		candidate := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}}
		match, compare_error := exact_compare(.Equal, value, candidate, input.scratch)
		if compare_error != .None {return {}, compare_error}
		if match {return Retained_Operand{mode = .Type, type = symbol.type, provenance = {input.node, node.span}}, .None}
		count += 1
	}
	return {}, retained_uncovered_builtin(input, id, report)
}
