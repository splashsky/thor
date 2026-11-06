package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_unaligned :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	argument, argument_error := syntax.node(input.tree, first)
	if argument_error != .None {return {}, .Invalid_Value}
	if !retained_is_expression(argument.kind) || argument.kind == .Named_Argument || argument.kind == .Spread_Argument {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	nested := input
	nested.node, nested.expected_type = first, 0
	pointer, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	#partial switch pointer.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	direct, direct_error := type_info(data.artifact, pointer.type)
	if direct_error != .None {return {}, direct_error}
	if direct.kind == .Tuple {return {}, retained_uncovered_builtin(input, id, report)}
	base, base_error := retained_underlying_type(data.artifact, pointer.type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	if info.kind != .Pointer {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		message := "Expected a pointer for 'unaligned_load'"
		if id == Builtin_ID(Builtin_Kind.Intrinsic_Unaligned_Store) {
			message = "Expected a pointer for 'unaligned_store'"
		} else if id == Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Load) {
			message = "Expected a pointer for 'volatile_load'"
		} else if id == Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Store) {
			message = "Expected a pointer for 'volatile_store'"
		}
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = pointer.provenance.span, message = message}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Unaligned_Load) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Load) {
		return Retained_Operand{mode = .Value, type = info.elem_a, provenance = {input.node, node.span}}, .None
	}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	second_node, second_node_error := syntax.node(input.tree, second)
	if second_node_error != .None {return {}, .Invalid_Value}
	if !retained_is_expression(second_node.kind) ||
	   second_node.kind == .Named_Argument || second_node.kind == .Spread_Argument {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	nested.node, nested.expected_type = second, info.elem_a
	value, value_error := check_retained_expression(nested, report)
	if value_error != .None {return {}, value_error}
	if value.type != 0 {
		value_info, value_info_error := type_info(data.artifact, value.type)
		if value_info_error != .None {return {}, value_info_error}
		if value_info.kind == .Tuple {return {}, retained_uncovered_builtin(input, id, report)}
	}
	invalid_value, diagnosed, invalid_error := retained_builtin_store_invalid_value(input, id, report, node, value, info.elem_a)
	if invalid_error != .None {return {}, invalid_error}
	if diagnosed {return invalid_value, .None}
	name := "volatile_store" if id == Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Store) else "unaligned_store"
	handled, conversion_error := retained_scalar_conversion_error(nested, second, value, info.elem_a, 0, {}, report)
	if conversion_error == .Uncovered_Construct {return {}, retained_uncovered_builtin(input, id, report)}
	if conversion_error != .None {return {}, conversion_error}
	if handled {return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None}
	basic, basic_error := retained_basic_info(data.artifact, value.type)
	if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
	if basic_error == .None && basic.untyped != .Invalid && basic.untyped != .Nil &&
	   basic.untyped != .Uninit && value.mode == .Constant {
		converted, convert_error := retained_convert_to_typed(nested, value, info.elem_a)
		if convert_error == .Overflow {
			destination, destination_error := retained_underlying_basic(data.artifact, info.elem_a)
			if destination_error != .None && destination_error != .Invalid_Kind {return {}, destination_error}
			if destination_error == .None {
				exact_type, exact_error := retained_exact_destination(input.description, destination.typed)
				if exact_error == .None && exact_type.kind == .Float {
					return retained_builtin_store_float_overflow(input, id, report, node, value, info.elem_a)
				}
				if exact_error != .None && exact_error != .Invalid_Kind {return {}, exact_error}
			}
			invalid, overflow_error := retained_decl_integer_overflow(nested, value, info.elem_a, report, true)
			if overflow_error != .None {return {}, overflow_error}
			invalid.provenance = {input.node, node.span}
			return invalid, .None
		}
		if convert_error == .Truncates {
			return retained_builtin_ordered_truncation(input, id, report, node, value, info.elem_a)
		}
		if convert_error == .None {
			value = converted
		} else if convert_error != .Invalid_Kind && convert_error != .Invalid_Value {
			return {}, convert_error
		}
	}
	assigned, assignment_error := retained_check_assignment(nested, value, info.elem_a, name, false, report)
	if assignment_error != .None {return {}, assignment_error}
	if assigned.mode == .Invalid {
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	return Retained_Operand{mode = .No_Value, provenance = {input.node, node.span}}, .None
}
