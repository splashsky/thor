package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"

// Return statement checking (see return-checking.md). Values compare
// by count against the procedure's result types, then convert
// pairwise with the call slice's shared rules. Bare returns fill
// named results; anything else needs the full list. Mismatched counts
// report once without checking pairs. Construction failures return
// Errors; language violations report SEM018 into caller buffers.
// The void-call-as-value rule belongs with expression checking and
// stays open.

// Checks one return statement. The named flag tells whether the
// procedure's results are named, which bare returns fill.
@(require_results)
check_return :: proc(artifact: Artifact, results: []Type_ID, named: bool, values: []Declare_Value, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if len(values) == 0 {
		if len(results) == 0 || named {
			return drained(&state)
		}
		emit_return_arity(&state, span, len(results), 0, "")
		return drained(&state)
	}
	if len(results) == 0 {
		emit_no_results(&state, values[0].span)
		return drained(&state)
	}
	if len(results) != len(values) {
		tail := ""
		if len(values) == 1 {
			only, only_error := classify(artifact, values[0].value, description)
			if only_error != .None {
				return state.diagnostics, only_error
			}
			tail = domain_name(only)
		}
		emit_return_arity(&state, span, len(results), len(values), tail)
		return drained(&state)
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	for i in 0..<len(values) {
		side, side_error := classify(artifact, values[i].value, description)
		if side_error != .None {
			return state.diagnostics, side_error
		}
		conversion, conversion_error := convert_argument(artifact, data, results[i], side, description, scratch)
		if conversion_error != .None {
			if conversion_error == .Allocation_Failed {
				state.exhausted = true
			}
			continue
		}
		spelling := target_spelling(artifact, results[i], description)
		switch conversion.kind {
		case .Fits:
			continue
		case .Truncates:
			emit_return_truncated(&state, values[i].span, conversion.shown, spelling)
		case .Convert:
			emit_return_convert(&state, values[i].span, conversion.value, spelling, conversion.source)
		case .Assign:
			emit_return_assign(&state, values[i].span, side, spelling, scratch)
		}
	}
	return drained(&state)
}

// SEM018 emitters: return violations.
@(private="package")
emit_return_arity :: proc(state: ^name_check_state, span: source.Span, expected, got: int, tail: string) {
	expected_digits: [32]u8
	got_digits: [32]u8
	message, message_ok := compose_return_arity(state, render_u64(u64(expected), expected_digits[:]), render_u64(u64(got), got_digits[:]), tail)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Return one value per result."})
}

@(private="package", require_results)
compose_return_arity :: proc(state: ^name_check_state, expected, got, tail: string) -> (string, bool) {
	before := "Expected "
	middle := " return values, got "
	after := "."
	need := len(before) + len(expected) + len(middle) + len(got) + len(after)
	if tail != "" {
		need += 1 + len(tail) + 2
	}
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], expected)
	at += len(expected)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], got)
	at += len(got)
	if tail != "" {
		copy(state.text[at:], " ")
		at += 1
		copy(state.text[at:], "(")
		at += 1
		copy(state.text[at:], tail)
		at += len(tail)
		copy(state.text[at:], ")")
		at += 1
	}
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_no_results :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "No return values expected.", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Drop the return values."})
}

@(private="package")
emit_return_assign :: proc(state: ^name_check_state, span: source.Span, side: Side, spelling: string, scratch: mem.Allocator) {
	value, value_ok := cast_value(side, scratch)
	if !value_ok {
		state.exhausted = true
		return
	}
	message, message_ok := compose_return_assign(state, value, domain_name(side), spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Convert the value to the result type explicitly."})
}

@(private="package", require_results)
compose_return_assign :: proc(state: ^name_check_state, value, source, spelling: string) -> (string, bool) {
	before := "Cannot assign value "
	middle := " of type '"
	between := "' to '"
	after := "' in return statement."
	need := len(before) + len(value) + len(middle) + len(source) + len(between) + len(spelling) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], value)
	at += len(value)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], source)
	at += len(source)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], spelling)
	at += len(spelling)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_return_convert :: proc(state: ^name_check_state, span: source.Span, value, spelling, source: string) {
	message, message_ok := compose_convert_arg(state, value, spelling, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Convert the value to the result type explicitly."})
}

@(private="package")
emit_return_truncated :: proc(state: ^name_check_state, span: source.Span, shown, spelling: string) {
	message, message_ok := compose_truncated_arg(state, shown, spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Return a whole value for the result type."})
}
