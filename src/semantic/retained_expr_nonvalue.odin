package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_report_nonvalue :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, expression: syntax.Node_ID, call: bool) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	expression_node, node_error := syntax.node(input.tree, expression)
	if node_error != .None || expression_node.span.end < expression_node.span.start ||
	   expression_node.span.end - expression_node.span.start > u64((max(int) - 64) / 2) {
		return .Invalid_Value
	}
	buffer := make([]u8, int(expression_node.span.end - expression_node.span.start) * 2 + 64, input.scratch)
	if buffer == nil {return .Allocation_Failed}
	defer delete(buffer, input.scratch)
	spelling, spelling_error := retained_expression_diagnostic_text(input, expression, buffer)
	if spelling_error == .Invalid_Kind || spelling_error == .Too_Small {
		return retained_uncovered_node(input, report)
	}
	if spelling_error != .None {return spelling_error}
	suffix := "' is not an expression but a type"
	if call {suffix = "' call does not return a value and cannot be used as a value"}
	if len(spelling) > max(int) - len(suffix) - 1 {return .Too_Large}
	message := make([]u8, 1 + len(spelling) + len(suffix), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, "'")
	at += copy(message[at:], spelling)
	at += copy(message[at:], suffix)
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = expression_node.span, message = string(message[:at]),
	})
}
