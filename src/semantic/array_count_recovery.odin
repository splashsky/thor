package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"

// The selected reference limits both array counts and matrix dimensions to
// one less than this power of two, independently of element layout.
ARRAY_COUNT_LIMIT :: 268435455

// Checks one folded integer array count and reports the reference spelling.
@(require_results)
check_recovery_array_count :: proc(text: string, span: source.Span, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text_pool: []u8) -> (count: u64, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text_pool}
	if !const_is_integer(text) { return 0, 0, .Invalid_Value }
	order, order_error := const_cmp(text, "0", scratch)
	if order_error != .None { return 0, 0, order_error }
	if order < 0 {
		return recovery_array_count_error(&state, span, "Invalid negative array count, ", text, .Negative_Count)
	}
	parsed, parsed_error := const_to_integer(text, false, 64, target.Description{}, scratch)
	if parsed_error == .Overflow || (parsed_error == .None && parsed > ARRAY_COUNT_LIMIT) {
		return recovery_array_count_error(&state, span, "Array count too large, ", text, .Overflow)
	}
	if parsed_error != .None { return 0, 0, parsed_error }
	return parsed, 0, .None
}

@(private="package", require_results)
recovery_array_count_error :: proc(state: ^name_check_state, span: source.Span, head, value: string, error: Error) -> (u64, int, Error) {
	message, ok := compose_message(state, head, value, "")
	if !ok { return 0, state.diagnostics, .Exhausted }
	append_message(state, diagnostic.Message{"SEM008", .Error, span, message, nil, nil, "Use a non-negative constant integer count within the supported range."})
	if state.exhausted { return 0, state.diagnostics, .Exhausted }
	return 0, state.diagnostics, error
}

// Reports a non-integer or non-constant array count. Empty got describes
// a constant of the wrong kind; non-empty got names a runtime expression.
@(require_results)
check_recovery_array_non_integer :: proc(got: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text_pool: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text_pool}
	head := "Array count must be a constant integer"
	middle := ""
	if len(got) > 0 { middle = ", got " }
	message, ok := compose_message(&state, head, middle, got)
	if !ok { return 0, .Exhausted }
	append_message(&state, diagnostic.Message{"SEM008", .Error, span, message, nil, nil, "Use a constant integer array count."})
	return drained(&state)
}
