package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_simd_add :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	nested := input
	nested.expected_type = 0
	nested.node = first
	_, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	x, x_error := check_retained_expression(nested, report)
	if x_error != .None {return {}, x_error}
	if x.mode == .Invalid || x.mode == .Type || x.mode == .No_Value || x.mode == .Builtin ||
	   x.mode == .Procedure_Group || x.mode == .Generic_Record || x.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	x_direct, x_direct_error := type_info(data.artifact, x.type)
	if x_direct_error != .None {return {}, x_direct_error}
	if x_direct.kind == .Tuple {return {}, retained_uncovered_builtin(input, id, report)}
	nested.node = second
	nested.expected_type = x.type
	y, y_error := check_retained_expression(nested, report)
	if y_error != .None {return {}, y_error}
	if y.mode == .Invalid || y.mode == .Type || y.mode == .No_Value || y.mode == .Builtin ||
	   y.mode == .Procedure_Group || y.mode == .Generic_Record || y.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	y_direct, y_direct_error := type_info(data.artifact, y.type)
	if y_direct_error != .None {return {}, y_direct_error}
	if y_direct.kind == .Tuple {return {}, retained_uncovered_builtin(input, id, report)}
	y_basic, y_basic_error := retained_basic_info(data.artifact, y.type)
	if y_basic_error != .None && y_basic_error != .Invalid_Kind {return {}, y_basic_error}
	if y_basic_error == .None && y_basic.untyped != .Invalid {
		x_basic, x_basic_error := retained_basic_info(data.artifact, x.type)
		if x_basic_error == .None && x_basic.untyped != .Invalid {
			same, same_error := types_equal(data.artifact, x.type, y.type)
			if same_error != .None {return {}, same_error}
			if !same {return {}, retained_uncovered_builtin(input, id, report)}
		} else {
			if x_basic_error != .None && x_basic_error != .Invalid_Kind {return {}, x_basic_error}
			y, error = retained_convert_to_typed(nested, y, x.type)
			if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
				return {}, retained_uncovered_builtin(input, id, report)
			}
			if error != .None {return {}, error}
		}
	}
	x_base, x_base_error := retained_underlying_type(data.artifact, x.type)
	if x_base_error != .None {return {}, x_base_error}
	x_info, x_info_error := type_info(data.artifact, x_base)
	if x_info_error != .None {return {}, x_info_error}
	y_base, y_base_error := retained_underlying_type(data.artifact, y.type)
	if y_base_error != .None {return {}, y_base_error}
	y_info, y_info_error := type_info(data.artifact, y_base)
	if y_info_error != .None {return {}, y_info_error}
	if x_info.kind != .SIMD || y_info.kind != .SIMD {
		if id != Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Add) {return {}, retained_uncovered_builtin(input, id, report)}
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		span := x.provenance.span
		if x_info.kind == .SIMD {span = y.provenance.span}
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = span, message = "'simd_add' expected a simd vector type"}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	same, same_error := types_equal(data.artifact, x.type, y.type)
	if same_error != .None {return {}, same_error}
	if !same {return {}, retained_uncovered_builtin(input, id, report)}
	class, class_error := retained_value_class(data.artifact, x_info.elem_a)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class != .Integer && class != .Float {return {}, retained_uncovered_builtin(input, id, report)}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Div) && class == .Integer {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if (id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Pairwise_Add) ||
	    id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Pairwise_Sub)) && x_info.count % 2 != 0 {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	return Retained_Operand{mode = .Value, type = x.type, provenance = {input.node, node.span}}, .None
}
