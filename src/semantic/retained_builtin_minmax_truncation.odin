package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_ordered_truncation :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: Retained_Operand, destination: Type_ID) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	source_basic, source_error := retained_basic_info(data.artifact, operand.type)
	target_basic, target_error := retained_basic_info(data.artifact, destination)
	if source_error != .None || target_error != .None || source_basic.untyped != .Float {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	class, class_error := retained_value_class(data.artifact, destination)
	if class_error != .None || class != .Integer {return {}, retained_uncovered_builtin(input, id, report)}
	name := retained_basic_spelling(target_basic)
	if name == "" || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	value := data.values[int(operand.exact) - 1].value
	if value.kind != .Rational {return {}, retained_uncovered_builtin(input, id, report)}
	argument, argument_error := syntax.node(input.tree, operand.provenance.id)
	if argument_error != .None || argument.span.end < argument.span.start ||
	   argument.span.end - argument.span.start > u64(max(int)) {return {}, .Invalid_Value}
	spelling_buffer := make([]u8, max(1, int(argument.span.end - argument.span.start)), input.scratch)
	if spelling_buffer == nil {return {}, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, operand.provenance.id, spelling_buffer)
	if spelling_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if spelling_error != .None {return {}, spelling_error}
	if len(value.components[0].text) > max(int) - 2 {return {}, .Too_Large}
	value_buffer := make([]u8, len(value.components[0].text) + 2, input.scratch)
	if value_buffer == nil {return {}, .Allocation_Failed}
	defer delete(value_buffer, input.scratch)
	formatted, format_error := exact_format(value, 0, value_buffer, input.scratch)
	if format_error != .None {return {}, format_error}
	parts := [?]string{"'", spelling, "' truncated to '", name, "', got ", formatted}
	size := 0
	for part in parts {
		if len(part) > max(int) - size {return {}, .Too_Large}
		size += len(part)
	}
	text := make([]u8, size, input.scratch)
	if text == nil {return {}, .Allocation_Failed}
	defer delete(text, input.scratch)
	at := 0
	for part in parts {at += copy(text[at:], part)}
	finding := diagnostic.Message{code = "SEM016", severity = .Error, primary = argument.span, message = string(text)}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}
