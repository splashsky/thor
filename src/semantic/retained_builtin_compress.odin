package semantic

import "../syntax"

@(private="package")
retained_builtin_compress :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID, count: int) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	operands := make([dynamic]Retained_Operand, 0, 0, input.scratch)
	defer delete(operands)
	nested := input
	nested.expected_type = 0
	arg := first
	first_tuple := false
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
		   operand.mode == .No_Value || operand.mode == .Builtin || operand.mode == .Procedure_Group || operand.mode == .Generic_Record {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		base, base_error := retained_underlying_type(data.artifact, operand.type)
		if base_error != .None {return {}, base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		#partial switch info.kind {
		case .Boolean, .Integer, .Float, .Pointer, .Multi_Pointer, .Slice, .Array,
		     .Map, .Matrix, .Struct, .Union, .Enum, .Bit_Set, .String, .Any,
		     .CString, .Raw_Pointer, .Typeid, .Proc, .Basic, .Dynamic_Array, .Tuple,
		     .Bit_Field, .SIMD:
		case:
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if index >= 0 {
			if info.kind == .Tuple {
				if operand.mode != .Value {return {}, retained_uncovered_builtin(input, id, report)}
				tuple_size, tuple_error := tuple_count(data.artifact, base)
				if tuple_error != .None {return {}, tuple_error}
				if tuple_size < 2 {return {}, retained_uncovered_builtin(input, id, report)}
				if len(operands) > max(int) - tuple_size {return {}, .Too_Large}
				if reserve(&operands, len(operands) + tuple_size) != nil {return {}, .Allocation_Failed}
				if index == 0 {first_tuple = true}
				for i in 0..<tuple_size {
					element, element_error := tuple_element(data.artifact, base, i)
					if element_error != .None {return {}, element_error}
					append(&operands, Retained_Operand{mode = .Value, type = element, provenance = operand.provenance})
				}
			} else {
				if reserve(&operands, len(operands) + 1) != nil {return {}, .Allocation_Failed}
				append(&operands, operand)
			}
			next, next_error := syntax.next_sibling(input.tree, arg)
			if next_error != .None {return {}, .Invalid_Value}
			arg = next
		}
	}
	if len(operands) == 1 {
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
		if info.kind == .Array && info.count == u64(len(operands)) {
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
	same_types := !first_tuple
	if same_types {
		for operand in operands[1:] {
			same, error := types_equal(data.artifact, operands[0].type, operand.type)
			if error != .None {return {}, error}
			if !same {same_types = false; break}
		}
	}
	if !same_types {return retained_builtin_compress_struct(input, id, report, node, operands[:])}
	element, error := retained_default_type(data.artifact, operands[0].type)
	if error != .None {return {}, error}
	basic, basic_error := retained_basic_info(data.artifact, element)
	if basic_error == .None && basic.untyped != .Invalid {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
	result, result_error := artifact_array(data.artifact, element, u64(len(operands)))
	if result_error != .None {return {}, result_error}
	return Retained_Operand{mode = .Value, type = result, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_builtin_compress_struct :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operands: []Retained_Operand) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, 0, .Block)
	if scope_error != .None {return {}, scope_error}
	for operand, index in operands {
		type, type_error := retained_default_type(data.artifact, operand.type)
		if type_error != .None {return {}, type_error}
		basic, basic_error := retained_basic_info(data.artifact, type)
		if basic_error == .None && basic.untyped != .Invalid {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
		digits: [32]u8
		at := len(digits)
		n := u64(index)
		for {
			at -= 1
			digits[at] = u8(n % 10) + '0'
			n /= 10
			if n == 0 {break}
		}
		name: [33]u8
		name[0] = 'v'
		length := 1 + copy(name[1:], digits[at:])
		_, symbol_error := artifact_symbol(data.artifact, string(name[:length]), scope, .Variable, type, false, {})
		if symbol_error != .None {return {}, symbol_error}
	}
	result, result_error := retained_struct_type(data.artifact, scope)
	if result_error != .None {return {}, result_error}
	return Retained_Operand{mode = .Value, type = result, provenance = {input.node, node.span}}, .None
}
