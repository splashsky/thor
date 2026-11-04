package semantic

import "../source"
import "../syntax"

@(private="package")
retained_builtin_soa_zip :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID, count: int) -> (Retained_Operand, Error) {
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return {}, .Invalid_Value}
	names := make([]string, count, input.scratch)
	types := make([]Type_ID, count, input.scratch)
	if names == nil || types == nil {
		if names != nil {delete(names, input.scratch)}
		if types != nil {delete(types, input.scratch)}
		return {}, .Allocation_Failed
	}
	defer delete(names, input.scratch)
	defer delete(types, input.scratch)
	data := (^Retained_Checker_Data)(input.checker)
	first_node, first_error := syntax.node(input.tree, first)
	if first_error != .None {return {}, .Invalid_Value}
	named := first_node.kind == .Named_Argument
	arg := first
	for index in 0..<count {
		argument, argument_error := syntax.node(input.tree, arg)
		if argument_error != .None {return {}, .Invalid_Value}
		if named != (argument.kind == .Named_Argument) {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		value_id := arg
		if named {
			name_id, name_error := syntax.first_child(input.tree, arg)
			if name_error != .None || name_id == 0 {return {}, .Invalid_Value}
			op_id, op_error := syntax.next_sibling(input.tree, name_id)
			if op_error != .None || op_id == 0 {return {}, .Invalid_Value}
			value, value_error := syntax.next_sibling(input.tree, op_id)
			if value_error != .None || value == 0 {return {}, .Invalid_Value}
			value_id = value
			next, next_error := syntax.next_sibling(input.tree, value_id)
			if next_error != .None || next != 0 {return {}, .Invalid_Value}
			name_node, name_node_error := syntax.node(input.tree, name_id)
			operator, operator_error := syntax.node(input.tree, op_id)
			value_node, value_node_error := syntax.node(input.tree, value_id)
			if name_node_error != .None || operator_error != .None || value_node_error != .None ||
			   operator.kind != .Operator || u64(operator.tokens.end) != u64(operator.tokens.start) + 1 {
				return {}, .Invalid_Value
			}
			token, token_error := syntax.token(input.tree, operator.tokens.start)
			if token_error != .None || token.kind != .Assign {return {}, .Invalid_Value}
			if name_node.kind != .Identifier_Expression || !retained_is_expression(value_node.kind) {
				return {}, retained_uncovered_builtin(input, id, report)
			}
			if name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
				return {}, .Invalid_Value
			}
			name := view.text[int(name_node.span.start):int(name_node.span.end)]
			if name == "" || name == "_" {return {}, retained_uncovered_builtin(input, id, report)}
			for previous in names[:index] {
				if previous == name {return {}, retained_uncovered_builtin(input, id, report)}
			}
			names[index] = name
		} else if !retained_is_expression(argument.kind) {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		nested := input
		nested.node, nested.expected_type = value_id, 0
		value, error := check_retained_expression(nested, report)
		if error != .None {return {}, error}
		#partial switch value.mode {
		case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
		     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		base, base_error := retained_underlying_type(data.artifact, value.type)
		if base_error != .None {return {}, base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		if info.kind != .Slice {return {}, retained_uncovered_builtin(input, id, report)}
		types[index] = info.elem_a
		next, next_error := syntax.next_sibling(input.tree, arg)
		if next_error != .None {return {}, .Invalid_Value}
		arg = next
	}
	element: Type_ID
	if input.expected_type != 0 {
		hint, hint_error := retained_underlying_type(data.artifact, input.expected_type)
		if hint_error != .None {return {}, hint_error}
		info, info_error := type_info(data.artifact, hint)
		if info_error != .None {return {}, info_error}
		if info.kind == .Struct && info.retained_soa && info.retained_soa_slice {
			base, base_error := retained_underlying_type(data.artifact, info.elem_a)
			if base_error != .None {return {}, base_error}
			record, record_error := type_info(data.artifact, base)
			if record_error != .None {return {}, record_error}
			if record.kind == .Struct && record.retained_struct && !record.retained_soa {
				artifact, artifact_error := artifact_data(data.artifact)
				if artifact_error != .None {return {}, artifact_error}
				matches, fields := 0, 0
				for symbol in artifact.symbols {
					if symbol.scope != record.members {continue}
					if symbol.kind != .Variable {return {}, retained_uncovered_builtin(input, id, report)}
					if named {
						for name, index in names {
							if member_name(artifact, symbol) != name {continue}
							same, same_error := types_equal(data.artifact, symbol.type, types[index])
							if same_error != .None {return {}, same_error}
							if same {matches += 1}
						}
					} else if fields < count {
						same, same_error := types_equal(data.artifact, symbol.type, types[fields])
						if same_error != .None {return {}, same_error}
						if same {matches += 1}
					}
					fields += 1
				}
				if fields == count && matches == count {element = info.elem_a}
			}
		}
	}
	if element == 0 {
		scope, scope_error := artifact_scope(data.artifact, 0, .Block)
		if scope_error != .None {return {}, scope_error}
		for name, index in names {
			buffer: [33]u8
			field_name := name
			if !named {
				at := len(buffer)
				n := u64(index)
				for {
					at -= 1
					buffer[at] = u8(n % 10) + '0'
					n /= 10
					if n == 0 {break}
				}
				at -= 1
				buffer[at] = '_'
				field_name = string(buffer[at:])
			}
			_, symbol_error := artifact_symbol(data.artifact, field_name, scope, .Variable, types[index], false, {})
			if symbol_error != .None {return {}, symbol_error}
		}
		created, error := retained_struct_type(data.artifact, scope)
		if error != .None {return {}, error}
		element = created
	}
	result, result_error := retained_soa_type(data.artifact, element, 0, true, input.scratch)
	if result_error == .Invalid_Kind || result_error == .Invalid_Value {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if result_error != .None {return {}, result_error}
	return Retained_Operand{mode = .Value, type = result, provenance = {input.node, node.span}}, .None
}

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
	last := Symbol_ID(0)
	for symbol, i in artifact.symbols {
		if symbol.scope == info.members {last = Symbol_ID(i + 1)}
	}
	found_length := false
	for symbol, i in artifact.symbols {
		if symbol.scope != info.members {continue}
		if symbol.kind != .Variable || found_length {return {}, retained_uncovered_builtin(input, id, report)}
		if Symbol_ID(i + 1) == last {
			if member_name(artifact, symbol) != "__$len" || !symbol.soa_metadata {
				return {}, retained_uncovered_builtin(input, id, report)
			}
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
