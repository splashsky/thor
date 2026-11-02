package semantic

import "core:mem"

import "../source"
import "../diagnostic"

@(require_results)
check_constant_modulo :: proc(artifact: Artifact, lhs, rhs: Operand, divisor: source.Span, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (Operand, bool, int, Error) {
	_, artifact_error := artifact_data(artifact)
	if artifact_error != .None {return {}, false, 0, artifact_error}
	if lhs.type != 0 || rhs.type != 0 || lhs.constant == 0 || rhs.constant == 0 || lhs.boolean_result || rhs.boolean_result || lhs.known_nil || rhs.known_nil {return {}, false, 0, .None}
	left, left_error := constant_info(artifact, lhs.constant)
	if left_error != .None {return {}, false, 0, left_error}
	right, right_error := constant_info(artifact, rhs.constant)
	if right_error != .None {return {}, false, 0, right_error}
	if left.kind != .Integer || right.kind != .Integer || left.type != 0 || right.type != 0 {return {}, false, 0, .None}
	if scratch.procedure == nil {return {}, true, 0, .Invalid_Allocator}
	a, a_error := constant_text(artifact, lhs.constant)
	if a_error != .None {return {}, false, 0, a_error}
	b, b_error := constant_text(artifact, rhs.constant)
	if b_error != .None {return {}, false, 0, b_error}
	if len(b) > max(int) - 16 || len(a) > max(int) - len(b) - 16 {return {}, true, 0, .Too_Large}
	out := make([]u8, len(a) + len(b) + 16, scratch)
	if out == nil {return {}, true, 0, .Allocation_Failed}
	defer delete(out, scratch)
	value, modulo_error := const_mod(a, b, out, scratch)
	if modulo_error == .Division_By_Zero {
		state := name_check_state{messages = messages, labels = labels, text = text}
		emit_zero_divisor(&state, divisor, MODULO_BY_ZERO_TEXT)
		count, error := drained(&state)
		return {}, true, count, error
	}
	if modulo_error != .None {return {}, true, 0, modulo_error}
	constant, constant_error := artifact_constant_integer(artifact, 0, value)
	if constant_error != .None {return {}, true, 0, constant_error}
	return Operand{constant = constant}, true, 0, .None
}
