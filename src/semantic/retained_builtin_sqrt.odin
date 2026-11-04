package semantic

import "../syntax"

@(private="package")
retained_sqrt_positive_float :: proc(value: f64) -> (f64, bool) {
	bits := transmute(u64)value
	magnitude := bits & 0x7fffffffffffffff
	if magnitude == 0 {return value, true}
	if bits >> 63 != 0 {return 0, false}
	exponent := int((bits >> 52) & 0x7ff)
	fraction := bits & 0xfffffffffffff
	if exponent == 0x7ff {
		if fraction == 0 {return value, true}
		return 0, false
	}
	mantissa := fraction
	power := exponent - 1023
	if exponent == 0 {
		power = -1022
		for mantissa < u64(1) << 52 {
			mantissa <<= 1
			power -= 1
		}
	} else {
		mantissa |= u64(1) << 52
	}
	if power % 2 != 0 {mantissa <<= 1; power -= 1}
	// Extract the integer square root of mantissa * 2^52, then round.
	root, remainder: u64
	for index := 52; index >= 0; index -= 1 {
		pair: u64
		if index >= 26 {pair = (mantissa >> uint(2 * index - 52)) & 3}
		remainder = (remainder << 2) | pair
		trial := (root << 2) | 1
		root <<= 1
		if remainder >= trial {remainder -= trial; root |= 1}
	}
	if remainder > root {root += 1}
	power = power / 2 + 1023
	if root == u64(1) << 53 {root >>= 1; power += 1}
	return transmute(f64)((u64(power) << 52) | (root & 0xfffffffffffff)), true
}

@(private="package")
retained_builtin_sqrt :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	nested := input
	nested.node, nested.expected_type = first, 0
	prechecked, first_error := check_retained_expression(nested, report)
	if first_error != .None {return {}, first_error}
	if prechecked.mode == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	value, value_error := check_retained_expression(nested, report)
	if value_error != .None {return {}, value_error}
	#partial switch value.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	if value.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	info, info_error := type_info(data.artifact, value.type)
	if info_error != .None {return {}, info_error}
	element := value.type
	if info.kind == .SIMD {element = info.elem_a}
	class, class_error := retained_value_class(data.artifact, element)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class != .Float {return {}, retained_uncovered_builtin(input, id, report)}
	basic, basic_error := retained_underlying_basic(data.artifact, element)
	if basic_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if basic_error != .None {return {}, basic_error}
	#partial switch basic.typed {
	case .F16le, .F32le, .F64le:
		if input.description.byte_order != .Little {return {}, retained_uncovered_builtin(input, id, report)}
	case .F16be, .F32be, .F64be:
		if input.description.byte_order != .Big {return {}, retained_uncovered_builtin(input, id, report)}
	}
	if info.kind != .SIMD && value.mode == .Constant {
		if value.exact == 0 || u64(value.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
		exact := data.values[int(value.exact) - 1].value
		if exact.kind != .Float && exact.kind != .Integer && exact.kind != .Rational {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		number, number_error := exact_scalar_float(exact.components[0], input.scratch)
		if number_error != .None {return {}, number_error}
		root, valid := retained_sqrt_positive_float(number)
		if !valid {
			bits := transmute(u64)number
			if bits & 0x7fffffffffffffff > 0x7ff0000000000000 {
				if !input.sqrt_quiets_nan_preserving_bits {return {}, retained_uncovered_builtin(input, id, report)}
				root = transmute(f64)(bits | 0x0008000000000000)
			} else {
				if bits >> 63 == 0 || input.sqrt_negative_nan_bits == 0 {
					return {}, retained_uncovered_builtin(input, id, report)
				}
				if input.sqrt_negative_nan_bits & 0x7ff8000000000000 != 0x7ff8000000000000 {
					return {}, .Invalid_Value
				}
				root = transmute(f64)input.sqrt_negative_nan_bits
			}
		}
		result_exact, exact_error := retained_store_exact(data, 0, Exact_Value{
			kind = .Float, components = {{kind = .Float, float = root}, {}, {}, {}},
		})
		if exact_error != .None {return {}, exact_error}
		return Retained_Operand{mode = .Constant, type = value.type, exact = result_exact, provenance = {input.node, node.span}}, .None
	}
	result_type, result_error := retained_default_type(data.artifact, value.type)
	if result_error != .None {return {}, result_error}
	return Retained_Operand{mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
}
