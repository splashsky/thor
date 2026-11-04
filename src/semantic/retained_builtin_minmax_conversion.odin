package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_ordered_invalid_conversion :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: Retained_Operand, destination: Type_ID) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	source_basic, source_error := retained_basic_info(data.artifact, operand.type)
	target_basic, target_error := retained_basic_info(data.artifact, destination)
	if source_error != .None || target_error != .None {return {}, retained_uncovered_builtin(input, id, report)}
	source_class, source_class_error := retained_builtin_ordered_class(data.artifact, operand.type)
	target_class, target_class_error := retained_builtin_ordered_class(data.artifact, destination)
	if source_class_error != .None || target_class_error != .None ||
	   (source_class == .String) == (target_class == .String) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	source_name, target_name := retained_basic_spelling(source_basic), retained_basic_spelling(target_basic)
	if source_name == "" || target_name == "" || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	value := data.values[int(operand.exact) - 1].value
	value_size := 128
	#partial switch value.kind {
	case .String:
		if len(value.string_value) > (max(int) - value_size) / 10 {return {}, .Too_Large}
		value_size += len(value.string_value) * 10
	case .Integer, .Rational:
		if len(value.components[0].text) > max(int) - value_size {return {}, .Too_Large}
		value_size += len(value.components[0].text)
	case .Float:
		if transmute(u64)value.components[0].float & 0x7ff0000000000000 == 0x7ff0000000000000 {
			return {}, retained_uncovered_builtin(input, id, report)
		}
	case:
		return {}, retained_uncovered_builtin(input, id, report)
	}
	argument, argument_error := syntax.node(input.tree, operand.provenance.id)
	if argument_error != .None || argument.span.end < argument.span.start ||
	   argument.span.end - argument.span.start > u64(max(int)) {return {}, .Invalid_Value}
	spelling_buffer := make([]u8, max(1, int(argument.span.end - argument.span.start)), input.scratch)
	if spelling_buffer == nil {return {}, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, operand.provenance.id, spelling_buffer)
	if spelling_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if spelling_error != .None {return {}, spelling_error}
	value_buffer := make([]u8, value_size, input.scratch)
	if value_buffer == nil {return {}, .Allocation_Failed}
	defer delete(value_buffer, input.scratch)
	formatted, format_error := exact_format(value, 0, value_buffer, input.scratch)
	if format_error != .None {return {}, format_error}
	parts := [?]string{"Cannot convert '", spelling, "' to '", target_name, "' from '", source_name, "', got ", formatted}
	size := 0
	for part in parts {
		if len(part) > max(int) - size {return {}, .Too_Large}
		size += len(part)
	}
	message := make([]u8, size, input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := 0
	for part in parts {at += copy(message[at:], part)}
	finding := diagnostic.Message{code = "SEM016", severity = .Error, primary = argument.span, message = string(message)}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}
