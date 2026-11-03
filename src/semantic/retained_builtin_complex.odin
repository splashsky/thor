package semantic

import "../syntax"
import "../target"

@(private="package")
retained_builtin_complex :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	operands: [2]Retained_Operand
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
	for i in 0..<2 {
		class, class_error := retained_value_class(data.artifact, operands[i].type)
		if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if class_error != .None {return {}, class_error}
		if class != .Integer && class != .Float {return {}, retained_uncovered_builtin(input, id, report)}
	}
	for i in 0..<2 {
		source, source_error := retained_underlying_basic(data.artifact, operands[i].type)
		target, target_error := retained_underlying_basic(data.artifact, operands[1 - i].type)
		if source_error != .None {return {}, source_error}
		if target_error != .None {return {}, target_error}
		if source.untyped == .Invalid || target.untyped != .Invalid {continue}
		converted, convert_error := retained_convert_to_typed(input, operands[i], operands[1 - i].type)
		if convert_error == .Invalid_Kind || convert_error == .Invalid_Value ||
		   convert_error == .Overflow || convert_error == .Truncates {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if convert_error != .None {return {}, convert_error}
		operands[i] = converted
	}
	result := Retained_Operand{mode = .Value, provenance = {input.node, node.span}}
	untyped := false
	complex_kind: target.Basic_Kind
	if operands[0].mode == .Constant && operands[1].mode == .Constant {
		parts: [4]Exact_Scalar
		for operand, i in operands {
			if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
			value, convert_error := exact_convert(data.values[int(operand.exact) - 1].value, {kind = .Float, size_bytes = 8}, nil, input.scratch)
			if convert_error == .Invalid_Kind || convert_error == .Invalid_Value || convert_error == .Overflow {
				return {}, retained_uncovered_builtin(input, id, report)
			}
			if convert_error != .None {return {}, convert_error}
			parts[i] = value.components[0]
		}
		error: Error
		result.exact, error = retained_store_exact(data, 0, {kind = .Complex, components = parts})
		if error != .None {return {}, error}
		result.mode = .Constant
		untyped = true
	} else {
		same, same_error := types_equal(data.artifact, operands[0].type, operands[1].type)
		if same_error != .None {return {}, same_error}
		if !same {return {}, retained_uncovered_builtin(input, id, report)}
		basic, basic_error := retained_underlying_basic(data.artifact, operands[0].type)
		if basic_error != .None {return {}, basic_error}
		#partial switch basic.typed {
		case .F16: complex_kind = .Complex32
		case .F32: complex_kind = .Complex64
		case .F64: complex_kind = .Complex128
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
	}
	result_error: Error
	if untyped {
		result.type, result_error = retained_untyped_basic(data.artifact, .Complex)
	} else {
		result.type, result_error = retained_typed_basic(data.artifact, complex_kind)
	}
	if result_error != .None {return {}, result_error}
	if input.expected_type != 0 {
		hint, hint_error := retained_underlying_basic(data.artifact, input.expected_type)
		if hint_error != .None && hint_error != .Invalid_Kind {return {}, hint_error}
		if hint_error == .None {
			#partial switch hint.typed {
			case .Complex32, .Complex64, .Complex128:
				if untyped || hint.typed == complex_kind {result.type = input.expected_type}
			}
		}
	}
	return result, .None
}
