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
	result_type: Type_ID
	result_error: Error
	if info.kind == .Array {
		if info.count == 1 {
			element = info.elem_a
		} else if info.count == 0 {
			return {}, retained_uncovered_builtin(input, id, report)
		} else {
			if info.count > u64(max(int)) {return {}, .Too_Large}
			elements := make([]Tuple_Element, int(info.count), input.scratch)
			if elements == nil {return {}, .Allocation_Failed}
			defer delete(elements, input.scratch)
			for &part in elements {part.type = info.elem_a}
			result_type, result_error = artifact_tuple(data.artifact, elements)
			if result_error != .None {return {}, result_error}
		}
	} else if info.kind == .Struct && info.retained_struct {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		count := 0
		name_bytes := 0
		for symbol, index in artifact.symbols {
			if symbol.scope != info.members || symbol.kind != .Variable {continue}
			element = symbol.type
			count += 1
			name, name_error := symbol_name(data.artifact, Symbol_ID(index + 1))
			if name_error != .None {return {}, name_error}
			if name == "_" {continue}
			if len(name) > max(int) - name_bytes {return {}, .Too_Large}
			name_bytes += len(name)
		}
		if count == 0 {return {}, retained_uncovered_builtin(input, id, report)}
		if count > 1 {
			elements := make([]Tuple_Element, count, input.scratch)
			if elements == nil {return {}, .Allocation_Failed}
			defer delete(elements, input.scratch)
			names: []u8
			if name_bytes > 0 {
				names = make([]u8, name_bytes, input.scratch)
				if names == nil {return {}, .Allocation_Failed}
			}
			defer delete(names, input.scratch)
			offset, field := 0, 0
			for symbol, index in artifact.symbols {
				if symbol.scope != info.members || symbol.kind != .Variable {continue}
				name, name_error := symbol_name(data.artifact, Symbol_ID(index + 1))
				if name_error != .None {return {}, name_error}
				if name == "_" {name = ""}
				start := offset
				offset += copy(names[offset:], name)
				elements[field] = {type = symbol.type, name = string(names[start:offset])}
				field += 1
			}
			result_type, result_error = artifact_tuple(data.artifact, elements)
			if result_error != .None {return {}, result_error}
		}
	} else {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if result_type == 0 {result_type = element}
	if result_type == 0 {return {}, .Invalid_Type}
	return Retained_Operand{mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
}
