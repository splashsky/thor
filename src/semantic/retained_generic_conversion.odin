package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package", require_results)
retained_generic_bool_conversion :: proc(input: Retained_Check_Input, argument: syntax.Node_ID, value: Retained_Operand, destination: Type_ID) -> (bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	basic, basic_error := retained_basic_info(checker.artifact, value.type)
	if basic_error != .None {return false, basic_error}
	if basic.untyped != .Bool || value.mode != .Constant {return false, .None}
	class, class_error := retained_value_class(checker.artifact, destination)
	if class_error != .None {return false, class_error}
	if class != .Integer {return false, .None}
	if value.exact == 0 || u64(value.exact) > u64(len(checker.values)) {return false, .Invalid_Value}
	exact := checker.values[int(value.exact) - 1].value
	if exact.kind != .Bool {return false, .Invalid_Value}
	if input.diagnostics == nil {return false, .Uncovered_Construct}
	node, node_error := syntax.node(input.tree, argument)
	if node_error != .None || source.validate_span(input.snapshot, node.span) != .None {
		return false, .Invalid_Value
	}
	if node.span.end - node.span.start > u64(max(int) - 1) {return false, .Too_Large}
	spelling := make([]u8, int(node.span.end - node.span.start) + 1, input.scratch)
	if spelling == nil {return false, .Allocation_Failed}
	defer delete(spelling, input.scratch)
	length, spelling_error := retained_generic_where_spelling(input, argument, spelling)
	if spelling_error != .None {return false, spelling_error}
	type_name, type_ok := render_deref_type(checker.artifact, destination, input.description, input.scratch)
	if !type_ok {return false, .Uncovered_Construct}
	prefix := "Cannot convert untyped value '"
	middle := "' to '"
	suffix := "' from 'untyped bool'"
	if !exact.boolean {suffix = "' from 'untyped bool' - Did you want '{}'?"}
	if length > max(int) - len(prefix) - len(middle) - len(suffix) ||
	   len(type_name) > max(int) - len(prefix) - length - len(middle) - len(suffix) {
		return false, .Too_Large
	}
	total := len(prefix) + length + len(middle) + len(type_name) + len(suffix)
	message := make([]u8, total, input.scratch)
	if message == nil {return false, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], spelling[:length])
	at += copy(message[at:], middle)
	at += copy(message[at:], type_name)
	copy(message[at:], suffix)
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM015", severity = .Error, primary = node.span, message = string(message),
	})
	return error == .None, error
}
