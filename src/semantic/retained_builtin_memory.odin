package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_memory :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID, count: int) -> (Retained_Operand, Error) {
	if count != 2 && count != 3 {return {}, .Invalid_Value}
	arguments: [3]syntax.Node_ID
	arguments[0] = first
	for i in 1..<count {
		next, error := syntax.next_sibling(input.tree, arguments[i - 1])
		if error != .None || next == 0 {return {}, .Invalid_Value}
		arguments[i] = next
	}
	nested := input
	nested.expected_type = 0
	for argument in arguments[:count] {
		argument_node, error := syntax.node(input.tree, argument)
		if error != .None {return {}, .Invalid_Value}
		if !retained_is_expression(argument_node.kind) {
			return {}, retained_uncovered_builtin(input, id, report)
		}
	}
	nested.node = first
	_, pre_error := check_retained_expression(nested, report)
	if pre_error != .None {return {}, pre_error}
	data := (^Retained_Checker_Data)(input.checker)
	operands: [3]Retained_Operand
	for argument, i in arguments[:count] {
		nested.node = argument
		operand, error := check_retained_expression(nested, report)
		if error != .None {return {}, error}
		#partial switch operand.mode {
		case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
		     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		if operand.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
		info, info_error := type_info(data.artifact, operand.type)
		if info_error != .None {return {}, info_error}
		if info.kind == .Tuple {return {}, retained_uncovered_builtin(input, id, report)}
		operands[i] = operand
	}
	for operand in operands[:count - 1] {
		base, base_error := retained_underlying_type(data.artifact, operand.type)
		if base_error != .None {return {}, base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		pointer := info.kind == .Pointer || info.kind == .Multi_Pointer || info.kind == .Raw_Pointer ||
		           info.kind == .Basic && info.basic.typed == .Rawptr
		if !pointer {
			return retained_builtin_memory_error(input, id, report, node, operand, false, false)
		}
	}
	length := operands[count - 1]
	class, class_error := retained_value_class(data.artifact, length.type)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class != .Integer {
		return retained_builtin_memory_error(input, id, report, node, length, true, false)
	}
	basic, basic_error := retained_basic_info(data.artifact, length.type)
	if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
	if basic_error == .None && basic.untyped != .Invalid {
		integer, integer_error := retained_typed_basic(data.artifact, .Int)
		if integer_error != .None {return {}, integer_error}
		nested.node = arguments[count - 1]
		converted, convert_error := retained_convert_to_typed(nested, length, integer)
		if convert_error == .Invalid_Kind || convert_error == .Invalid_Value ||
		   convert_error == .Overflow || convert_error == .Truncates {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if convert_error != .None {return {}, convert_error}
		length = converted
	}
	if length.mode == .Constant {
		if !target.valid_description(input.description) {return {}, .Invalid_Value}
		if length.exact == 0 || u64(length.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
		value := data.values[int(length.exact) - 1].value
		destination, destination_error := retained_exact_destination(input.description, .Int)
		if destination_error != .None {return {}, destination_error}
		digits: [32]u8
		_, convert_error := exact_convert(value, destination, digits[:], input.scratch)
		if convert_error == .Invalid_Kind || convert_error == .Invalid_Value ||
		   convert_error == .Overflow || convert_error == .Truncates {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if convert_error != .None {return {}, convert_error}
		zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
		negative, compare_error := exact_compare(.Less, value, zero, input.scratch)
		if compare_error != .None {return {}, compare_error}
		if negative {
			return retained_builtin_memory_error(input, id, report, node, length, true, true)
		}
	}
	return Retained_Operand{mode = .No_Value, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_builtin_memory_error :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: Retained_Operand, length, negative: bool) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	detail := ""
	buffer: []u8
	defer if buffer != nil {delete(buffer, input.scratch)}
	if negative {
		expression, node_error := syntax.node(input.tree, operand.provenance.id)
		if node_error != .None || expression.span.end < expression.span.start ||
		   expression.span.end - expression.span.start > u64(max(int) - 256) {
			return {}, .Invalid_Value
		}
		buffer = make([]u8, max(1, int(expression.span.end - expression.span.start)), input.scratch)
		if buffer == nil {return {}, .Allocation_Failed}
		spelling_error: Error
		detail, spelling_error = retained_simple_expression_text(input, operand.provenance.id, buffer)
		if spelling_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if spelling_error != .None {return {}, spelling_error}
	} else {
		basic, basic_error := retained_basic_info(data.artifact, operand.type)
		if basic_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if basic_error != .None {return {}, basic_error}
		detail = retained_basic_spelling(basic)
		if detail == "" {return {}, retained_uncovered_builtin(input, id, report)}
	}
	name := "mem_copy"
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Copy_Non_Overlapping) {name = "mem_copy_non_overlapping"}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Zero) {name = "mem_zero"}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Zero_Volatile) {name = "mem_zero_volatile"}
	prefix := "Expected a pointer value for '"
	if length {prefix = "Expected an integer value for the number of bytes for '"}
	if negative {prefix = "Expected a non-negative integer value for the number of bytes for '"}
	if len(detail) > max(int) - 256 {return {}, .Too_Large}
	text := make([]u8, 256 + len(detail), input.scratch)
	if text == nil {return {}, .Allocation_Failed}
	defer delete(text, input.scratch)
	at := copy(text, prefix)
	at += copy(text[at:], name)
	at += copy(text[at:], "', got ")
	at += copy(text[at:], detail)
	finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = operand.provenance.span, message = string(text[:at])}
	if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
	mode := Addressing_Mode.Invalid
	if negative {mode = .No_Value}
	return Retained_Operand{mode = mode, provenance = {input.node, node.span}}, .None
}
