package driver

import "core:mem"

import "../source"
import "../syntax"
import "../semantic"

// Checks one `base[index]` expression: evaluates the base and the
// index in order, then answers through the semantic index checker,
// so bounds and key findings surface at the subscript span. Matrix
// indices, slices, and any other subscript shape keep the unchecked
// path. Deferred and poisoned sides propagate without invoking the
// checker, so retries stay silent and poisoned cascades never
// double-report; reported errors poison the result after draining.
// Answers the named type when a selection base is a bare identifier
// (through parentheses) resolving to a type name: such selections
// answer through the type-position checker instead of field lookup.
// Anything else, including still-untyped names, keeps the value
// path so forward references still defer.
@(private="package", require_results)
check_select_base_type :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> (type: semantic.Type_ID, spelling: string, ok: bool) {
	base := id
	for _ in 0..<8 {
		node, node_ok := check_at(nodes, base)
		if !node_ok {
			return 0, "", false
		}
		if node.kind != .Parenthesized_Expression {
			break
		}
		sides: [1]syntax.Node_ID
		if check_operands(state, base, sides[:]) != 1 {
			return 0, "", false
		}
		base = sides[0]
	}
	node, node_ok := check_at(nodes, base)
	if !node_ok || node.kind != .Identifier_Expression {
		return 0, "", false
	}
	name, text_ok := check_node_text(state, node)
	if !text_ok || len(name) == 0 {
		return 0, "", false
	}
	found, lookup_error := semantic.lookup_name(state.artifact, state.scope, name)
	if lookup_error != .None || found == 0 {
		return 0, "", false
	}
	kind, kind_error := semantic.symbol_kind(state.artifact, found)
	if kind_error != .None || kind != .Type_Name {
		return 0, "", false
	}
	named, type_error := semantic.symbol_type(state.artifact, found)
	if type_error != .None || named == 0 {
		return 0, "", false
	}
	return named, name, true
}

// Gates one selection base: fresh void calls report the 0-value
// shape and fresh multi-result calls the missing-field shape with
// joined result types. Anything else passes through. Answers
// false only on tool failure.
@(private="package")
check_gate_select_base :: proc(state: ^Check_State, base: ^Check_Value, span: source.Span, field: string, scratch: mem.Allocator) -> bool {
	if base.call_proc == 0 || base.gated || len(base.spelling) == 0 {
		return true
	}
	count, count_ok := check_call_result_count(state, base.call_proc)
	if !count_ok {
		return true
	}
	if count == 0 {
		found, call_error := semantic.check_select_void_base(span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, call_error) {
			return false
		}
	} else if count > 1 {
		types := make([]semantic.Type_ID, count, scratch)
		if types == nil {
			state.error = .Capacity
			return false
		}
		filled, fill_error := semantic.proc_result_types(state.artifact, base.call_proc, types)
		if fill_error != .None || filled != count {
			return false
		}
		found, call_error := semantic.check_select_call_field(state.artifact, span, base.spelling, types, field, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, call_error) {
			return false
		}
	} else {
		return true
	}
	base.gated = true
	return true
}

