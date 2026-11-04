package semantic

import "../syntax"
import "../target"

@(private="package")
retained_builtin_fixed_point :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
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
	if scale.mode != .Constant || scale.type == 0 || scale.exact == 0 || u64(scale.exact) > u64(len(data.values)) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	scale_class, scale_class_error := retained_value_class(data.artifact, scale.type)
	if scale_class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if scale_class_error != .None {return {}, scale_class_error}
	if scale_class != .Integer || !target.valid_description(input.description) {return {}, retained_uncovered_builtin(input, id, report)}
	size, _, size_error := type_extent(data.artifact, x.type, input.description)
	if size_error == .Invalid_Kind || size_error == .Unresolved {return {}, retained_uncovered_builtin(input, id, report)}
	if size_error != .None {return {}, size_error}
	if size == 0 || size >= 8 {return {}, retained_uncovered_builtin(input, id, report)}
	value := data.values[int(scale.exact) - 1].value
	destination, destination_error := retained_exact_destination(input.description, .Int)
	if destination_error != .None {return {}, destination_error}
	digits: [32]u8
	_, convert_error := exact_convert(value, destination, digits[:], input.scratch)
	if convert_error == .Invalid_Kind || convert_error == .Invalid_Value || convert_error == .Overflow || convert_error == .Truncates {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if convert_error != .None {return {}, convert_error}
	zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
	maximum := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = render_u64(size * 8, digits[:])}, {}, {}, {}}}
	positive, positive_error := exact_compare(.Greater, value, zero, input.scratch)
	if positive_error != .None {return {}, positive_error}
	in_range, range_error := exact_compare(.Less_Equal, value, maximum, input.scratch)
	if range_error != .None {return {}, range_error}
	if !positive || !in_range {return {}, retained_uncovered_builtin(input, id, report)}
	return Retained_Operand{mode = .Value, type = x.type, provenance = {input.node, node.span}}, .None
}
