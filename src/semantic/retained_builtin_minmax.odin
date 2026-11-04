package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_ordered_class :: proc(artifact: Artifact, type: Type_ID) -> (Retained_Value_Class, Error) {
	class, error := retained_value_class(artifact, type)
	if error != .Invalid_Kind {return class, error}
	underlying, underlying_error := retained_underlying_type(artifact, type)
	if underlying_error != .None {return {}, underlying_error}
	info, info_error := type_info(artifact, underlying)
	if info_error != .None {return {}, info_error}
	if info.kind != .Enum || !info.retained_enum || !info.enum_complete {return {}, .Invalid_Kind}
	base_class, base_error := retained_value_class(artifact, info.elem_a)
	if base_error != .None {return {}, base_error}
	if base_class != .Integer {return {}, .Invalid_Kind}
	return .Integer, .None
}

@(private="package")
retained_builtin_ordered :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID, count: int) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	name := "min" if id == Builtin_ID(Builtin_Kind.Min) else "max"
	is_clamp := id == Builtin_ID(Builtin_Kind.Clamp)
	if is_clamp {name = "clamp"}
	operands := make([]Retained_Operand, count, input.scratch)
	if operands == nil {return {}, .Allocation_Failed}
	defer delete(operands, input.scratch)
	all_constant := true
	arg := first
	for i in 0..<count {
		arg_node, node_error := syntax.node(input.tree, arg)
		if node_error != .None {return {}, .Invalid_Value}
		nested := input
		nested.node = arg
		nested.expected_type = 0
		operand: Retained_Operand
		error: Error
		if retained_is_expression(arg_node.kind) {
			operand, error = check_retained_expression(nested, report)
		} else if !is_clamp && i == 0 && arg_node.kind != .Named_Argument && arg_node.kind != .Spread_Argument {
			type: Type_ID
			type, error = retained_resolve_type(nested, report)
			operand = {mode = .Type, type = type, provenance = {arg, arg_node.span}}
		} else {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if error != .None {return {}, error}
		if operand.mode == .Invalid {
			if i == 0 {return {}, retained_uncovered_builtin(input, id, report)}
			operand.provenance = {input.node, node.span}
			return operand, .None
		}
		if i == 0 && operand.mode == .Type {
			if is_clamp {return {}, retained_uncovered_builtin(input, id, report)}
			return retained_builtin_type_limit(input, id, report, node, operand.type, count)
		}
		#partial switch operand.mode {
		case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
		     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		class, class_error := retained_builtin_ordered_class(data.artifact, operand.type)
		if class_error != .None && class_error != .Invalid_Kind {return {}, class_error}
		if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if class != .Integer && class != .Float && class != .String {
			original, original_error := retained_basic_info(data.artifact, operand.type)
			if original_error != .None || input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
			domain := retained_basic_spelling(original)
			if domain == "" {return {}, retained_uncovered_builtin(input, id, report)}
			buffer: [192]u8
			head := "Expected an ordered numeric type to '"
			if is_clamp {head = "Expected an ordered numeric or string type to '"}
			at := copy(buffer[:], head)
			at += copy(buffer[at:], name)
			at += copy(buffer[at:], "', got '")
			if len(domain) > len(buffer) - at - 1 {return {}, retained_uncovered_builtin(input, id, report)}
			at += copy(buffer[at:], domain)
			at += copy(buffer[at:], "'")
			primary := node.span
			if id == Builtin_ID(Builtin_Kind.Max) && i > 0 {primary = arg_node.span}
			finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = primary, message = string(buffer[:at])}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {
				return {}, diagnostic_error
			}
			return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
		}
		operands[i] = operand
		if operand.mode != .Constant {all_constant = false}
		if i == 0 && count == 1 {
			if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
			message := "Too few arguments for 'min', two or more are required"
			if id == Builtin_ID(Builtin_Kind.Max) {message = "Too few arguments for 'max', two or more are required"}
			finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = node.span, message = message}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {
				return {}, diagnostic_error
			}
			return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
		}
		next, next_error := syntax.next_sibling(input.tree, arg)
		if next_error != .None {return {}, .Invalid_Value}
		arg = next
	}
	if all_constant {
		result := operands[0]
		if result.exact == 0 || u64(result.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
		if is_clamp {
			for operand in operands[1:] {
				if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
			}
			low, low_error := exact_compare(.Less, data.values[int(result.exact) - 1].value, data.values[int(operands[1].exact) - 1].value, input.scratch)
			if low_error == .Invalid_Value || low_error == .Invalid_Kind {
				return {}, retained_uncovered_builtin(input, id, report)
			}
			if low_error != .None {return {}, low_error}
			if low {
				result = operands[1]
			} else {
				high, high_error := exact_compare(.Greater, data.values[int(result.exact) - 1].value, data.values[int(operands[2].exact) - 1].value, input.scratch)
				if high_error == .Invalid_Value || high_error == .Invalid_Kind {
					return {}, retained_uncovered_builtin(input, id, report)
				}
				if high_error != .None {return {}, high_error}
				if high {result = operands[2]}
			}
			result.symbol, result.builtin = 0, 0
			result.provenance = {input.node, node.span}
			return result, .None
		}
		op := Exact_Comparison.Less
		if id == Builtin_ID(Builtin_Kind.Max) {op = .Greater}
		for operand in operands[1:] {
			if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
			keep, compare_error := exact_compare(op, data.values[int(result.exact) - 1].value, data.values[int(operand.exact) - 1].value, input.scratch)
			if compare_error == .Invalid_Value || compare_error == .Invalid_Kind {
				return {}, retained_uncovered_builtin(input, id, report)
			}
			if compare_error != .None {return {}, compare_error}
			if !keep {result = operand}
		}
		result.symbol, result.builtin = 0, 0
		result.provenance = {input.node, node.span}
		return result, .None
	}
	target_type: Type_ID
	untyped_type: Type_ID
	typed_mismatch := false
	has_untyped := false
	different_untyped := false
	for operand in operands {
		class, class_error := retained_builtin_ordered_class(data.artifact, operand.type)
		if class_error != .None {return {}, class_error}
		if class != .Integer && class != .Float && class != .String {return {}, retained_uncovered_builtin(input, id, report)}
		basic, basic_error := retained_underlying_basic(data.artifact, operand.type)
		if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
		if basic_error == .Invalid_Kind || basic.untyped == .Invalid {
			if target_type == 0 {
				target_type = operand.type
			} else {
				same, same_error := types_equal(data.artifact, target_type, operand.type)
				if same_error != .None {return {}, same_error}
				if !same {typed_mismatch = true}
			}
		} else {
			has_untyped = true
			if untyped_type == 0 {
				untyped_type = operand.type
			} else {
				same, same_error := types_equal(data.artifact, untyped_type, operand.type)
				if same_error != .None {return {}, same_error}
				if !same {different_untyped = true}
			}
		}
	}
	if typed_mismatch {
		if different_untyped || input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		if has_untyped {
			for &operand in operands {
				basic, basic_error := retained_underlying_basic(data.artifact, operand.type)
				if basic_error == .Invalid_Kind {continue}
				if basic_error != .None {return {}, basic_error}
				if basic.untyped == .Invalid {continue}
				converted, convert_error := retained_convert_to_typed(input, operand, target_type)
				if convert_error == .Truncates {
					return retained_builtin_ordered_truncation(input, id, report, node, operand, target_type)
				}
				if convert_error == .Invalid_Value {
					return retained_builtin_ordered_invalid_conversion(input, id, report, node, operand, target_type)
				}
				if convert_error == .Invalid_Kind || convert_error == .Overflow {
					return {}, retained_uncovered_builtin(input, id, report)
				}
				if convert_error != .None {return {}, convert_error}
				operand = converted
			}
		}
		if is_clamp {
			buffer: [192]u8
			at := copy(buffer[:], "Mismatched types to 'clamp', ")
			for operand, i in operands {
				basic, basic_error := retained_basic_info(data.artifact, operand.type)
				if basic_error != .None {return {}, retained_uncovered_builtin(input, id, report)}
				spelling := retained_basic_spelling(basic)
				if spelling == "" || len(spelling) + 4 > len(buffer) - at {return {}, retained_uncovered_builtin(input, id, report)}
				if i != 0 {at += copy(buffer[at:], ", ")}
				at += copy(buffer[at:], "'")
				at += copy(buffer[at:], spelling)
				at += copy(buffer[at:], "'")
			}
			finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = node.span, message = string(buffer[:at])}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {
				return {}, diagnostic_error
			}
			return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
		}
		for i in 0..<count - 1 {
			same, same_error := types_equal(data.artifact, operands[i].type, operands[i + 1].type)
			if same_error != .None {return {}, same_error}
			if same {continue}
			left, left_error := retained_basic_info(data.artifact, operands[i].type)
			right, right_error := retained_basic_info(data.artifact, operands[i + 1].type)
			if left_error != .None || right_error != .None {return {}, retained_uncovered_builtin(input, id, report)}
			left_name, right_name := retained_basic_spelling(left), retained_basic_spelling(right)
			if left_name == "" || right_name == "" {return {}, retained_uncovered_builtin(input, id, report)}
			buffer: [192]u8
			at := copy(buffer[:], "Mismatched types to '")
			at += copy(buffer[at:], name)
			at += copy(buffer[at:], "', '")
			if len(left_name) + len(right_name) + 7 > len(buffer) - at {return {}, retained_uncovered_builtin(input, id, report)}
			at += copy(buffer[at:], left_name)
			at += copy(buffer[at:], "' vs '")
			at += copy(buffer[at:], right_name)
			at += copy(buffer[at:], "'")
			finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = operands[i].provenance.span, message = string(buffer[:at])}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {
				return {}, diagnostic_error
			}
			return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
		}
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if target_type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	for &operand in operands {
		basic, basic_error := retained_underlying_basic(data.artifact, operand.type)
		if basic_error == .Invalid_Kind {continue}
		if basic_error != .None {return {}, basic_error}
		if basic.untyped == .Invalid {continue}
		converted, convert_error := retained_convert_to_typed(input, operand, target_type)
		if convert_error == .Truncates {
			return retained_builtin_ordered_truncation(input, id, report, node, operand, target_type)
		}
		if convert_error == .Invalid_Value && !different_untyped {
			return retained_builtin_ordered_invalid_conversion(input, id, report, node, operand, target_type)
		}
		if convert_error == .Invalid_Kind || convert_error == .Invalid_Value ||
		   convert_error == .Overflow {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if convert_error != .None {return {}, convert_error}
		operand = converted
	}
	return Retained_Operand{mode = .Value, type = operands[0].type, provenance = {input.node, node.span}}, .None
}
