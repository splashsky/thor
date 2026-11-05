package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_fixed_point_name :: proc "contextless" (id: Builtin_ID) -> string {
	#partial switch Builtin_Kind(id) {
	case .Intrinsic_Fixed_Point_Mul: return "fixed_point_mul"
	case .Intrinsic_Fixed_Point_Div: return "fixed_point_div"
	case .Intrinsic_Fixed_Point_Mul_Sat: return "fixed_point_mul_sat"
	case .Intrinsic_Fixed_Point_Div_Sat: return "fixed_point_div_sat"
	}
	return ""
}

@(private="package")
retained_builtin_fixed_point :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	name := retained_builtin_fixed_point_name(id)
	if name == "" {return {}, .Invalid_Value}
	second, error := syntax.next_sibling(input.tree, first)
	if error != .None || second == 0 {return {}, .Invalid_Value}
	third, third_error := syntax.next_sibling(input.tree, second)
	if third_error != .None || third == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = first, 0
	x, x_error := check_retained_expression(nested, report)
	if x_error != .None {return {}, x_error}
	nested.node = second
	y, y_error := check_retained_expression(nested, report)
	if y_error != .None {return {}, y_error}
	for operand in ([2]Retained_Operand{x, y}) {
		#partial switch operand.mode {
		case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
		     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		if operand.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	}
	data := (^Retained_Checker_Data)(input.checker)
	x_basic, x_basic_error := retained_basic_info(data.artifact, x.type)
	y_basic, y_basic_error := retained_basic_info(data.artifact, y.type)
	if x_basic_error != .None && x_basic_error != .Invalid_Kind {return {}, x_basic_error}
	if y_basic_error != .None && y_basic_error != .Invalid_Kind {return {}, y_basic_error}
	if x_basic_error == .None && x_basic.untyped != .Invalid && y_basic_error == .None && y_basic.untyped == .Invalid {
		nested.node = first
		x, x_error = retained_convert_to_typed(nested, x, y.type)
		if x_error == .Invalid_Kind || x_error == .Invalid_Value || x_error == .Overflow || x_error == .Truncates {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if x_error != .None {return {}, x_error}
	}
	if y_basic_error == .None && y_basic.untyped != .Invalid {
		nested.node = second
		y, y_error = retained_convert_to_typed(nested, y, x.type)
		if y_error == .Invalid_Kind || y_error == .Invalid_Value || y_error == .Overflow || y_error == .Truncates {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if y_error != .None {return {}, y_error}
	}
	same, same_error := types_equal(data.artifact, x.type, y.type)
	if same_error != .None {return {}, same_error}
	if !same {return {}, retained_uncovered_builtin(input, id, report)}
	basic, basic_error := retained_underlying_basic(data.artifact, x.type)
	if basic_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if basic_error != .None {return {}, basic_error}
	class, class_error := retained_value_class(data.artifact, x.type)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class != .Integer || basic.untyped != .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	nested.node = third
	scale, scale_error := check_retained_expression(nested, report)
	if scale_error != .None {return {}, scale_error}
	#partial switch scale.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	if scale.type == 0 {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	scale_class, scale_class_error := retained_value_class(data.artifact, scale.type)
	integer := scale_class_error == .None && scale_class == .Integer
	if scale_class_error == .Invalid_Kind {
		base, base_error := retained_underlying_type(data.artifact, scale.type)
		if base_error != .None {return {}, base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		if info.kind != .Enum && info.kind != .Bit_Set {return {}, retained_uncovered_builtin(input, id, report)}
		type_data, type_data_error := artifact_data(data.artifact)
		if type_data_error != .None {return {}, type_data_error}
		path: [65]Type_ID
		if !retained_type_proven(type_data, scale.type, &path, 0) {return {}, retained_uncovered_builtin(input, id, report)}
	} else if scale_class_error != .None {
		return {}, scale_class_error
	}
	if scale.mode != .Constant || !integer {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		argument, argument_error := syntax.node(input.tree, third)
		if argument_error != .None {return {}, .Invalid_Value}
		text: [128]u8
		at := copy(text[:], "Expected a constant integer for the scale in '")
		at += copy(text[at:], name)
		at += copy(text[at:], "'")
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = argument.span, message = string(text[:at])}
		if finding_error := retained_record_diagnostic(input.diagnostics, finding); finding_error != .None {return {}, finding_error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if scale.exact == 0 || u64(scale.exact) > u64(len(data.values)) || !target.valid_description(input.description) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	size, _, size_error := retained_type_extent(data.artifact, x.type, input.description)
	if size_error == .Invalid_Kind || size_error == .Unresolved {return {}, retained_uncovered_builtin(input, id, report)}
	if size_error != .None {return {}, size_error}
	if size == 0 || size > 16 {return {}, retained_uncovered_builtin(input, id, report)}
	value := data.values[int(scale.exact) - 1].value
	destination, destination_error := retained_exact_destination(input.description, .Int)
	if destination_error != .None {return {}, destination_error}
	converted_digits: [32]u8
	converted, convert_error := exact_convert(value, destination, converted_digits[:], input.scratch)
	if convert_error == .Invalid_Kind || convert_error == .Invalid_Value || convert_error == .Overflow || convert_error == .Truncates {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if convert_error != .None {return {}, convert_error}
	zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
	digits: [32]u8
	maximum := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = render_u64(size * 8, digits[:])}, {}, {}, {}}}
	positive, positive_error := exact_compare(.Greater, value, zero, input.scratch)
	if positive_error != .None {return {}, positive_error}
	in_range, range_error := exact_compare(.Less_Equal, value, maximum, input.scratch)
	if range_error != .None {return {}, range_error}
	if !positive || !in_range {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		argument, argument_error := syntax.node(input.tree, third)
		if argument_error != .None {return {}, .Invalid_Value}
		text: [256]u8
		at := copy(text[:], "Scale parameter in '")
		at += copy(text[at:], name)
		at += copy(text[at:], "' must be positive, got " if !positive else
		                       "' is larger than the base integer bit width, got ")
		at += copy(text[at:], converted.components[0].text)
		if positive {
			at += copy(text[at:], ", expected a maximum of ")
			at += copy(text[at:], render_u64(size * 8, digits[:]))
		}
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = argument.span, message = string(text[:at])}
		if finding_error := retained_record_diagnostic(input.diagnostics, finding); finding_error != .None {return {}, finding_error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if size >= 8 {
		integer_type, integer_error := retained_exact_destination(input.description, basic.typed)
		if integer_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if integer_error != .None {return {}, integer_error}
		modulus, division := Retained_Runtime_Entity.Modti3, Retained_Runtime_Entity.Divti3
		if !integer_type.signed {modulus, division = .Umodti3, .Udivti3}
		if error := retained_builtin_runtime_support(input, id, report, node, modulus); error != .None {return {}, error}
		if error := retained_builtin_runtime_support(input, id, report, node, division); error != .None {return {}, error}
	}
	return Retained_Operand{mode = .Value, type = x.type, provenance = {input.node, node.span}}, .None
}
