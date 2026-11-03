package semantic

import "../syntax"

@(private="package")
retained_builtin_compress :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID, count: int) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	operands := make([]Retained_Operand, count, input.scratch)
	if operands == nil {return {}, .Allocation_Failed}
	defer delete(operands, input.scratch)
	nested := input
	nested.expected_type = 0
	arg := first
	for index := -1; index < count; index += 1 {
		arg_node, arg_error := syntax.node(input.tree, arg)
		if arg_error != .None {return {}, .Invalid_Value}
		if !retained_is_expression(arg_node.kind) ||
		   arg_node.kind == .Named_Argument || arg_node.kind == .Spread_Argument {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		nested.node = arg
		operand, error := check_retained_expression(nested, report)
		if error != .None {return {}, error}
		if operand.type == 0 || operand.mode == .Invalid || operand.mode == .Type ||
		   operand.mode == .No_Value || operand.mode == .Builtin || operand.mode == .Procedure_Group {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		base, base_error := retained_underlying_type(data.artifact, operand.type)
		if base_error != .None {return {}, base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		#partial switch info.kind {
		case .Boolean, .Integer, .Float, .Pointer, .Multi_Pointer, .Slice, .Array,
		     .Map, .Matrix, .Struct, .Union, .Enum, .Bit_Set, .String, .Any,
		     .CString, .Raw_Pointer, .Typeid, .Proc, .Basic, .Dynamic_Array,
		     .Bit_Field, .SIMD:
		case:
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if index >= 0 {
			operands[index] = operand
			next, next_error := syntax.next_sibling(input.tree, arg)
			if next_error != .None {return {}, .Invalid_Value}
			arg = next
		}
	}
	if count == 1 {
		result := operands[0]
		result.provenance = {input.node, node.span}
		return result, .None
	}
	if input.expected_type != 0 {
		hint, error := retained_underlying_type(data.artifact, input.expected_type)
		if error != .None {return {}, error}
		info, info_error := type_info(data.artifact, hint)
		if info_error != .None {return {}, info_error}
		if info.kind == .Struct {return {}, retained_uncovered_builtin(input, id, report)}
		if info.kind == .Array && info.count == u64(count) {
			element, element_error := retained_underlying_type(data.artifact, info.elem_a)
			if element_error != .None {return {}, element_error}
			element_info, element_info_error := type_info(data.artifact, element)
			if element_info_error != .None {return {}, element_info_error}
			if element_info.kind == .Any ||
			   element_info.kind == .Basic && element_info.basic.typed == .Any {
				return {}, retained_uncovered_builtin(input, id, report)
			}
			for operand in operands {
				assignable, assign_error := retained_is_assignable_to(input, operand, info.elem_a, false)
				if assign_error == .Invalid_Kind || !assignable && assign_error == .None {
					return {}, retained_uncovered_builtin(input, id, report)
				}
				if assign_error != .None {return {}, assign_error}
			}
			return Retained_Operand{mode = .Value, type = input.expected_type, provenance = {input.node, node.span}}, .None
		}
	}
	for operand in operands[1:] {
		same, error := types_equal(data.artifact, operands[0].type, operand.type)
		if error != .None {return {}, error}
		if !same {return {}, retained_uncovered_builtin(input, id, report)}
	}
	element, error := retained_default_type(data.artifact, operands[0].type)
	if error != .None {return {}, error}
	basic, basic_error := retained_basic_info(data.artifact, element)
	if basic_error == .None && basic.untyped != .Invalid {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
	result, result_error := artifact_array(data.artifact, element, u64(count))
	if result_error != .None {return {}, result_error}
	return Retained_Operand{mode = .Value, type = result, provenance = {input.node, node.span}}, .None
}
