package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_builtin_swizzle_finding :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, at: source.Span, text: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = at, message = text}
	error := retained_record_diagnostic(input.diagnostics, finding)
	if error != .None {return {}, error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_builtin_swizzle :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID, count: int) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	arg_node, node_error := syntax.node(input.tree, first)
	if node_error != .None {return {}, .Invalid_Value}
	if !retained_is_expression(arg_node.kind) {return {}, retained_uncovered_builtin(input, id, report)}
	nested := input
	nested.node, nested.expected_type = first, 0
	operand, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	if operand.mode == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	#partial switch operand.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	underlying, underlying_error := retained_underlying_type(data.artifact, operand.type)
	if underlying_error != .None {return {}, underlying_error}
	info, info_error := type_info(data.artifact, underlying)
	if info_error != .None {return {}, info_error}
	if info.kind != .Array && info.kind != .SIMD {return {}, retained_uncovered_builtin(input, id, report)}

	arg, sibling_error := syntax.next_sibling(input.tree, first)
	if sibling_error != .None {return {}, .Invalid_Value}
	zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
	digits: [32]u8
	bound := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = render_u64(info.count, digits[:])}, {}, {}, {}}}
	for _ in 1..<count {
		index_node, index_error := syntax.node(input.tree, arg)
		if index_error != .None {return {}, .Invalid_Value}
		if !retained_is_expression(index_node.kind) {return {}, retained_uncovered_builtin(input, id, report)}
		nested.node = arg
		index, check_error := check_retained_expression(nested, report)
		if check_error != .None {return {}, check_error}
		if index.mode == .Invalid {
			index.provenance = {input.node, node.span}
			return index, .None
		}
		#partial switch index.mode {
		case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
		     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		class, class_error := retained_value_class(data.artifact, index.type)
		if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if class_error != .None {return {}, class_error}
		if class != .Integer || index.mode != .Constant {
			return retained_builtin_swizzle_finding(input, id, report, node, index_node.span, "Indices to 'swizzle' must be constant integers")
		}
		if index.exact == 0 || u64(index.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
		value := data.values[int(index.exact) - 1].value
		negative, negative_error := exact_compare(.Less, value, zero, input.scratch)
		if negative_error != .None {return {}, negative_error}
		if negative {
			return retained_builtin_swizzle_finding(input, id, report, node, index_node.span, "Negative 'swizzle' index")
		}
		in_range, range_error := exact_compare(.Less, value, bound, input.scratch)
		if range_error != .None {return {}, range_error}
		if !in_range {
			return retained_builtin_swizzle_finding(input, id, report, node, index_node.span, "'swizzle' index exceeds length")
		}
		arg, sibling_error = syntax.next_sibling(input.tree, arg)
		if sibling_error != .None {return {}, .Invalid_Value}
	}
	if count < 3 {
		message := "Not enough 'swizzle' indices, 0 < 2"
		if count == 2 {message = "Not enough 'swizzle' indices, 1 < 2"}
		return retained_builtin_swizzle_finding(input, id, report, node, node.span, message)
	}
	if info.kind == .SIMD {
		length := u64(count - 1)
		prefix := ""
		if length & (length - 1) != 0 {
			prefix = "'swizzle' with a #simd vector must have a power of two arguments, got "
		} else {
			type, type_error := retained_simd_type(data.artifact, info.elem_a, length)
			if type_error == .None {
				return Retained_Operand{mode = .Value, type = type, provenance = {input.node, node.span}}, .None
			}
			if type_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
			if type_error != .Invalid_Value {return {}, type_error}
			prefix = "'swizzle' constructs a #simd vector beyond the maximum element count of 64, got "
		}
		buffer: [192]u8
		at := copy(buffer[:], prefix)
		at += copy(buffer[at:], render_u64(length, digits[:]))
		return retained_builtin_swizzle_finding(input, id, report, node, node.span, string(buffer[:at]))
	}
	result_type: Type_ID
	if input.expected_type != 0 {
		hint, hint_error := retained_underlying_type(data.artifact, input.expected_type)
		if hint_error != .None {return {}, hint_error}
		hint_info, hint_info_error := type_info(data.artifact, hint)
		if hint_info_error != .None {return {}, hint_info_error}
		if hint_info.kind == .Array && hint_info.count == u64(count - 1) {
			same, same_error := types_equal(data.artifact, info.elem_a, hint_info.elem_a)
			if same_error != .None {return {}, same_error}
			if same {result_type = input.expected_type}
		}
	}
	if result_type == 0 {
		if info.count == u64(count - 1) {
			result_type = operand.type
		} else {
			result_type, error = artifact_array(data.artifact, info.elem_a, u64(count - 1))
			if error != .None {return {}, error}
		}
	}
	mode := Addressing_Mode.Swizzle_Value
	if operand.mode == .Variable {mode = .Swizzle_Variable}
	return Retained_Operand{mode = mode, type = result_type, provenance = {input.node, node.span}}, .None
}
