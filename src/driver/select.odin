package driver

import "core:mem"

import "../syntax"
import "../semantic"

// Checks one `base[index]` expression: evaluates the base and the
// index in order, then answers through the semantic index checker,
// so bounds and key findings surface at the subscript span. Matrix
// indices, slices, and any other subscript shape keep the unchecked
// path. Deferred and poisoned sides propagate without invoking the
// checker, so retries stay silent and poisoned cascades never
// double-report; reported errors poison the result after draining.
// Checks one `base.field` selection: evaluates the base, then
// answers through the semantic field checker, so missing-field
// findings surface at the selection span. Arrow selections and
// anything outside one base, one dot, and one name keeps the
// unchecked path. Deferred and poisoned bases propagate without
// invoking the checker, and reported errors poison the result
// after draining.
@(private="package")
check_select_expr :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	kids: [3]syntax.Node_ID
	if check_children(nodes, id, kids[:]) != 3 {
		return {ok = false}
	}
	op, op_ok := check_at(nodes, kids[1])
	name, name_ok := check_at(nodes, kids[2])
	if !op_ok || !name_ok || op.kind != .Operator || name.kind != .Name {
		return {ok = false}
	}
	dot, dot_ok := check_node_text(state, op)
	if !dot_ok || dot != "." {
		return {ok = false}
	}
	field, field_ok := check_node_text(state, name)
	if !field_ok || len(field) == 0 {
		return {ok = false}
	}
	base := check_eval(state, kids[0], scratch)
	if !base.ok {
		return {ok = false}
	}
	if base.deferred {
		return {deferred = true, ok = true}
	}
	if base.poisoned {
		return {poisoned = true, ok = true}
	}
	base_node, base_at_ok := check_at(nodes, kids[0])
	if !base_at_ok {
		return {ok = false}
	}
	base_spelling, base_text_ok := check_node_text(state, base_node)
	if !base_text_ok {
		return {ok = false}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	answer, answer_diagnostics, answer_error := semantic.check_select(state.artifact, base.operand, field, false, node.span, base_spelling, "", state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if answer_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	failed := answer_error != .None || check_error_reported(state, answer_diagnostics)
	if !check_drain(state, answer_diagnostics) {
		return {ok = false}
	}
	if failed {
		return {spelling = text, poisoned = true, ok = true}
	}
	folded := ""
	if answer.constant != 0 {
		folded = check_folded(state, answer.constant)
	}
	return {operand = answer, spelling = text, folded = folded, ok = true}
}

@(private="package")
check_index_expr :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	kids: [2]syntax.Node_ID
	if check_children(nodes, id, kids[:]) != 2 {
		return {ok = false}
	}
	subscript, subscript_ok := check_at(nodes, kids[1])
	if !subscript_ok || subscript.kind != .Subscript {
		return {ok = false}
	}
	indices: [1]syntax.Node_ID
	if check_children(nodes, kids[1], indices[:]) != 1 {
		return {ok = false}
	}
	base := check_eval(state, kids[0], scratch)
	if !base.ok {
		return {ok = false}
	}
	if base.deferred {
		return {deferred = true, ok = true}
	}
	if base.poisoned {
		return {poisoned = true, ok = true}
	}
	index := check_eval(state, indices[0], scratch)
	if !index.ok {
		return {ok = false}
	}
	if index.deferred {
		return {deferred = true, ok = true}
	}
	if index.poisoned {
		return {poisoned = true, ok = true}
	}
	base_node, base_ok := check_at(nodes, kids[0])
	if !base_ok {
		return {ok = false}
	}
	base_spelling, base_text_ok := check_node_text(state, base_node)
	if !base_text_ok {
		return {ok = false}
	}
	index_node, index_at_ok := check_at(nodes, indices[0])
	if !index_at_ok {
		return {ok = false}
	}
	index_spelling, index_text_ok := check_node_text(state, index_node)
	if !index_text_ok {
		return {ok = false}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	answer, answer_diagnostics, answer_error := semantic.check_index(state.artifact, base.operand, index.operand, node.span, index_spelling, base_spelling, "", "", state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if answer_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	failed := answer_error != .None || check_error_reported(state, answer_diagnostics)
	if !check_drain(state, answer_diagnostics) {
		return {ok = false}
	}
	if failed {
		return {spelling = text, poisoned = true, ok = true}
	}
	folded := ""
	if answer.constant != 0 {
		folded = check_folded(state, answer.constant)
	}
	return {operand = answer, spelling = text, folded = folded, ok = true}
}
