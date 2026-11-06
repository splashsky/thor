package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_store_float_overflow :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, value: Retained_Operand, destination: Type_ID) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	source_basic, source_error := retained_basic_info(data.artifact, value.type)
	target_basic, target_error := retained_basic_info(data.artifact, destination)
	if source_error != .None || target_error != .None ||
	   source_basic.untyped != .Integer && source_basic.untyped != .Float && source_basic.untyped != .Rune {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	exact_type, exact_error := retained_exact_destination(input.description, target_basic.typed)
	if exact_error != .None || exact_type.kind != .Float {return {}, retained_uncovered_builtin(input, id, report)}
	if value.exact == 0 || u64(value.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
	exact := data.values[int(value.exact) - 1].value
	if exact.kind != .Integer && exact.kind != .Rational {return {}, retained_uncovered_builtin(input, id, report)}
	argument, argument_error := syntax.node(input.tree, value.provenance.id)
	if argument_error != .None || argument.span.end < argument.span.start ||
	   argument.span.end - argument.span.start > u64(max(int)) {return {}, .Invalid_Value}
	spelling_buffer := make([]u8, max(1, int(argument.span.end - argument.span.start)), input.scratch)
	if spelling_buffer == nil {return {}, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, value.provenance.id, spelling_buffer)
	if spelling_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if spelling_error != .None {return {}, spelling_error}
	if len(exact.components[0].text) > max(int) - 4 {return {}, .Too_Large}
	value_buffer := make([]u8, max(128, len(exact.components[0].text) + 4), input.scratch)
	if value_buffer == nil {return {}, .Allocation_Failed}
	defer delete(value_buffer, input.scratch)
	formatted, format_error := exact_format(exact, 0, value_buffer, input.scratch)
	if format_error != .None {return {}, format_error}
	source_name, target_name := retained_basic_spelling(source_basic), retained_basic_spelling(target_basic)
	if source_name == "" || target_name == "" {return {}, retained_uncovered_builtin(input, id, report)}
	parts := [?]string{"Cannot convert numeric value '", formatted, "' from '", spelling,
	                   "' to '", target_name, "' from '", source_name, "'"}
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
	if record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM016", severity = .Error, primary = argument.span, message = string(text),
	}); record_error != .None {return {}, record_error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
