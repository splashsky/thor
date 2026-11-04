package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_ordered_untyped_rank :: proc "contextless" (kind: Retained_Untyped_Kind) -> int {
	#partial switch kind {
	case .Integer: return 1
	case .Float: return 2
	case .Rune: return 3
	}
	return 0
}

@(private="package")
retained_builtin_ordered_untyped_error :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: Retained_Operand, destination: Type_ID) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	source_basic, source_error := retained_basic_info(data.artifact, operand.type)
	target_basic, target_error := retained_basic_info(data.artifact, destination)
	if source_error != .None || target_error != .None || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	source_name, target_name := retained_basic_spelling(source_basic), retained_basic_spelling(target_basic)
	if source_name == "" || target_name == "" {return {}, retained_uncovered_builtin(input, id, report)}
	argument, argument_error := syntax.node(input.tree, operand.provenance.id)
	if argument_error != .None || argument.span.end < argument.span.start ||
	   argument.span.end - argument.span.start > u64(max(int)) {return {}, .Invalid_Value}
	spelling_buffer := make([]u8, max(1, int(argument.span.end - argument.span.start)), input.scratch)
	if spelling_buffer == nil {return {}, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, operand.provenance.id, spelling_buffer)
	if spelling_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if spelling_error != .None {return {}, spelling_error}
	suggestion := ""
	if target_basic.untyped == .String && retained_ordered_untyped_rank(source_basic.untyped) != 0 {
		zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
		is_zero, zero_error := exact_compare(.Equal, data.values[int(operand.exact) - 1].value, zero, input.scratch)
		if zero_error != .None {return {}, zero_error}
		if is_zero {suggestion = " - Did you want '\"\"'?"}
	}
	parts := [?]string{"Cannot convert untyped value '", spelling, "' to '", target_name, "' from '", source_name, "'", suggestion}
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

@(private="package")
retained_builtin_ordered_convert_pair :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: ^Retained_Operand, destination: Type_ID) -> (Retained_Operand, bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	source_basic, source_error := retained_basic_info(data.artifact, operand.type)
	if source_error == .Invalid_Kind {return {}, false, .None}
	if source_error != .None {return {}, false, source_error}
	if source_basic.untyped == .Invalid {return {}, false, .None}
	target_basic, target_error := retained_basic_info(data.artifact, destination)
	if target_error != .None && target_error != .Invalid_Kind {return {}, false, target_error}
	if target_error == .None && target_basic.untyped != .Invalid {
		source_rank := retained_ordered_untyped_rank(source_basic.untyped)
		target_rank := retained_ordered_untyped_rank(target_basic.untyped)
		if source_rank != 0 && target_rank != 0 {
			if source_rank < target_rank {operand.type = destination}
			return {}, false, .None
		}
		if source_basic.untyped == target_basic.untyped {return {}, false, .None}
		result, error := retained_builtin_ordered_untyped_error(input, id, report, node, operand^, destination)
		return result, true, error
	}
	converted, convert_error := retained_convert_to_typed(input, operand^, destination)
	if convert_error == .Truncates {
		result, error := retained_builtin_ordered_truncation(input, id, report, node, operand^, destination)
		return result, true, error
	}
	if convert_error == .Invalid_Value {
		result, error := retained_builtin_ordered_invalid_conversion(input, id, report, node, operand^, destination)
		return result, true, error
	}
	if convert_error == .Invalid_Kind || convert_error == .Overflow {
		return {}, true, retained_uncovered_builtin(input, id, report)
	}
	if convert_error != .None {return {}, true, convert_error}
	operand^ = converted
	return {}, false, .None
}
