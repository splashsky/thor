package semantic

import "../source"
import "../syntax"

@(private="package")
retained_builtin_expand_callee :: proc(input: Retained_Check_Input, callee: syntax.Node_ID) -> bool {
	node, error := syntax.node(input.tree, callee)
	if error != .None || node.kind != .Identifier_Expression {return false}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
		return false
	}
	return view.text[int(node.span.start):int(node.span.end)] != "expand_to_tuple"
}

@(private="package")
retained_builtin_expand :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: Retained_Operand) -> (Retained_Operand, Error) {
	#partial switch operand.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	base, base_error := retained_underlying_type(data.artifact, operand.type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	element: Type_ID
	if info.kind == .Array && info.count == 1 {
		element = info.elem_a
	} else if info.kind == .Struct && info.retained_struct {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		count := 0
		for symbol in artifact.symbols {
			if symbol.scope != info.members || symbol.kind != .Variable {continue}
			element = symbol.type
			count += 1
		}
		if count != 1 {return {}, retained_uncovered_builtin(input, id, report)}
	} else {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if element == 0 {return {}, .Invalid_Type}
	return Retained_Operand{mode = .Value, type = element, provenance = {input.node, node.span}}, .None
}
