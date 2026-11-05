package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_expect :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = first, 0
	x, x_error := check_retained_expression(nested, report)
	if x_error != .None {return {}, x_error}
	nested.node = second
	y, y_error := check_retained_expression(nested, report)
	if y_error != .None {return {}, y_error}
	for operand in ([2]Retained_Operand{x, y}) {
		if operand.type == 0 || operand.mode != .Value && operand.mode != .Variable &&
		   operand.mode != .Context && operand.mode != .Constant {
			return {}, retained_uncovered_builtin(input, id, report)
		}
	}
	data := (^Retained_Checker_Data)(input.checker)
	x_basic, x_basic_error := retained_basic_info(data.artifact, x.type)
	y_basic, y_basic_error := retained_basic_info(data.artifact, y.type)
	if x_basic_error != .None && x_basic_error != .Invalid_Kind {return {}, x_basic_error}
	if y_basic_error != .None && y_basic_error != .Invalid_Kind {return {}, y_basic_error}
	x_untyped := x_basic_error == .None && x_basic.untyped != .Invalid
	y_untyped := y_basic_error == .None && y_basic.untyped != .Invalid
	if y_untyped && !x_untyped {
		y, y_error = retained_convert_to_typed(nested, y, x.type)
		if y_error == .Invalid_Kind || y_error == .Invalid_Value || y_error == .Overflow || y_error == .Truncates {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if y_error != .None {return {}, y_error}
	} else if x_untyped && !y_untyped {
		nested.node = first
		x, x_error = retained_convert_to_typed(nested, x, y.type)
		if x_error == .Invalid_Kind || x_error == .Invalid_Value || x_error == .Overflow || x_error == .Truncates {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if x_error != .None {return {}, x_error}
	}
	same, same_error := types_equal(data.artifact, x.type, y.type)
	if same_error != .None {return {}, same_error}
	if !same {return {}, retained_uncovered_builtin(input, id, report)}
	class, class_error := retained_value_class(data.artifact, x.type)
	if class_error == .Invalid_Kind {
		base, base_error := retained_underlying_type(data.artifact, x.type)
		if base_error != .None {return {}, base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if (info.kind != .Enum && info.kind != .Bit_Set) ||
		   !retained_type_proven(artifact, x.type, &path, 0) {
			return {}, retained_uncovered_builtin(input, id, report)
		}
	} else if class_error != .None {
		return {}, class_error
	} else if class != .Bool && class != .Integer {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if x.mode == .Constant && (x.exact == 0 || u64(x.exact) > u64(len(data.values))) ||
	   y.mode == .Constant && (y.exact == 0 || u64(y.exact) > u64(len(data.values))) {
		return {}, .Invalid_Constant
	}
	if y.mode != .Constant {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		argument, argument_error := syntax.node(input.tree, second)
		if argument_error != .None {return {}, .Invalid_Value}
		finding := diagnostic.Message{
			code = "SEM013", severity = .Error, primary = argument.span,
			message = "Second argument to 'expect' must be constant as it is the expected value",
		}
		if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	}
	mode := Addressing_Mode.Value
	if x.mode == .Constant {mode = .Constant}
	return {mode = mode, type = x.type, exact = x.exact, provenance = {input.node, node.span}}, .None
}
