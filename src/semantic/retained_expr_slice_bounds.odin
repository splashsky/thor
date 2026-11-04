package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_slice_bounds_errors :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, lower, upper: syntax.Node_ID, bounds: [2]u64, length: u64) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	nodes: [2]syntax.Node
	for id, i in ([2]syntax.Node_ID{lower, upper}) {
		if id == 0 {continue}
		part, error := syntax.node(input.tree, id)
		if error != .None {return {}, .Invalid_Value}
		if part.kind != .Literal_Expression || u64(part.tokens.end) != u64(part.tokens.start) + 1 {
			return retained_expr_uncovered(input, report)
		}
		token, token_error := syntax.token(input.tree, part.tokens.start)
		if token_error != .None || token.span != part.span {return {}, .Invalid_Value}
		if token.kind != .Integer {return retained_expr_uncovered(input, report)}
		nodes[i] = part
	}
	before := input.diagnostics^
	for bound, i in bounds {
		if bound <= length {continue}
		id := lower if i == 0 else upper
		if id == 0 {return {}, .Invalid_Value}
		part := nodes[i]
		if part.span.end < part.span.start || part.span.end - part.span.start > u64(max(int) - 128) {
			return {}, .Invalid_Value
		}
		buffer := make([]u8, max(1, int(part.span.end - part.span.start)), input.scratch)
		if buffer == nil {input.diagnostics^ = before; return {}, .Allocation_Failed}
		spelling, spelling_error := retained_simple_expression_text(input, id, buffer)
		if spelling_error != .None {
			delete(buffer, input.scratch)
			input.diagnostics^ = before
			if spelling_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
			return {}, spelling_error
		}
		value_buffer, length_buffer: [32]u8
		value_text := render_u64(bound, value_buffer[:])
		length_text := render_u64(length, length_buffer[:])
		message := make([]u8, len(spelling) + 128, input.scratch)
		if message == nil {
			delete(buffer, input.scratch)
			input.diagnostics^ = before
			return {}, .Allocation_Failed
		}
		at := copy(message, "Index '")
		at += copy(message[at:], spelling)
		at += copy(message[at:], "' is out of bounds range 0..=")
		at += copy(message[at:], length_text)
		at += copy(message[at:], ", got ")
		at += copy(message[at:], value_text)
		error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM012", severity = .Error, primary = part.span, message = string(message[:at]),
		})
		delete(message, input.scratch)
		delete(buffer, input.scratch)
		if error != .None {input.diagnostics^ = before; return {}, error}
	}
	clamped := [2]u64{min(bounds[0], length), min(bounds[1], length)}
	if clamped[0] > clamped[1] {
		base, base_error := syntax.first_child(input.tree, input.node)
		subscript, subscript_error := syntax.next_sibling(input.tree, base)
		part, part_error := syntax.node(input.tree, subscript)
		if base_error != .None || subscript_error != .None || part_error != .None ||
		   part.kind != .Subscript || part.tokens.end == 0 {
			input.diagnostics^ = before
			return {}, .Invalid_Value
		}
		close, close_error := syntax.token(input.tree, part.tokens.end - 1)
		if close_error != .None || close.kind != .Close_Bracket {
			input.diagnostics^ = before
			return {}, .Invalid_Value
		}
		first_buffer, second_buffer: [32]u8
		first := render_u64(clamped[0], first_buffer[:])
		second := render_u64(clamped[1], second_buffer[:])
		message: [128]u8
		at := copy(message[:], "Invalid slice indices: [")
		at += copy(message[at:], first)
		at += copy(message[at:], " > ")
		at += copy(message[at:], second)
		at += copy(message[at:], "]")
		if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM012", severity = .Error, primary = close.span, message = string(message[:at]),
		}); error != .None {input.diagnostics^ = before; return {}, error}
	}
	return retained_expr_uncovered(input, report)
}
