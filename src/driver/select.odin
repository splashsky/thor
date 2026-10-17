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

// Checks one `base[low:high]` slice: evaluates the base and each
// written bound in order, then answers through the semantic slice
// checker. Omitted bounds stay empty; anything outside one base,
// one colon, and at most one bound per side keeps the unchecked
// path, which also excludes matrix indices. Deferred and poisoned
// sides propagate, and reported errors poison the result after
// draining.
@(private="package")
check_slice_expr :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	kids: [2]syntax.Node_ID
	if check_children(nodes, id, kids[:]) != 2 {
		return {ok = false}
	}
	subscript, subscript_ok := check_at(nodes, kids[1])
	if !subscript_ok || subscript.kind != .Subscript {
		return {ok = false}
	}
	parts: [3]syntax.Node_ID
	bounds := check_children(nodes, kids[1], parts[:])
	if bounds < 1 || bounds > 3 {
		return {ok = false}
	}
	colon := -1
	for i := 0; i < bounds; i += 1 {
		part, part_ok := check_at(nodes, parts[i])
		if !part_ok {
			return {ok = false}
		}
		if part.kind != .Operator {
			continue
		}
		mark, mark_ok := check_node_text(state, part)
		if !mark_ok || mark != ":" {
			return {ok = false}
		}
		if colon >= 0 {
			return {ok = false}
		}
		colon = i
	}
	if colon < 0 {
		return {ok = false}
	}
	low_id, high_id: syntax.Node_ID
	for i := 0; i < bounds; i += 1 {
		if i == colon {
			continue
		}
		part, part_ok := check_at(nodes, parts[i])
		if !part_ok || part.kind == .Operator {
			return {ok = false}
		}
		if i < colon {
			if low_id != 0 {
				return {ok = false}
			}
			low_id = parts[i]
		} else {
			if high_id != 0 {
				return {ok = false}
			}
			high_id = parts[i]
		}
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
	low: Maybe(semantic.Operand)
	low_spelling := ""
	if low_id != 0 {
		evaluated := check_eval(state, low_id, scratch)
		if !evaluated.ok {
			return {ok = false}
		}
		if evaluated.deferred {
			return {deferred = true, ok = true}
		}
		if evaluated.poisoned {
			return {poisoned = true, ok = true}
		}
		low_node, low_ok := check_at(nodes, low_id)
		if !low_ok {
			return {ok = false}
		}
		text, text_ok := check_node_text(state, low_node)
		if !text_ok {
			return {ok = false}
		}
		low = evaluated.operand
		low_spelling = text
	}
	high: Maybe(semantic.Operand)
	high_spelling := ""
	if high_id != 0 {
		evaluated := check_eval(state, high_id, scratch)
		if !evaluated.ok {
			return {ok = false}
		}
		if evaluated.deferred {
			return {deferred = true, ok = true}
		}
		if evaluated.poisoned {
			return {poisoned = true, ok = true}
		}
		high_node, high_ok := check_at(nodes, high_id)
		if !high_ok {
			return {ok = false}
		}
		text, text_ok := check_node_text(state, high_node)
		if !text_ok {
			return {ok = false}
		}
		high = evaluated.operand
		high_spelling = text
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
	answer, answer_diagnostics, answer_error := semantic.check_slice(state.artifact, base.operand, low, high, node.span, low_spelling, high_spelling, base_spelling, "", state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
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
