package semantic

import "../syntax"
import "../target"

@(private="package")
retained_builtin_complex :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	operands: [4]Retained_Operand
	arg := first
	for i in 0..<2 {
		arg_node, node_error := syntax.node(input.tree, arg)
		if node_error != .None {return {}, .Invalid_Value}
		if !retained_is_expression(arg_node.kind) {return {}, retained_uncovered_builtin(input, id, report)}
		nested := input
		nested.node, nested.expected_type = arg, 0
		operand, error := check_retained_expression(nested, report)
		if error != .None {return {}, error}
		if operand.mode == .Invalid {
			if i == 0 {return {}, retained_uncovered_builtin(input, id, report)}
			operand.provenance = {input.node, node.span}
			return operand, .None
		}
		#partial switch operand.mode {
		case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
		     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		operands[i] = operand
		next, sibling_error := syntax.next_sibling(input.tree, arg)
		if sibling_error != .None {return {}, .Invalid_Value}
		arg = next
	}
	return retained_builtin_numeric_components(input, id, report, node, operands, 2)
}

@(private="package")
retained_builtin_numeric_components :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, arguments: [4]Retained_Operand, count: int) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	operands := arguments
	quaternion := count == 4
	typed: Type_ID
	for i in 0..<count {
		class, class_error := retained_value_class(data.artifact, operands[i].type)
		if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if class_error != .None {return {}, class_error}
		if class != .Integer && class != .Float {return {}, retained_uncovered_builtin(input, id, report)}
		basic, basic_error := retained_underlying_basic(data.artifact, operands[i].type)
		if basic_error != .None {return {}, basic_error}
		if typed == 0 && basic.untyped == .Invalid {typed = operands[i].type}
	}
	for i in 0..<count {
		source, source_error := retained_underlying_basic(data.artifact, operands[i].type)
		if source_error != .None {return {}, source_error}
		if source.untyped == .Invalid || typed == 0 {continue}
		converted, convert_error := retained_convert_to_typed(input, operands[i], typed)
		if convert_error == .Invalid_Kind || convert_error == .Invalid_Value ||
		   convert_error == .Overflow || convert_error == .Truncates {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if convert_error != .None {return {}, convert_error}
		operands[i] = converted
	}
	result := Retained_Operand{mode = .Value, provenance = {input.node, node.span}}
	untyped := false
	result_kind: target.Basic_Kind
	all_constant := true
	for operand in operands[:count] {
		if operand.mode != .Constant {all_constant = false}
	}
	if all_constant {
		parts: [4]Exact_Scalar
		for operand, i in operands[:count] {
			if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
			value, convert_error := exact_convert(data.values[int(operand.exact) - 1].value, {kind = .Float, size_bytes = 8}, nil, input.scratch)
			if convert_error == .Invalid_Kind || convert_error == .Invalid_Value || convert_error == .Overflow {
				return {}, retained_uncovered_builtin(input, id, report)
			}
			if convert_error != .None {return {}, convert_error}
			part := i
			if quaternion {part = 0 if i == 3 else i + 1}
			parts[part] = value.components[0]
		}
		error: Error
		kind := Exact_Kind.Quaternion if quaternion else Exact_Kind.Complex
		result.exact, error = retained_store_exact(data, 0, {kind = kind, components = parts})
		if error != .None {return {}, error}
		result.mode = .Constant
		untyped = true
	} else {
		for i in 1..<count {
			same, same_error := types_equal(data.artifact, operands[0].type, operands[i].type)
			if same_error != .None {return {}, same_error}
			if !same {return {}, retained_uncovered_builtin(input, id, report)}
		}
		basic, basic_error := retained_underlying_basic(data.artifact, operands[0].type)
		if basic_error != .None {return {}, basic_error}
		#partial switch basic.typed {
		case .F16: result_kind = .Quaternion64 if quaternion else .Complex32
		case .F32: result_kind = .Quaternion128 if quaternion else .Complex64
		case .F64: result_kind = .Quaternion256 if quaternion else .Complex128
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
	}
	result_error: Error
	if untyped {
		result.type, result_error = retained_untyped_basic(data.artifact, .Quaternion if quaternion else .Complex)
	} else {
		result.type, result_error = retained_typed_basic(data.artifact, result_kind)
	}
	if result_error != .None {return {}, result_error}
	if input.expected_type != 0 {
		hint, hint_error := retained_underlying_basic(data.artifact, input.expected_type)
		if hint_error != .None && hint_error != .Invalid_Kind {return {}, hint_error}
		if hint_error == .None {
			is_complex := hint.typed == .Complex32 || hint.typed == .Complex64 || hint.typed == .Complex128
			is_quaternion := hint.typed == .Quaternion64 || hint.typed == .Quaternion128 || hint.typed == .Quaternion256
			if (quaternion && is_quaternion || !quaternion && is_complex) &&
			   (untyped || hint.typed == result_kind) {result.type = input.expected_type}
		}
	}
	return result, .None
}
