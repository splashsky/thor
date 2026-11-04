package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_overflow :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	for arg in ([2]syntax.Node_ID{first, second}) {
		argument, argument_error := syntax.node(input.tree, arg)
		if argument_error != .None {return {}, .Invalid_Value}
		if !retained_is_expression(argument.kind) || argument.kind == .Named_Argument || argument.kind == .Spread_Argument {
			return {}, retained_uncovered_builtin(input, id, report)
		}
	}
	nested := input
	nested.node, nested.expected_type = first, 0
	_, pre_error := check_retained_expression(nested, report)
	if pre_error != .None {return {}, pre_error}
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
	x_info, x_info_error := type_info(data.artifact, x.type)
	y_info, y_info_error := type_info(data.artifact, y.type)
	if x_info_error != .None {return {}, x_info_error}
	if y_info_error != .None {return {}, y_info_error}
	if x_info.kind == .Tuple || y_info.kind == .Tuple {return {}, retained_uncovered_builtin(input, id, report)}
	x_basic, x_basic_error := retained_basic_info(data.artifact, x.type)
	y_basic, y_basic_error := retained_basic_info(data.artifact, y.type)
	if x_basic_error != .None && x_basic_error != .Invalid_Kind {return {}, x_basic_error}
	if y_basic_error != .None && y_basic_error != .Invalid_Kind {return {}, y_basic_error}
	x_untyped := x_basic_error == .None && x_basic.untyped != .Invalid
	y_untyped := y_basic_error == .None && y_basic.untyped != .Invalid
	if x_untyped && y_untyped {
		same, same_error := types_equal(data.artifact, x.type, y.type)
		if same_error != .None {return {}, same_error}
		if !same {
			x_rank := retained_ordered_untyped_rank(x_basic.untyped)
			y_rank := retained_ordered_untyped_rank(y_basic.untyped)
			if x_rank == 0 || y_rank == 0 {return {}, retained_uncovered_builtin(input, id, report)}
			if x_rank < y_rank {x.type = y.type}
		}
	}
	if y_untyped && !x_untyped {
		y, y_error = retained_convert_to_typed(nested, y, x.type)
		if y_error == .Invalid_Kind || y_error == .Invalid_Value || y_error == .Overflow || y_error == .Truncates {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if y_error != .None {return {}, y_error}
	}
	if x_untyped && !y_untyped {
		nested.node = first
		x, x_error = retained_convert_to_typed(nested, x, y.type)
		if x_error == .Invalid_Kind || x_error == .Invalid_Value || x_error == .Overflow || x_error == .Truncates {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if x_error != .None {return {}, x_error}
		x_untyped = false
	}
	if x_untyped {
		return retained_builtin_overflow_error(input, id, report, node, x, y, "Expected a typed integer for '")
	}
	class, class_error := retained_value_class(data.artifact, x.type)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class != .Integer {
		return retained_builtin_overflow_error(input, id, report, node, x, y, "Expected an integer for '")
	}
	if !target.valid_description(input.description) {return {}, .Invalid_Value}
	base, base_error := retained_underlying_basic(data.artifact, x.type)
	if base_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if base_error != .None {return {}, base_error}
	endian_mismatch := false
	#partial switch base.typed {
	case .I16le, .U16le, .I32le, .U32le, .I64le, .U64le, .I128le, .U128le:
		endian_mismatch = input.description.byte_order != .Little
	case .I16be, .U16be, .I32be, .U32be, .I64be, .U64be, .I128be, .U128be:
		endian_mismatch = input.description.byte_order != .Big
	}
	if endian_mismatch {
		return retained_builtin_overflow_error(input, id, report, node, x, y, "Expected an integer type of the same platform endianness for '")
	}
	same, same_error := types_equal(data.artifact, x.type, y.type)
	if same_error != .None {return {}, same_error}
	if !same {return retained_builtin_overflow_error(input, id, report, node, x, y, "Mismatched types for '")}
	result_type, default_error := retained_default_type(data.artifact, x.type)
	if default_error != .None {return {}, default_error}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Saturating_Add) || id == Builtin_ID(Builtin_Kind.Intrinsic_Saturating_Sub) {
		return Retained_Operand{mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
	}
	boolean, boolean_error := retained_typed_basic(data.artifact, .Bool)
	if boolean_error != .None {return {}, boolean_error}
	tuple, tuple_error := artifact_tuple(data.artifact, []Tuple_Element{{type = result_type}, {type = boolean}})
	if tuple_error != .None {return {}, tuple_error}
	return Retained_Operand{mode = .Value, type = tuple, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_builtin_overflow_error :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, x, y: Retained_Operand, prefix: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	x_basic, x_error := retained_basic_info(data.artifact, x.type)
	if x_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if x_error != .None {return {}, x_error}
	x_name := retained_basic_spelling(x_basic)
	if x_name == "" {return {}, retained_uncovered_builtin(input, id, report)}
	name := "overflow_add"
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Sub) {name = "overflow_sub"}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Mul) {name = "overflow_mul"}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Saturating_Add) {name = "saturating_add"}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Saturating_Sub) {name = "saturating_sub"}
	y_name := ""
	if prefix == "Mismatched types for '" {
		y_basic, y_error := retained_basic_info(data.artifact, y.type)
		if y_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if y_error != .None {return {}, y_error}
		y_name = retained_basic_spelling(y_basic)
		if y_name == "" {return {}, retained_uncovered_builtin(input, id, report)}
	}
	text: [256]u8
	at := copy(text[:], prefix)
	at += copy(text[at:], name)
	at += copy(text[at:], "', got ")
	at += copy(text[at:], x_name)
	if y_name != "" {
		at += copy(text[at:], " vs ")
		at += copy(text[at:], y_name)
	}
	finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = x.provenance.span, message = string(text[:at])}
	if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}