// Checks one `base.field` selection: evaluates the base, then
// answers through the semantic field checker, so missing-field
// findings surface at the selection span. A base naming a type
// answers through the type-position checker instead, so enum
// values resolve and other types report the type-position shape.
// Arrow selections and anything outside one base, one dot, and one
// name keeps the unchecked path. Deferred and poisoned bases
// propagate without invoking the checker, and reported errors
// poison the result after draining.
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
	base_node, base_at_ok := check_at(nodes, kids[0])
	if !base_at_ok {
		return {ok = false}
	}
	if !check_gate_select_base(state, &base, base_node.span, field, scratch) {
		return {ok = false}
	}
	if base.gated {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return {operand = base.operand, spelling = text, ok = true, call_proc = base.call_proc, gated = true}
	}
	if base.poisoned {
		return {poisoned = true, ok = true}
	}
	if type_base, type_spelling, is_type := check_select_base_type(state, nodes, kids[0]); is_type {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		answer, answer_diagnostics, answer_error := semantic.check_select_type(state.artifact, type_base, type_spelling, field, node.span, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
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

// Checks one `Type{...}` struct composite: resolves the type,
// then walks entries in source order. The first entry sets the
// keyed or positional mode; minority entries report mixture and
// drop, positional entries after mixture report separately, and
// accepted values evaluate and convert in order. Positional arity
// checks at the end while keyed entries need no count. Anything
// outside struct types, identifier keys, and fitting shapes keeps
// the unchecked path. Deferred and poisoned values propagate, and
// reported errors poison the result after draining.
@(private="package")
check_composite_expr :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	kids: [2]syntax.Node_ID
	if check_children(nodes, id, kids[:]) != 2 {
		return {ok = false}
	}
	list, list_ok := check_at(nodes, kids[1])
	if !list_ok || list.kind != .Element_List {
		return {ok = false}
	}
	type_value := check_eval(state, kids[0], scratch)
	if !type_value.ok {
		return {ok = false}
	}
	if type_value.deferred {
		return {deferred = true, ok = true}
	}
	if type_value.poisoned {
		return {poisoned = true, ok = true}
	}
	fields: [64]semantic.Composite_Field
	field_count, is_struct, fields_error := semantic.composite_fields(state.artifact, type_value.operand.type, fields[:])
	if fields_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if !is_struct || field_count > len(fields) {
		return {ok = false}
	}
	elements: [64]syntax.Node_ID
	element_count := check_children(nodes, kids[1], elements[:])
	if element_count < 0 {
		return {ok = false}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	seen: [64]string
	seen_count := 0
	positional_count := 0
	mode_keyed := false
	entries_seen := false
	mixed := false
	failed := false
	stopped := false
	for i := 0; i < element_count; i += 1 {
		if stopped {
			break
		}
		entry, entry_ok := check_at(nodes, elements[i])
		if !entry_ok {
			return {ok = false}
		}
		keyed := entry.kind == .Element_Value
		if !entries_seen {
			mode_keyed = keyed
			entries_seen = true
		}
		if keyed != mode_keyed {
			mix_found, mix_error := semantic.check_composite_mixture(entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !composite_drain(state, &failed, mix_found, mix_error) {
				return {ok = false}
			}
			mixed = true
			continue
		}
		if keyed {
			switch composite_check_keyed(state, &failed, nodes, fields[:field_count], elements[i], entry, seen[:], &seen_count, scratch) {
			case .Continue:
				continue
			case .Halt:
				return {ok = false}
			case .Deferred:
				return {deferred = true, ok = true}
			case .Poisoned:
				return {spelling = text, poisoned = true, ok = true}
			}
		}
		if mixed {
			after_found, after_error := semantic.check_composite_after(entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !composite_drain(state, &failed, after_found, after_error) {
				return {ok = false}
			}
			continue
		}
		value := check_eval(state, elements[i], scratch)
		if !value.ok {
			return {ok = false}
		}
		if value.deferred {
			return {deferred = true, ok = true}
		}
		if value.poisoned && value.call_proc == 0 {
			return {spelling = text, poisoned = true, ok = true}
		}
		entry_node, entry_at_ok := check_at(nodes, elements[i])
		if !entry_at_ok {
			return {ok = false}
		}
		if value.call_proc != 0 && !value.gated && len(value.spelling) > 0 {
			made, made_ok := check_call_result_count(state, value.call_proc)
			if !made_ok {
				return {ok = false}
			}
			if made == 0 {
				if !check_report_void_use(state, entry_node.span, value.spelling) {
					return {ok = false}
				}
				value.gated = true
			}
		}
		entry_text, entry_text_ok := check_node_text(state, entry_node)
		if !entry_text_ok {
			return {ok = false}
		}
		if value.poisoned && !value.gated {
			return {spelling = text, poisoned = true, ok = true}
		}
		width := 1
		skip := value.gated
		results: [32]semantic.Type_ID
		result_count := 0
		if value.call_proc != 0 {
			made, made_ok := check_call_result_count(state, value.call_proc)
			if !made_ok {
				return {ok = false}
			}
			if made == 0 {
				width = 1
				skip = true
			} else if made > 1 {
				if made > len(results) {
					return {ok = false}
				}
				filled, fill_error := semantic.proc_result_types(state.artifact, value.call_proc, results[:made])
				if fill_error != .None || filled != made {
					return {ok = false}
				}
				width = made
				result_count = made
			}
		}
		for w := 0; w < width; w += 1 {
			if positional_count >= field_count {
				arity_found, arity_error := semantic.check_composite_arity(field_count, positional_count + 1, entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !composite_drain(state, &failed, arity_found, arity_error) {
					return {ok = false}
				}
				stopped = true
				break
			}
			operand := value.operand
			folded := value.folded
			if result_count > 0 {
				operand = semantic.Operand{type = results[w]}
				folded = ""
			}
			if !skip {
				if !composite_check_operand(state, &failed, fields[positional_count].field, operand, entry_node.span, entry_text, folded, scratch) {
					return {ok = false}
				}
			}
			positional_count += 1
		}
		if stopped {
			continue
		}
	}
	if !stopped && !mode_keyed && positional_count > 0 && positional_count != field_count {
		point := source.Span{node.span.file, node.span.end - 1, node.span.end}
		if point.end <= point.start {
			return {ok = false}
		}
		few_found, few_error := semantic.check_composite_arity(field_count, positional_count, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !composite_drain(state, &failed, few_found, few_error) {
			return {ok = false}
		}
	}
	if failed {
		return {spelling = text, poisoned = true, ok = true}
	}
	return {operand = semantic.Operand{type = type_value.operand.type}, spelling = text, ok = true}
}

// One composite entry outcome: keep walking entries, stop them
// silently, retry the composite later, or poison it with what the
// drained findings already reported.
Composite_Step :: enum {
	Continue,
	Halt,
	Deferred,
	Poisoned,
}

// Checks one keyed composite entry: the name resolves against the
// struct fields with repeats reported, then the value evaluates
// and converts. Unknown names skip their value; anything else
// keeps walking entries.
@(private="package")
composite_check_keyed :: proc(state: ^Check_State, failed: ^bool, nodes: []syntax.Node, fields: []semantic.Composite_Field, id: syntax.Node_ID, entry: syntax.Node, seen: []string, seen_count: ^int, scratch: mem.Allocator) -> Composite_Step {
	parts: [3]syntax.Node_ID
	if check_children(nodes, id, parts[:]) != 3 {
		return .Halt
	}
	argument, argument_ok := check_at(nodes, parts[0])
	separator, separator_ok := check_at(nodes, parts[1])
	if !argument_ok || !separator_ok || argument.kind != .Identifier_Expression || separator.kind != .Operator {
		return .Halt
	}
	mark, mark_ok := check_node_text(state, separator)
	if !mark_ok || mark != "=" {
		return .Halt
	}
	name, name_ok := check_node_text(state, argument)
	if !name_ok || len(name) == 0 {
		return .Halt
	}
	already := false
	for i := 0; i < seen_count^; i += 1 {
		if seen[i] == name {
			already = true
			break
		}
	}
	field, name_found, name_error := semantic.check_composite_field(state.artifact, fields, name, argument.span, already, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !composite_drain(state, failed, name_found, name_error) {
		return .Halt
	}
	if field == 0 {
		return .Continue
	}
	if !already {
		if seen_count^ >= len(seen) {
			return .Halt
		}
		seen[seen_count^] = name
		seen_count^ += 1
	}
	return composite_check_value(state, failed, nodes, field, parts[2], scratch)
}

// Evaluates and converts one composite entry value toward its
// field type. Void and multi-result calls report at the value
// span without converting; deferred and poisoned values propagate
// without invoking the checker.
@(private="package")
composite_check_value :: proc(state: ^Check_State, failed: ^bool, nodes: []syntax.Node, goal: semantic.Type_ID, id: syntax.Node_ID, scratch: mem.Allocator) -> Composite_Step {
	value := check_eval(state, id, scratch)
	if !value.ok {
		return .Halt
	}
	if value.deferred {
		return .Deferred
	}
	if value.poisoned && value.call_proc == 0 {
		return .Poisoned
	}
	target, target_ok := check_at(nodes, id)
	if !target_ok {
		return .Halt
	}
	if !check_gate_call_value(state, &value, target.span) {
		return .Halt
	}
	if value.gated {
		return .Continue
	}
	if value.poisoned {
		return .Poisoned
	}
	if goal == 0 {
		return .Continue
	}
	spelling, spelling_ok := check_node_text(state, target)
	if !spelling_ok {
		return .Halt
	}
	found, value_error := semantic.check_composite_value(state.artifact, goal, value.operand, target.span, spelling, value.folded, "", state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !composite_drain(state, failed, found, value_error) {
		return .Halt
	}
	return .Continue
}

// Converts one fanned-out composite entry operand toward its field
// type, skipping already-reported operands. Answers false only on
// tool failure.
@(private="package")
composite_check_operand :: proc(state: ^Check_State, failed: ^bool, goal: semantic.Type_ID, operand: semantic.Operand, span: source.Span, spelling, folded: string, scratch: mem.Allocator) -> bool {
	if goal == 0 {
		return true
	}
	found, value_error := semantic.check_composite_value(state.artifact, goal, operand, span, spelling, folded, "", state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	return composite_drain(state, failed, found, value_error)
}

// Drains one composite checker batch, latching error findings.
// Capacity and construction failures stop the composite silently.
@(private="package")
composite_drain :: proc(state: ^Check_State, failed: ^bool, found: int, error: semantic.Error) -> bool {
	if error == .Exhausted {
		state.error = .Capacity
		return false
	}
	if error != .None {
		state.error = .Artifact_Failure
		return false
	}
	if check_error_reported(state, found) {
		failed^ = true
	}
	if !check_drain(state, found) {
		return false
	}
	return true
}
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
	slice_base_node, slice_base_ok := check_at(nodes, kids[0])
	if !slice_base_ok {
		return {ok = false}
	}
	if !check_gate_call_value(state, &base, slice_base_node.span) {
		return {ok = false}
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
		low_node, low_ok := check_at(nodes, low_id)
		if !low_ok {
			return {ok = false}
		}
		if !check_gate_compound_value(state, &evaluated, low_node.span) {
			return {ok = false}
		}
		if evaluated.gated {
			text, text_ok := check_node_text(state, node)
			if !text_ok {
				return {ok = false}
			}
			return {spelling = text, poisoned = true, ok = true}
		}
		if evaluated.poisoned {
			return {poisoned = true, ok = true}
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
		high_node, high_ok := check_at(nodes, high_id)
		if !high_ok {
			return {ok = false}
		}
		if !check_gate_compound_value(state, &evaluated, high_node.span) {
			return {ok = false}
		}
		if evaluated.gated {
			text, text_ok := check_node_text(state, node)
			if !text_ok {
				return {ok = false}
			}
			return {spelling = text, poisoned = true, ok = true}
		}
		if evaluated.poisoned {
			return {poisoned = true, ok = true}
		}
		text, text_ok := check_node_text(state, high_node)
		if !text_ok {
			return {ok = false}
		}
		high = evaluated.operand
		high_spelling = text
	}
	if base.gated {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return {operand = base.operand, spelling = text, ok = true, call_proc = base.call_proc, gated = true}
	}
	if base.poisoned {
		return {poisoned = true, ok = true}
	}
	base_spelling, base_text_ok := check_node_text(state, slice_base_node)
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
	index_base_node, index_base_ok := check_at(nodes, kids[0])
	if !index_base_ok {
		return {ok = false}
	}
	if !check_gate_call_value(state, &base, index_base_node.span) {
		return {ok = false}
	}
	index := check_eval(state, indices[0], scratch)
	if !index.ok {
		return {ok = false}
	}
	if index.deferred {
		return {deferred = true, ok = true}
	}
	index_node, index_node_ok := check_at(nodes, indices[0])
	if !index_node_ok {
		return {ok = false}
	}
	if !check_gate_compound_value(state, &index, index_node.span) {
		return {ok = false}
	}
	if index.gated {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return {spelling = text, poisoned = true, ok = true}
	}
	if base.gated {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return {operand = base.operand, spelling = text, ok = true, call_proc = base.call_proc, gated = true}
	}
	if base.poisoned {
		return {poisoned = true, ok = true}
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
