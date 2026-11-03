package driver

import "core:mem"

import "../source"
import "../syntax"
import "../semantic"
import "../target"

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
	// Binding-failed void and multi-result call bases stay
	// silent in select position; single-result calls pass through
	// so the poisoned-base rule below decides.
	if count == 0 {
		if base.call_binding_failed {
			base.gated = true
			return true
		}
		found, call_error := semantic.check_select_void_base(span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, call_error) {
			return false
		}
	} else if count > 1 {
		if base.call_binding_failed {
			base.gated = true
			return true
		}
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
// A `->` selector outside a call callee reports the
// outside-a-call shape without evaluating; the direct callee of a
// call checks exactly like `.`. Other shapes keep the unchecked
// path. Deferred and poisoned bases propagate without invoking the
// checker, and reported errors poison the result after draining.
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
	if !dot_ok || (dot != "." && dot != "->") {
		return {ok = false}
	}
	field, field_ok := check_node_text(state, name)
	if !field_ok || len(field) == 0 {
		return {ok = false}
	}
	if dot == "->" && state.arrow_callee != id {
		base_node, base_ok := check_at(nodes, kids[0])
		if !base_ok {
			return {ok = false}
		}
		base_text, base_text_ok := check_node_text(state, base_node)
		if !base_text_ok || len(base_text) == 0 {
			return {ok = false}
		}
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		before := "\tSuggestion: Did you mean '"
		middle := "."
		after := "'?"
		need := len(before) + len(base_text) + len(middle) + len(field) + len(after)
		buffer: [4096]u8
		if need > len(buffer) {
			state.error = .Capacity
			return {ok = false}
		}
		at := copy(buffer[:], before)
		at += copy(buffer[at:], base_text)
		at += copy(buffer[at:], middle)
		at += copy(buffer[at:], field)
		at += copy(buffer[at:], after)
		if !check_report_notes(state, node.span, "SEM011", "Illegal use of -> selector shorthand outside of a call", string(buffer[:at]), "") {
			return {ok = false}
		}
		return {spelling = text, poisoned = true, ok = true}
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
		return {operand = base.operand, spelling = text, ok = true, call_proc = base.call_proc, gated = true, addr_hop = base.addr_hop}
	}
	if base.invalid_nil_operand || check_untyped_nil_constant(state, base.operand) {
		return check_invalid_nil_projection(state, node)
	}
	if base.invalid_cast_type {
		return check_invalid_cast_projection(state, node)
	}
	// Poisoned bases stay silent without a usable type, or when
	// the poison came from call binding failures: the binding
	// error stands alone. Conversion-failed calls keep checking
	// against their kept result type.
	if base.poisoned && (base.operand.type == 0 || base.call_binding_failed) {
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
		hop := base.addr_hop
		if hop == .None {
			hop = check_base_hop(state, base.operand.type)
		}
		return {operand = answer, spelling = text, folded = folded, ok = true, addr_hop = hop}
	}
	base_spelling, base_text_ok := check_node_text(state, base_node)
	if !base_text_ok {
		return {ok = false}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	// The domain renders from the checked type (nominal `S`,
	// structural `struct {x: int}`, `^^S`, `[4]f32`); missing
	// findings locate at the base expression with close-field
	// suggestions, matching the reference.
	answer, answer_diagnostics, answer_error := semantic.check_select(state.artifact, base.operand, field, false, node.span, base_node.span, base_spelling, index_base_domain(state, base, scratch), state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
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
	hop := base.addr_hop
	if hop == .None {
		hop = check_base_hop(state, base.operand.type)
	}
	return {operand = answer, spelling = text, folded = folded, ok = true, addr_hop = hop}
}

// Whether one composite head names a union through transparent
// aliases and distinct bindings. Union heads are never valid
// composite heads; the driver reports the invalid shape naming
// the written head instead of checking entries.
@(private="package", require_results)
check_composite_union_head :: proc(artifact: semantic.Artifact, id: semantic.Type_ID) -> (is_union: bool, ok: bool) {
	canonical, canonical_error := semantic.type_identity(artifact, id)
	if canonical_error != .None || canonical == 0 {
		return false, false
	}
	current := canonical
	for _ in 0..=8 {
		info, info_error := semantic.type_info(artifact, current)
		if info_error != .None {
			return false, false
		}
		if info.kind == .Union {
			return true, true
		}
		if info.kind != .Distinct {
			return false, true
		}
		if info.elem_a == 0 {
			return false, false
		}
		current = info.elem_a
	}
	return false, false
}

// Checks one `Type{...}` composite: struct types resolve and walk
// entries in source order with the first entry setting the keyed
// or positional mode; fixed arrays check positional values
// against the element type with per-entry bounds, whole-literal
// short counts, and constant-integer designators; slices check
// the same without counts; maps check keys and values with
// positional entries rejected. Entry checking only reports:
// every array, slice, and map literal keeps the unchecked result
// path, so clean literals behave exactly as before. Anything
// outside aggregate types, `=`-separated keys, and fitting shapes
// keeps the unchecked path silently. Deferred values retry the
// composite later, and poisoned values stop it silently.
@(private="package", require_results)
composite_bare_list :: proc(nodes: []syntax.Node, id: syntax.Node_ID) -> (list: syntax.Node_ID, ok: bool) {
	root, root_ok := check_at(nodes, id)
	if !root_ok || root.kind != .Composite_Expression {
		return 0, false
	}
	kids: [2]syntax.Node_ID
	if check_children(nodes, id, kids[:]) != 1 {
		return 0, false
	}
	element, element_ok := check_at(nodes, kids[0])
	if !element_ok || element.kind != .Element_List {
		return 0, false
	}
	return kids[0], true
}

// Renders one composite goal for diagnostics: the nominal
// definition name where one renders, otherwise the structural
// spelling. Bare literals have no written head, so the goal name
// carries union/enum spellings while matrices render
// structurally. Anything unrenderable fails closed.
@(private="package", require_results)
check_composite_goal_spelling :: proc(state: ^Check_State, goal: semantic.Type_ID, scratch: mem.Allocator) -> (spelling: string, ok: bool) {
	if nominal, nominal_ok := semantic.render_member_nominal(state.artifact, goal, scratch); nominal_ok && len(nominal) > 0 {
		return nominal, true
	}
	rendered, rendered_ok := semantic.render_member_type(state.artifact, goal, state.description, scratch)
	if !rendered_ok || len(rendered) == 0 {
		return "", false
	}
	return rendered, true
}

// Evaluates one value with an optional composite goal: typeless
// literals elaborate against the goal while every other shape
// evaluates unchanged. The goal binds only the exact node;
// nested values keep their own entries. Saved and restored
// around the evaluation so siblings see no goal.
@(private="package")
check_eval_goal :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, goal: semantic.Type_ID, scratch: mem.Allocator) -> Check_Value {
	inner := body_unwrap_value(nodes, id)
	if inner != id {
		if node, ok := check_at(nodes, inner); ok && node.kind == .Implicit_Selector_Expression {
			value := check_eval_goal(state, nodes, inner, goal, scratch)
			outer, outer_ok := check_at(nodes, id)
			if !outer_ok {return {ok = false}}
			spelling, spelling_ok := check_node_text(state, outer)
			if !spelling_ok {return {ok = false}}
			value.spelling = spelling
			return value
		}
	}
	if node, ok := check_at(nodes, id); ok && node.kind == .Implicit_Selector_Expression && goal != 0 {
		current, identity_error := semantic.type_identity(state.artifact, goal)
		if identity_error != .None || current == 0 {state.error = .Artifact_Failure; return {ok = false}}
		info, info_error := semantic.type_info(state.artifact, current)
		if info_error != .None {state.error = .Artifact_Failure; return {ok = false}}
		for info.kind == .Distinct {
			current, identity_error = semantic.type_identity(state.artifact, info.elem_a)
			if identity_error != .None || current == 0 {state.error = .Artifact_Failure; return {ok = false}}
			info, info_error = semantic.type_info(state.artifact, current)
			if info_error != .None {state.error = .Artifact_Failure; return {ok = false}}
		}
		if info.kind == .Enum || info.kind == .Union {
			parts: [2]syntax.Node_ID
			if check_children(nodes, id, parts[:]) != 2 {return {ok = false}}
			name, name_ok := check_at(nodes, parts[1])
			if !name_ok || name.kind != .Name {return {ok = false}}
			field, field_ok := check_node_text(state, name)
			spelling, spelling_ok := check_node_text(state, node)
			if !field_ok || !spelling_ok {return {ok = false}}
			if info.kind == .Enum {
				type_name, type_ok := semantic.render_member_type(state.artifact, goal, state.description, scratch)
				if !type_ok {return {ok = false}}
				selected, found, error := semantic.check_implicit_enum_selector(state.artifact, goal, type_name, field, name.span, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, found, error) {return {ok = false}}
				return Check_Value{operand = selected, spelling = spelling, poisoned = found > 0, ok = true}
			}
			selected, matches, error := semantic.implicit_union_enum_member(state.artifact, goal, field)
			if error != .None {state.error = .Artifact_Failure; return {ok = false}}
			if matches == 1 {return Check_Value{operand = selected, spelling = spelling, ok = true}}
		}
	}
	_, bare := composite_bare_list(nodes, id)
	if !bare || goal == 0 {
		return check_eval(state, id, scratch)
	}
	saved_goal, saved_id := state.composite_goal, state.composite_goal_id
	saved_invalid := state.composite_invalid_goal
	state.composite_goal, state.composite_goal_id = goal, id
	state.composite_invalid_goal = false
	value := check_eval(state, id, scratch)
	state.composite_goal, state.composite_goal_id = saved_goal, saved_id
	state.composite_invalid_goal = saved_invalid
	return value
}
@(private="package")
check_composite_expr :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	kids: [2]syntax.Node_ID
	kid_count := check_children(nodes, id, kids[:])
	if kid_count < 0 || kid_count > 2 {
		return {ok = false}
	}
	type_value: Check_Value
	// A bare literal carries only its element list: without the
	// enclosing goal it reports the missing-type shape, while a
	// goal from the declaration, assignment, return, call, or
	// entry around it checks exactly like the headed form. A
	// bare literal after another bare literal reports the
	// invalid-type shape instead.
	if kid_count == 1 {
		list, list_ok := check_at(nodes, kids[0])
		if !list_ok || list.kind != .Element_List {
			return {ok = false}
		}
		if state.composite_goal == 0 || state.composite_goal_id != id {
			if state.composite_invalid_goal && state.composite_goal_id == id {
				found, invalid_error := semantic.check_composite_invalid_goal(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if invalid_error == .Exhausted {
					state.error = .Capacity
					return {ok = false}
				}
				if invalid_error != .None {
					state.error = .Artifact_Failure
					return {ok = false}
				}
				if !check_drain(state, found) {
					return {ok = false}
				}
				text, text_ok := check_node_text(state, node)
				if !text_ok {
					return {ok = false}
				}
				return Check_Value{spelling = text, poisoned = true, ok = true}
			}
			found, missing_error := semantic.check_missing_composite_type(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if missing_error == .Exhausted {
				state.error = .Capacity
				return {ok = false}
			}
			if missing_error != .None {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			if !check_drain(state, found) {
				return {ok = false}
			}
			text, text_ok := check_node_text(state, node)
			if !text_ok {
				return {ok = false}
			}
			return Check_Value{spelling = text, poisoned = true, ok = true}
		}
		rendered, rendered_ok := check_composite_goal_spelling(state, state.composite_goal, scratch)
		if !rendered_ok {
			return {ok = false}
		}
		type_value = Check_Value{operand = {type = state.composite_goal}, spelling = rendered, ok = true}
		kids = [2]syntax.Node_ID{0, kids[0]}
	} else {
		list, list_ok := check_at(nodes, kids[1])
		if !list_ok || list.kind != .Element_List {
			return {ok = false}
		}
		_ = list
	// A parenthesized head whose inner type does not resolve reports
	// the invalid-type illegal shape at the whole literal span before
	// the inner name reports, matching the reference order.
	paren_head, paren_ok := check_at(nodes, kids[0])
	if !paren_ok {
		return {ok = false}
	}
	if paren_head.kind == .Parenthesized_Expression {
		sides: [1]syntax.Node_ID
		if check_operands(state, kids[0], sides[:]) == 1 && !resolve_has_poly(nodes, sides[0], 0) {
			check_type_conventions(state, nodes, sides[0])
			_, inner_error := resolve_type(state.artifact, state.scope, state.snapshot, nodes, sides[0], state.description, scratch, &state.matrix_dims)
			if inner_error == .Undeclared_Name {
				invalid_found, invalid_error := semantic.check_composite_invalid_head(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, invalid_found, invalid_error) {
					return {ok = false}
				}
			}
		}
	}
	type_value = check_eval(state, kids[0], scratch)
	if !type_value.ok {
		// Type-expression heads (`[3]int`, `[]int`, `map[..]..`)
		// never evaluate as values: resolve the type directly
		// so array, slice, and map literals still check entries.
		// Anything unresolvable keeps the unchecked path, and
		// polymorphic heads stay unchecked with every other
		// generic-body shape.
		if resolve_has_poly(nodes, kids[0], 0) {
			return {ok = false}
		}
		check_type_conventions(state, nodes, kids[0])
		resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, nodes, kids[0], state.description, scratch, &state.matrix_dims)
		if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
			return {ok = false}
		}
		type_value = Check_Value{operand = {type = resolved.pattern}, spelling = resolved.spelling, ok = true}
	}
	if type_value.deferred {
		return {deferred = true, ok = true}
	}
	if type_value.poisoned {
		return {poisoned = true, ok = true}
	}
	// A bare identifier head that evaluated as a value rather
	// than a type reports the head-misuse shape and poisons the
	// literal so entries stay unchecked. Every other non-type
	// head keeps the silent legacy path.
	if !type_value.is_type {
		if head_node, head_ok := check_at(nodes, kids[0]); head_ok && head_node.kind == .Identifier_Expression {
			buffer: [128]u8
			message, message_ok := check_compose_head_misuse(buffer[:], type_value.spelling)
			if !message_ok {
				state.error = .Capacity
				return {ok = false}
			}
			if !check_report(state, head_node.span, "SEM025", message) {
				return {ok = false}
			}
			return Check_Value{spelling = type_value.spelling, poisoned = true, ok = true}
		}
	}
	// A union head (through transparent aliases and distinct
	// bindings) is never a valid composite head: report the
	// invalid shape naming the written head at the whole literal
	// span.
	if union_head, union_ok := check_composite_union_head(state.artifact, type_value.operand.type); union_ok && union_head {
		head_node, head_ok := check_at(nodes, kids[0])
		if !head_ok {
			return {ok = false}
		}
		head_text, head_text_ok := check_node_text(state, head_node)
		if !head_text_ok {
			return {ok = false}
		}
		found, union_error := semantic.check_union_invalid_head(head_text, node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if union_error == .Exhausted {
			state.error = .Capacity
			return {ok = false}
		}
		if union_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		if !check_drain(state, found) {
			return {ok = false}
		}
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return Check_Value{spelling = text, poisoned = true, ok = true}
	}
	}
	fields: [64]semantic.Composite_Field
	field_count, is_struct, fields_error := semantic.composite_fields(state.artifact, type_value.operand.type, fields[:])
	if fields_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if !is_struct || field_count > len(fields) {
		return check_nonstruct_composite(state, node, kids, type_value.operand.type, type_value.spelling, scratch)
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
		entry_goal: semantic.Type_ID
		if positional_count < field_count {
			entry_goal = fields[positional_count].field
		}
		value := check_eval_goal(state, nodes, elements[i], entry_goal, scratch)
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
				if !value.call_binding_failed {
					if !check_report_void_use(state, entry_node.span, value.spelling) {
						return {ok = false}
					}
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
				if !composite_check_operand(state, &failed, fields[positional_count].field, operand, entry_node.span, entry_text, folded, " in a structure literal", scratch) {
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

@(private="package", require_results)
check_semantic_extent :: proc(extent: target.Extent) -> semantic.Extent {
	return {u64(extent.size), u64(extent.align)}
}

@(private="package", require_results)
check_cast_prims :: proc(description: target.Description) -> (semantic.Primitive_Extents, bool) {
	if !target.valid_description(description) {
		return {}, false
	}
	return semantic.Primitive_Extents{
		boolean       = check_semantic_extent(target.basic_layout(description, .Bool)),
		int_8         = check_semantic_extent(target.basic_layout(description, .I8)),
		int_16        = check_semantic_extent(target.basic_layout(description, .I16)),
		int_32        = check_semantic_extent(target.basic_layout(description, .I32)),
		int_64        = check_semantic_extent(target.basic_layout(description, .I64)),
		int_128       = check_semantic_extent(target.basic_layout(description, .I128)),
		pointer_sized = check_semantic_extent(target.basic_layout(description, .Rawptr)),
		float_16      = check_semantic_extent(target.basic_layout(description, .F16)),
		float_32      = check_semantic_extent(target.basic_layout(description, .F32)),
		float_64      = check_semantic_extent(target.basic_layout(description, .F64)),
	}, true
}

// Checks one `cast(T)v` or `transmute(T)v` expression: the goal
// resolves as a type expression (undeclared names report through
// the use checker and poison), the operand evaluates, and the
// semantic cast or transmute checker runs at the operand span
// with the operand source text. Nil casts route to the nil-goal
// checker; nil transmutes take the untyped shape. Findings poison
// the result; tool failures stop the expression silently.
@(private="package")
check_cast_expr :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, spelling: string, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	kids: [3]syntax.Node_ID
	if check_children(nodes, id, kids[:]) != 3 {
		return {ok = false}
	}
	operator, operator_ok := check_at(nodes, kids[0])
	if !operator_ok {
		return {ok = false}
	}
	kind_text, kind_ok := check_node_text(state, operator)
	if !kind_ok || (kind_text != "cast" && kind_text != "transmute") {
		return {ok = false}
	}
	type_argument, argument_ok := check_at(nodes, kids[1])
	if !argument_ok || type_argument.kind != .Type_Argument {
		return {ok = false}
	}
	inner: [1]syntax.Node_ID
	if check_children(nodes, kids[1], inner[:]) != 1 {
		return {ok = false}
	}
	check_type_conventions(state, nodes, inner[0])
	resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, nodes, inner[0], state.description, scratch, &state.matrix_dims)
	if resolve_error == .Undeclared_Name {
		if !generic_report_undeclared(state, resolved.missing_name, resolved.missing_span) {
			return {ok = false}
		}
		return {spelling = spelling, poisoned = true, invalid_cast_type = true, ok = true}
	}
	if resolve_error != .None {
		if resolve_error == .Artifact_Failure {
			state.error = .Artifact_Failure
		}
		return {ok = false}
	}
	if resolved.spec != 0 || resolved.pattern == 0 {
		return {ok = false}
	}
	goal := resolved.pattern
	value := check_eval(state, kids[2], scratch)
	if !value.ok {
		return {ok = false}
	}
	if value.deferred {
		return {deferred = true, ok = true}
	}
	if value.poisoned && value.call_proc == 0 {
		return {spelling = spelling, poisoned = true, invalid_nil_operand = value.invalid_nil_operand, invalid_cast_type = value.invalid_cast_type, ok = true}
	}
	if check_untyped_nil_constant(state, value.operand) {
		return {spelling = spelling, poisoned = true, invalid_nil_operand = true, ok = true}
	}
	target, target_ok := check_at(nodes, kids[2])
	if !target_ok {
		return {ok = false}
	}
	if !check_gate_call_value(state, &value, target.span) {
		return {ok = false}
	}
	if value.gated || value.poisoned {
		return {spelling = spelling, poisoned = true, ok = true}
	}
	operand_spelling, operand_ok := check_node_text(state, target)
	if !operand_ok {
		return {ok = false}
	}
	if kind_text == "transmute" {
		prims, prims_ok := check_cast_prims(state.description)
		if !prims_ok {
			return {ok = false}
		}
		made, made_found, made_error := semantic.check_transmute(state.artifact, goal, value.operand, operand_spelling, prims, target.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, made_found, made_error) {
			return {ok = false}
		}
		if made_found > 0 {
			return {spelling = spelling, poisoned = true, ok = true}
		}
		return Check_Value{operand = made, spelling = spelling, ok = true}
	}
	if value.is_nil {
		made, made_found, made_error := semantic.check_cast_nil(state.artifact, goal, target.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, made_found, made_error) {
			return {ok = false}
		}
		if made_found > 0 {
			return {spelling = spelling, poisoned = true, ok = true}
		}
		return Check_Value{operand = made, spelling = spelling, ok = true}
	}
	made, made_found, made_error := semantic.check_cast(state.artifact, goal, value.operand, operand_spelling, target.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !check_reported(state, made_found, made_error) {
		return {ok = false}
	}
	if made_found > 0 {
		return {spelling = spelling, poisoned = true, ok = true}
	}
	return Check_Value{operand = made, spelling = spelling, ok = true}
}

// Evaluates one `v.(T)` or `v.?` type assertion: the base
// evaluates with call gating, then typed assertions resolve
// their destination while inferred ones check the single
// variant directly. Clean assertions answer the asserted type
// with a boolean second result for multi-value positions;
// failed ones poison. Anything unresolvable keeps the unchecked
// path, and deferred values retry the assertion later.
@(private="package")
check_assertion_expr :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	kids: [3]syntax.Node_ID
	if check_children(nodes, id, kids[:]) != 3 {
		return {ok = false}
	}
	dot, dot_ok := check_at(nodes, kids[1])
	if !dot_ok || dot.kind != .Operator {
		return {ok = false}
	}
	arg, arg_ok := check_at(nodes, kids[2])
	if !arg_ok {
		return {ok = false}
	}
	inferred := arg.kind == .Operator
	if inferred {
		mark, mark_ok := check_node_text(state, arg)
		if !mark_ok || mark != "?" {
			return {ok = false}
		}
	} else if arg.kind != .Type_Argument {
		return {ok = false}
	}
	base := check_eval(state, kids[0], scratch)
	if !base.ok {
		return {ok = false}
	}
	if base.deferred {
		return {deferred = true, ok = true}
	}
	base_node, base_ok := check_at(nodes, kids[0])
	if !base_ok {
		return {ok = false}
	}
	if !check_gate_call_value(state, &base, base_node.span) {
		return {ok = false}
	}
	if base.gated {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return {operand = base.operand, spelling = text, ok = true, call_proc = base.call_proc, gated = true}
	}
	if base.invalid_nil_operand || check_untyped_nil_constant(state, base.operand) {
		return check_invalid_nil_projection(state, node)
	}
	if base.invalid_cast_type {
		return check_invalid_cast_projection(state, node)
	}
	if base.poisoned {
		return {poisoned = true, ok = true}
	}
	base_spelling, base_text_ok := check_node_text(state, base_node)
	if !base_text_ok {
		return {ok = false}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	if base.is_type {
		found, type_error := semantic.check_assert_not_expression(base_spelling, base_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, type_error) {
			return {ok = false}
		}
		return {spelling = text, poisoned = true, ok = true}
	}
	if base.is_nil {
		found, nil_error := semantic.check_assert_nil(base_spelling, base_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, nil_error) {
			return {ok = false}
		}
		return {spelling = text, poisoned = true, ok = true}
	}
	if state.bool_type == 0 {
		boolean, boolean_error := semantic.artifact_type(state.artifact, .Boolean)
		if boolean_error != .None || boolean == 0 {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		state.bool_type = boolean
	}
	if inferred {
		made, made_found, made_error := semantic.check_assert_inferred(state.artifact, base.operand, base_spelling, base_node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, made_found, made_error) {
			return {ok = false}
		}
		if made_found > 0 {
			return {spelling = text, poisoned = true, ok = true}
		}
		return Check_Value{operand = made, spelling = text, ok = true, assert_second = state.bool_type}
	}
	inner: [1]syntax.Node_ID
	if check_children(nodes, kids[2], inner[:]) != 1 {
		return {ok = false}
	}
	check_type_conventions(state, nodes, inner[0])
	resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, nodes, inner[0], state.description, scratch, &state.matrix_dims)
	if resolve_error == .Undeclared_Name {
		if check_defer_name(state, "", resolved.missing_name) {
			return {deferred = true, ok = true}
		}
		if found, lookup_error := semantic.lookup_name(state.artifact, state.scope, resolved.missing_name); lookup_error == .None && found != 0 {
			if kind, kind_error := semantic.symbol_kind(state.artifact, found); kind_error == .None && kind != .Type_Name {
				return check_assert_bad_name(state, nodes, inner[0], base_spelling, base_node.span, text)
			}
		}
		if !check_assert_undeclared(state, nodes, inner[0], resolved.missing_name, base_spelling, base_node.span) {
			return {ok = false}
		}
		return Check_Value{spelling = text, poisoned = true, ok = true}
	}
	if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
		if resolve_error == .Artifact_Failure {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		return check_assert_bad_arg(state, nodes, inner[0], base_spelling, base_node.span, text, scratch)
	}
	made, made_found, made_error := semantic.check_assert_typed(state.artifact, base.operand, base_spelling, resolved.pattern, resolved.spelling, base_node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !check_reported(state, made_found, made_error) {
		return {ok = false}
	}
	if made_found > 0 {
		return {spelling = text, poisoned = true, ok = true}
	}
	return Check_Value{operand = made, spelling = text, ok = true, assert_second = state.bool_type}
}

// Reports one assertion with an undeclared type argument: the
// base takes the invalid-type shape first, then the name reports
// through the ordinary use entry. Answers false only on tool
// failure.
@(private="package")
check_assert_undeclared :: proc(state: ^Check_State, nodes: []syntax.Node, inner: syntax.Node_ID, name, base_spelling: string, base_span: source.Span) -> bool {
	invalid_found, invalid_error := semantic.check_assert_invalid(base_spelling, base_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !check_reported(state, invalid_found, invalid_error) {
		return false
	}
	arg_node, arg_ok := check_at(nodes, inner)
	span := base_span
	if arg_ok {
		span = arg_node.span
	}
	if !generic_report_undeclared(state, name, span) {
		return false
	}
	return true
}

// Reports one assertion naming a declared non-type: the base
// takes the invalid-type shape first, then the name reports the
// used-as-a-type shape at its own span. Answers the poisoned
// literal.
@(private="package")
check_assert_bad_name :: proc(state: ^Check_State, nodes: []syntax.Node, inner: syntax.Node_ID, base_spelling: string, base_span: source.Span, text: string) -> Check_Value {
	invalid_found, invalid_error := semantic.check_assert_invalid(base_spelling, base_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !check_reported(state, invalid_found, invalid_error) {
		return {ok = false}
	}
	arg_node, arg_ok := check_at(nodes, inner)
	if !arg_ok {
		return {ok = false}
	}
	arg_spelling, arg_text_ok := check_node_text(state, arg_node)
	if !arg_text_ok {
		return {ok = false}
	}
	buffer: [128]u8
	message, message_ok := check_compose_head_misuse(buffer[:], arg_spelling)
	if !message_ok {
		state.error = .Capacity
		return {ok = false}
	}
	if !check_report(state, arg_node.span, "SEM025", message) {
		return {ok = false}
	}
	return Check_Value{spelling = text, poisoned = true, ok = true}
}

// Reports one assertion whose type argument is a value: the base
// takes the invalid-type shape first, then identifiers report the
// used-as-a-type shape while every other value reports the
// not-a-type shape. Anything unevaluated keeps the unchecked
// path. Answers the poisoned literal.
@(private="package")
check_assert_bad_arg :: proc(state: ^Check_State, nodes: []syntax.Node, inner: syntax.Node_ID, base_spelling: string, base_span: source.Span, text: string, scratch: mem.Allocator) -> Check_Value {
	valued := check_eval(state, inner, scratch)
	if !valued.ok {
		return {ok = false}
	}
	if valued.deferred {
		return {deferred = true, ok = true}
	}
	if valued.poisoned || valued.is_type {
		if valued.poisoned {
			return {spelling = text, poisoned = true, ok = true}
		}
		return {ok = false}
	}
	arg_node, arg_ok := check_at(nodes, inner)
	if !arg_ok {
		return {ok = false}
	}
	if valued.call_proc != 0 {
		if !check_gate_call_value(state, &valued, arg_node.span) {
			return {ok = false}
		}
		return {spelling = text, poisoned = true, ok = true}
	}
	invalid_found, invalid_error := semantic.check_assert_invalid(base_spelling, base_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !check_reported(state, invalid_found, invalid_error) {
		return {ok = false}
	}
	arg_spelling, arg_text_ok := check_node_text(state, arg_node)
	if !arg_text_ok {
		return {ok = false}
	}
	if arg_node.kind == .Identifier_Expression {
		buffer: [128]u8
		message, message_ok := check_compose_head_misuse(buffer[:], arg_spelling)
		if !message_ok {
			state.error = .Capacity
			return {ok = false}
		}
		if !check_report(state, arg_node.span, "SEM025", message) {
			return {ok = false}
		}
		return Check_Value{spelling = text, poisoned = true, ok = true}
	}
	message, message_ok := check_pool_compose(state, "'", arg_spelling, "' is not a type")
	if !message_ok {
		return {ok = false}
	}
	if !check_report(state, arg_node.span, "SEM025", message) {
		return {ok = false}
	}
	return Check_Value{spelling = text, poisoned = true, ok = true}
}

// Checks one `any` literal: empty lists conclude cleanly as the
// zero value while entries check in order against the first
// entry's style. Entries of the other style report the any-named
// mixture at the entry span; positional entries check their slot
// (slot 0 toward rawptr, slot 1 toward typeid) with later
// positionals left to the arity pass; keyed `data`/`id` entries
// route to their slot while unknown names and repeats report at
// the entry span. Positional-first lists add the arity check:
// single entries report the shortage at the closing brace point
// while long lists whose third entry stays positional report at
// that entry only.
@(private="package")
check_any_composite :: proc(state: ^Check_State, node: syntax.Node, kids: [2]syntax.Node_ID, any_type: semantic.Type_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	elements: [64]syntax.Node_ID
	element_count := check_children(nodes, kids[1], elements[:])
	if element_count < 0 {
		return {ok = false}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	if element_count == 0 {
		return Check_Value{operand = {type = any_type}, spelling = text, ok = true}
	}
	first, first_ok := check_at(nodes, elements[0])
	if !first_ok {
		return {ok = false}
	}
	first_keyed := first.kind == .Element_Value
	failed := false
	seen_data := false
	seen_id := false
	for i := 0; i < element_count; i += 1 {
		entry, entry_ok := check_at(nodes, elements[i])
		if !entry_ok {
			return {ok = false}
		}
		keyed := entry.kind == .Element_Value
		if keyed != first_keyed {
			mix_found, mix_error := semantic.check_any_mixture(entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if mix_error != .None {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			if !composite_drain(state, &failed, mix_found, mix_error) {
				return {ok = false}
			}
			continue
		}
		if keyed {
			switch composite_check_any_keyed(state, &failed, nodes, elements[i], entry, &seen_data, &seen_id, scratch) {
			case .Continue:
			case .Halt:
				return {ok = false}
			case .Deferred:
				return {deferred = true, ok = true}
			case .Poisoned:
				return {spelling = text, poisoned = true, ok = true}
			}
			continue
		}
		if i >= 2 {
			continue
		}
		switch composite_check_any_slot(state, &failed, nodes, i, elements[i], scratch) {
		case .Continue:
		case .Halt:
			return {ok = false}
		case .Deferred:
			return {deferred = true, ok = true}
		case .Poisoned:
			return {spelling = text, poisoned = true, ok = true}
		}
	}
	if !first_keyed && element_count != 2 {
		third_positional := true
		if element_count > 2 {
			third, third_ok := check_at(nodes, elements[2])
			if !third_ok {
				return {ok = false}
			}
			third_positional = third.kind != .Element_Value
		}
		if element_count < 2 || third_positional {
			brace := source.Span{node.span.file, node.span.end - 1, node.span.end}
			if brace.end <= brace.start {
				return {ok = false}
			}
			excess := brace
			if element_count > 2 {
				third, third_ok := check_at(nodes, elements[2])
				if !third_ok {
					return {ok = false}
				}
				excess = third.span
			}
			arity_found, arity_error := semantic.check_any_arity(element_count, brace, excess, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if arity_error != .None {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			if !composite_drain(state, &failed, arity_found, arity_error) {
				return {ok = false}
			}
		}
	}
	if failed {
		return {spelling = text, poisoned = true, ok = true}
	}
	return Check_Value{operand = {type = any_type}, spelling = text, ok = true}
}

// Checks one positional `any` literal entry value against its
// slot, following the entry evaluation path (deferred, poisoned,
// and gated values keep their handling) with nil concluding
// cleanly before the semantic slot check. Findings drain into the
// wire; tool failures stop the composite silently.
@(private="package")
composite_check_any_slot :: proc(state: ^Check_State, failed: ^bool, nodes: []syntax.Node, slot: int, id: syntax.Node_ID, scratch: mem.Allocator) -> Composite_Step {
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
	if value.is_nil {
		return .Continue
	}
	spelling, spelling_ok := check_node_text(state, target)
	if !spelling_ok {
		return .Halt
	}
	found, slot_error := semantic.check_any_slot(state.artifact, slot, value.operand, target.span, spelling, value.folded, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if slot_error != .None {
		state.error = .Artifact_Failure
		return .Halt
	}
	if !composite_drain(state, failed, found, slot_error) {
		return .Halt
	}
	return .Continue
}

// Checks one keyed `any` literal entry: `data` routes to the
// rawptr slot and `id` to the typeid slot with repeats reported,
// while any other name reports unknown and skips its value.
// Malformed entries stop the composite silently. Findings drain
// into the wire; repeats skip their value.
@(private="package")
composite_check_any_keyed :: proc(state: ^Check_State, failed: ^bool, nodes: []syntax.Node, id: syntax.Node_ID, entry: syntax.Node, seen_data, seen_id: ^bool, scratch: mem.Allocator) -> Composite_Step {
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
	slot := -1
	if name == "data" {
		if seen_data^ {
			duplicate_found, duplicate_error := semantic.check_any_field(entry.span, name, true, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if duplicate_error != .None {
				state.error = .Artifact_Failure
				return .Halt
			}
			if !composite_drain(state, failed, duplicate_found, duplicate_error) {
				return .Halt
			}
			return .Continue
		}
		seen_data^ = true
		slot = 0
	} else if name == "id" {
		if seen_id^ {
			duplicate_found, duplicate_error := semantic.check_any_field(entry.span, name, true, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if duplicate_error != .None {
				state.error = .Artifact_Failure
				return .Halt
			}
			if !composite_drain(state, failed, duplicate_found, duplicate_error) {
				return .Halt
			}
			return .Continue
		}
		seen_id^ = true
		slot = 1
	} else {
		unknown_found, unknown_error := semantic.check_any_field(entry.span, name, false, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if unknown_error != .None {
			state.error = .Artifact_Failure
			return .Halt
		}
		if !composite_drain(state, failed, unknown_found, unknown_error) {
			return .Halt
		}
		return .Continue
	}
	return composite_check_any_slot(state, failed, nodes, slot, parts[2], scratch)
}

// Records a checked constant element in the array's element type.
@(private="package")
composite_array_constant :: proc(state: ^Check_State, goal: semantic.Type_ID, operand: semantic.Operand, span: source.Span, scratch: mem.Allocator) -> (semantic.Constant_ID, bool) {
	if operand.constant == 0 { return 0, false }
	constant, info_error := semantic.constant_info(state.artifact, operand.constant)
	if info_error != .None { state.error = .Artifact_Failure; return 0, false }
	if constant.kind == .Nil {
		converted, ok, convert_error := semantic.convert_nil_array_element(state.artifact, operand.constant, goal, state.description, scratch)
		if convert_error != .None { state.error = .Artifact_Failure; return 0, false }
		return converted, ok
	}
	converted, found, err := semantic.check_cast(state.artifact, goal, operand, "", span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if err == .Exhausted { state.error = .Capacity; return 0, false }
	if err != .None { state.error = .Artifact_Failure; return 0, false }
	if found != 0 || converted.constant == 0 { return 0, false }
	return converted.constant, true
}

// Checks one non-struct composite literal: fixed arrays and
// slices check entries against the element type while maps check
// keys and values; anything else keeps the unchecked path.
// Composes one composite-head diagnostic line naming the written
// head spelling into the caller buffer, answering false when it
// does not fit so callers fail closed on capacity.
@(private="package", require_results)
check_compose_head_misuse :: proc(out: []u8, spelling: string) -> (string, bool) {
	before := "'"
	middle := "' used as a type when not a type"
	need := len(before) + len(spelling) + len(middle)
	if need > len(out) {
		return "", false
	}
	at := copy(out, before)
	at += copy(out[at:], spelling)
	at += copy(out[at:], middle)
	return string(out[:at]), true
}

// Entry checking only reports findings: every path answers the
// unchecked result, so downstream behavior never changes.
@(private="package")
check_nonstruct_composite :: proc(state: ^Check_State, node: syntax.Node, kids: [2]syntax.Node_ID, type_id: semantic.Type_ID, head_spelling: string, scratch: mem.Allocator) -> Check_Value {
	canonical, canonical_error := semantic.type_identity(state.artifact, type_id)
	if canonical_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	info, info_error := semantic.type_info(state.artifact, canonical)
	if info_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if info.kind == .Any {
		return check_any_composite(state, node, kids, canonical, scratch)
	}
	nodes := state.active
	if info.kind == .Distinct {
		current := canonical
		for {
			base, base_error := semantic.type_info(state.artifact, current)
			if base_error != .None { state.error = .Artifact_Failure; return {ok = false} }
			if base.kind == .Array {
				return check_array_composite(state, node, nodes, kids, type_id, base.elem_a, base.count, true, scratch)
			}
			if base.kind != .Distinct { break }
			current, base_error = semantic.type_identity(state.artifact, base.elem_a)
			if base_error != .None { state.error = .Artifact_Failure; return {ok = false} }
		}
	}
	// Distinct matrix and union goals check like their base;
	// every other distinct goal keeps the legacy silent path.
	dispatch, dispatch_info := canonical, info
	if info.kind == .Distinct {
		if unwrapped, unwrap_ok := check_composite_unwrap(state, canonical); unwrap_ok {
			if unwrapped_info, unwrapped_error := semantic.type_info(state.artifact, unwrapped); unwrapped_error == .None && (unwrapped_info.kind == .Matrix || unwrapped_info.kind == .Union) {
				dispatch, dispatch_info = unwrapped, unwrapped_info
			}
		}
	}
	#partial switch dispatch_info.kind {
	case .Array:
		return check_array_composite(state, node, nodes, kids, type_id, info.elem_a, info.count, true, scratch)
	case .Slice:
		return check_array_composite(state, node, nodes, kids, type_id, info.elem_a, 0, false, scratch)
	case .Map:
		return check_map_composite(state, node, nodes, kids, type_id, info.elem_a, info.elem_b, scratch)
	case .Bit_Set:
		return check_bit_set_composite(state, node, nodes, kids, canonical, type_id, head_spelling, scratch)
	case .Matrix:
		return check_matrix_composite(state, node, nodes, kids[1], type_id, dispatch_info.rows, dispatch_info.cols, dispatch_info.elem_a, scratch)
	case .Union:
		if kids[0] == 0 {
			return check_union_bare(state, node, nodes, kids[1], type_id, head_spelling, scratch)
		}
	}
	// Scalar and enumeration goals take the reference shapes:
	// empty lists conclude cleanly as the zero value while
	// valued lists report at the whole literal. Every other
	// goal keeps the silent legacy path.
	elements: [64]syntax.Node_ID
	element_count := check_children(nodes, kids[1], elements[:])
	if element_count < 0 {
		return {ok = false}
	}
	handled, scalar_found, scalar_error := semantic.check_composite_scalar(state.artifact, type_id, head_spelling, node.span, element_count == 0, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if scalar_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if !handled {
		return {ok = false}
	}
	if !check_drain(state, scalar_found) {
		return {ok = false}
	}
	if scalar_found > 0 {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return Check_Value{spelling = text, poisoned = true, ok = true}
	}
	return Check_Value{operand = {type = type_id}, spelling = head_spelling, ok = true}
}

// Unwraps one transparent alias and any number of distinct
// bindings. Anything else answers itself. Broken links answer
// zero so callers keep the unchecked path.
@(private="package", require_results)
check_composite_unwrap :: proc(state: ^Check_State, id: semantic.Type_ID) -> (unwrapped: semantic.Type_ID, ok: bool) {
	current, identity_error := semantic.type_identity(state.artifact, id)
	if identity_error != .None || current == 0 {
		return 0, false
	}
	for _ in 0..=8 {
		info, info_error := semantic.type_info(state.artifact, current)
		if info_error != .None {
			return 0, false
		}
		if info.kind != .Distinct {
			return current, true
		}
		if info.elem_a == 0 {
			return 0, false
		}
		current = info.elem_a
	}
	return 0, false
}

// Checks one bare composite literal against a union goal by
// trialing the literal against each variant in declaration order
// with rollback: the first clean fit wins and answers the union
// goal, several clean fits report the ambiguous shape naming
// each fit, and no fit reports the no-variant shape. Empty
// literals conclude cleanly as the zero value without trials.
// Deferred trials retry the composite; anything else failing
// keeps its own path. Findings on every path drain into the
// wire; clean literals answer the union goal while failed ones
// poison, matching the structure-literal tail.
@(private="package")
check_union_bare :: proc(state: ^Check_State, node: syntax.Node, nodes: []syntax.Node, list: syntax.Node_ID, union_goal: semantic.Type_ID, head_spelling: string, scratch: mem.Allocator) -> Check_Value {
	elements: [8]syntax.Node_ID
	element_count := check_children(nodes, list, elements[:])
	if element_count < 0 {
		return {ok = false}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	if element_count == 0 {
		return Check_Value{operand = {type = union_goal}, spelling = text, ok = true}
	}
	variants: [32]semantic.Type_ID
	variant_count, variant_error := semantic.union_variant_types(state.artifact, union_goal, variants[:])
	if variant_error != .None {
		if variant_error == .Too_Large {
			return {ok = false}
		}
		state.error = .Artifact_Failure
		return {ok = false}
	}
	fits: [32]semantic.Type_ID
	fit_count := 0
	for i := 0; i < variant_count; i += 1 {
		variant := variants[i]
		if variant == 0 {
			continue
		}
		unwrapped, unwrap_ok := check_composite_unwrap(state, variant)
		if !unwrap_ok {
			continue
		}
		unwrapped_info, unwrapped_error := semantic.type_info(state.artifact, unwrapped)
		if unwrapped_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		// Nested unions never match bare literals directly.
		if unwrapped_info.kind == .Union {
			continue
		}
		saved_msg, saved_lab, saved_note, saved_pool := state.msg_used, state.lab_used, state.note_used, state.pool_used
		saved_goal, saved_id := state.composite_goal, state.composite_goal_id
		saved_invalid := state.composite_invalid_goal
		list_node, list_ok := check_at(nodes, list)
		if !list_ok || list_node.parent == 0 {
			return {ok = false}
		}
		state.composite_goal, state.composite_goal_id = variant, list_node.parent
		state.composite_invalid_goal = false
		trial := check_composite_expr(state, node, list_node.parent, scratch)
		state.composite_goal, state.composite_goal_id = saved_goal, saved_id
		state.composite_invalid_goal = saved_invalid
		if state.error != .None {
			return {ok = false}
		}
		if trial.deferred {
			state.msg_used, state.lab_used, state.note_used, state.pool_used = saved_msg, saved_lab, saved_note, saved_pool
			return {deferred = true, ok = true}
		}
		if !trial.ok || trial.poisoned || state.msg_used != saved_msg || state.lab_used != saved_lab || state.note_used != saved_note {
			state.msg_used, state.lab_used, state.note_used, state.pool_used = saved_msg, saved_lab, saved_note, saved_pool
			continue
		}
		if fit_count >= len(fits) {
			state.msg_used, state.lab_used, state.note_used, state.pool_used = saved_msg, saved_lab, saved_note, saved_pool
			continue
		}
		fits[fit_count] = variant
		fit_count += 1
	}
	if fit_count == 0 {
		found, no_variant_error := semantic.check_union_no_variant(head_spelling, node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if no_variant_error == .Exhausted {
			state.error = .Capacity
			return {ok = false}
		}
		if no_variant_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		if !check_drain(state, found) {
			return {ok = false}
		}
		return Check_Value{spelling = text, poisoned = true, ok = true}
	}
	if fit_count == 1 {
		return Check_Value{operand = {type = union_goal}, spelling = text, ok = true}
	}
	notes: [34]string
	note_count := 0
	for i := 0; i < fit_count; i += 1 {
		rendered, rendered_ok := semantic.render_member_type(state.artifact, fits[i], state.description, scratch)
		if !rendered_ok || len(rendered) == 0 {
			return {ok = false}
		}
		if note_count + 2 > len(notes) {
			return {ok = false}
		}
		before := "\t"
		need := len(before) + len(rendered)
		composed := make([]u8, need, scratch)
		if composed == nil {
			state.error = .Capacity
			return {ok = false}
		}
		at := copy(composed, before)
		copy(composed[at:], rendered)
		notes[note_count] = string(composed[:need])
		note_count += 1
	}
	suggest_before := "\tSuggestion: name the intended variant, e.g. '"
	suggest_after := "{...}'"
	first, first_ok := semantic.render_member_type(state.artifact, fits[0], state.description, scratch)
	if !first_ok || len(first) == 0 || note_count + 1 > len(notes) {
		return {ok = false}
	}
	suggest_need := len(suggest_before) + len(first) + len(suggest_after)
	suggest := make([]u8, suggest_need, scratch)
	if suggest == nil {
		state.error = .Capacity
		return {ok = false}
	}
	at := copy(suggest, suggest_before)
	at += copy(suggest[at:], first)
	copy(suggest[at:], suggest_after)
	notes[note_count] = string(suggest[:suggest_need])
	note_count += 1
	count_digits: [24]u8
	count_text, count_ok := check_proc_digits(u64(fit_count), count_digits[:])
	if !count_ok || len(count_text) == 0 {
		return {ok = false}
	}
	head := make([]u8, len("Ambiguous compound literal for the union '") + len(head_spelling) + len("'; it matches ") + len(count_text) + len(" variants:"), scratch)
	if head == nil {
		state.error = .Capacity
		return {ok = false}
	}
	at = copy(head, "Ambiguous compound literal for the union '")
	at += copy(head[at:], head_spelling)
	at += copy(head[at:], "'; it matches ")
	at += copy(head[at:], count_text)
	copy(head[at:], " variants:")
	if !check_report_note_list(state, node.span, "SEM027", string(head), notes[:note_count]) {
		return {ok = false}
	}
	return Check_Value{spelling = text, poisoned = true, ok = true}
}

// Checks one bit-set literal: keyed and range entries report at
// their own spans while plain entries convert toward the element
// type (integer `int` for range sets) with out-of-range integer
// constants reported against the recorded bounds. Void and
// multi-result calls take the single-value shapes. Findings drain
// into the wire; clean literals answer the head type while failed
// ones poison, matching the structure-literal tail.
@(private="package")
check_bit_set_composite :: proc(state: ^Check_State, node: syntax.Node, nodes: []syntax.Node, kids: [2]syntax.Node_ID, canonical, type_id: semantic.Type_ID, head_spelling: string, scratch: mem.Allocator) -> Check_Value {
	info, info_error := semantic.type_info(state.artifact, canonical)
	if info_error != .None || info.kind != .Bit_Set {
		return {ok = false}
	}
	elem := info.elem_a
	if elem == 0 {
		integer, integer_error := semantic.artifact_integer(state.artifact, true, 0)
		if integer_error != .None || integer == 0 {
			return {ok = false}
		}
		elem = integer
	}
	elem_spelling, elem_ok := semantic.render_member_type(state.artifact, elem, state.description, scratch)
	if !elem_ok || len(elem_spelling) == 0 {
		return {ok = false}
	}
	elements: [64]syntax.Node_ID
	element_count := check_children(nodes, kids[1], elements[:])
	if element_count < 0 {
		return {ok = false}
	}
	failed := false
	for i := 0; i < element_count; i += 1 {
		entry, entry_ok := check_at(nodes, elements[i])
		if !entry_ok {
			return {ok = false}
		}
		if entry.kind == .Element_Value {
			keyed_found, keyed_error := semantic.check_bit_set_keyed(entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !composite_drain(state, &failed, keyed_found, keyed_error) {
				return {ok = false}
			}
			continue
		}
		before := state.msg_used
		value := check_eval_goal(state, nodes, elements[i], elem, scratch)
		if !value.ok {
			// A silently-failed range entry evaluates its
			// operands first, so their findings report before
			// the operator; clean operands fall to the
			// operator below. Reported failures keep their
			// own findings instead.
			if state.msg_used == before {
				switch check_bit_set_range_operands(state, nodes, elements[i], scratch) {
				case .Continue:
				case .Deferred:
					return {deferred = true, ok = true}
				case .Poisoned:
					failed = true
					continue
				case .Halt:
					return {ok = false}
				}
				if check_bit_set_range_entry(state, nodes, elements[i]) {
					if state.error != .None {
						return {ok = false}
					}
					failed = true
					continue
				}
			}
			return {ok = false}
		}
		if value.deferred {
			return {deferred = true, ok = true}
		}
		if value.poisoned && value.call_proc == 0 {
			continue
		}
		if value.gated {
			continue
		}
		if check_bit_set_range_entry(state, nodes, elements[i]) {
			if state.error != .None {
				return {ok = false}
			}
			failed = true
			continue
		}
		entry_node, entry_at_ok := check_at(nodes, elements[i])
		if !entry_at_ok {
			return {ok = false}
		}
		if value.is_nil {
			// Nil entries report the untyped conversion shape
			// before checking: nil never reaches the value
			// checker, mirroring the `any` slot rule.
			entry_text, entry_text_ok := check_node_text(state, entry_node)
			if !entry_text_ok {
				return {ok = false}
			}
			nil_found, nil_error := semantic.check_bit_set_nil(entry_text, elem_spelling, entry_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !composite_drain(state, &failed, nil_found, nil_error) {
				return {ok = false}
			}
			continue
		}
		if value.call_proc != 0 {
			made, made_ok := check_call_result_count(state, value.call_proc)
			if !made_ok {
				return {ok = false}
			}
			if made == 0 {
				if !check_report_compound_use(state, entry_node.span, value.spelling) {
					return {ok = false}
				}
				failed = true
				continue
			}
			if made > 1 {
				if !check_report_multi_use(state, entry_node.span, value.spelling, made) {
					return {ok = false}
				}
				failed = true
				continue
			}
		}
		if value.poisoned {
			continue
		}
		entry_text, entry_text_ok := check_node_text(state, entry_node)
		if !entry_text_ok {
			return {ok = false}
		}
		type_spelling := ""
		if value.operand.type != 0 {
			rendered, rendered_ok := semantic.render_member_type(state.artifact, value.operand.type, state.description, scratch)
			if !rendered_ok || len(rendered) == 0 {
				rendered, rendered_ok = semantic.render_deref_type(state.artifact, value.operand.type, state.description, scratch)
			}
			if !rendered_ok || len(rendered) == 0 {
				return {ok = false}
			}
			type_spelling = rendered
		}
		entry_found, entry_error := semantic.check_bit_set_value(state.artifact, canonical, elem, elem_spelling, entry_text, value.folded, type_spelling, value.operand, entry_node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !composite_drain(state, &failed, entry_found, entry_error) {
			return {ok = false}
		}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	if failed {
		return Check_Value{spelling = text, poisoned = true, ok = true}
	}
	return Check_Value{operand = {type = type_id}, spelling = text, ok = true}
}

// Evaluates one range entry's operands so their findings report
// before the operator: clean operands answer Continue, findings
// or poisoned values answer Poisoned, deferred values answer
// Deferred, and anything else answers Halt. Non-range entries
// answer Continue so the caller keeps its own path.
@(private="package")
check_bit_set_range_operands :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Composite_Step {
	root := body_unwrap_value(nodes, id)
	range_node, range_ok := check_at(nodes, root)
	if !range_ok || range_node.kind != .Range_Expression {
		return .Continue
	}
	kids: [4]syntax.Node_ID
	count := check_children(nodes, root, kids[:])
	if count < 0 {
		return .Halt
	}
	operands: [2]syntax.Node_ID
	operand_count := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return .Halt
		}
		if child.kind == .Operator {
			continue
		}
		if operand_count >= len(operands) {
			return .Halt
		}
		operands[operand_count] = kids[i]
		operand_count += 1
	}
	if operand_count != 2 {
		return .Halt
	}
	concluded := false
	for o := 0; o < 2; o += 1 {
		before := state.msg_used
		value := check_eval(state, operands[o], scratch)
		if state.error != .None {
			return .Halt
		}
		if !value.ok {
			return .Halt
		}
		if value.deferred {
			return .Deferred
		}
		if value.poisoned || value.gated || state.msg_used != before {
			concluded = true
		}
	}
	if concluded {
		return .Poisoned
	}
	return .Continue
}

// Reports one range entry in a bit-set literal at its operator
// span, answering whether the entry was a range. Anything else
// answers false so the caller keeps its own path.
@(private="package")
check_bit_set_range_entry :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> bool {
	root := body_unwrap_value(nodes, id)
	range_node, range_ok := check_at(nodes, root)
	if !range_ok || range_node.kind != .Range_Expression {
		return false
	}
	kids: [4]syntax.Node_ID
	count := check_children(nodes, root, kids[:])
	operator: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return false
		}
		if child.kind == .Operator {
			if operator != 0 {
				return false
			}
			operator = kids[i]
		}
	}
	if operator == 0 {
		return false
	}
	op_node, op_ok := check_at(nodes, operator)
	if !op_ok {
		return false
	}
	op_text, text_ok := check_node_text(state, op_node)
	if !text_ok || len(op_text) == 0 {
		return false
	}
	found, op_error := semantic.check_bit_set_operator(op_text, op_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if found != 1 || op_error == .Exhausted {
		state.error = .Capacity
		return true
	}
	if op_error != .None {
		state.error = .Artifact_Failure
		return true
	}
	if !check_drain(state, found) {
		state.error = .Capacity
		return true
	}
	return true
}

// Checks a bare array element against its supplied element type.
@(private="package")
check_array_element_goal :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, goal: semantic.Type_ID, scratch: mem.Allocator) -> Check_Value {
	// Parentheses preserve a contextual literal's goal and spelling.
	inner_id := id
	for {
		inner_node, inner_ok := check_at(nodes, inner_id)
		if !inner_ok || inner_node.kind != .Parenthesized_Expression { break }
		child: [1]syntax.Node_ID
		if check_operands(state, inner_id, child[:]) != 1 { break }
		inner_id = child[0]
	}
	if inner_id != id {
		inner_node, inner_ok := check_at(nodes, inner_id)
		parts: [2]syntax.Node_ID
		if inner_ok && inner_node.kind == .Composite_Expression && check_children(nodes, inner_id, parts[:]) == 1 {
			list, list_ok := check_at(nodes, parts[0])
			if list_ok && list.kind == .Element_List {
				value := check_array_element_goal(state, nodes, inner_id, goal, scratch)
				outer, outer_ok := check_at(nodes, id)
				if !outer_ok { return {ok = false} }
				spelling, spelling_ok := check_node_text(state, outer)
				if !spelling_ok { return {ok = false} }
				value.spelling = spelling
				return value
			}
		}
	}
	node, node_ok := check_at(nodes, id)
	if node_ok && node.kind == .Composite_Expression && goal != 0 {
		children: [2]syntax.Node_ID
		if check_children(nodes, id, children[:]) == 1 {
			list, list_ok := check_at(nodes, children[0])
			if list_ok && list.kind == .Element_List {
				current, err := semantic.type_identity(state.artifact, goal)
				if err != .None { state.error = .Artifact_Failure; return {ok = false} }
				for {
					info, info_error := semantic.type_info(state.artifact, current)
					if info_error != .None { state.error = .Artifact_Failure; return {ok = false} }
					if info.kind == .Array || info.kind == .Slice {
						return check_array_composite(state, node, nodes, [2]syntax.Node_ID{0, children[0]}, goal, info.elem_a, info.count, info.kind == .Array, scratch)
					}
					if info.kind != .Distinct { break }
					current, err = semantic.type_identity(state.artifact, info.elem_a)
					if err != .None { state.error = .Artifact_Failure; return {ok = false} }
				}
			}
		}
	}
	return check_eval_goal(state, nodes, id, goal, scratch)
}


// Recognizes bounded scalar entry syntax for zero-array bounds precedence.
@(private="package")
array_extra_expression_safe :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, depth: int) -> bool {
	if depth >= 16 {return false}
	node, ok := check_at(nodes, id)
	if !ok {return false}
	#partial switch node.kind {
	case .Literal_Expression:
		return true
	case .Identifier_Expression:
		name, name_ok := check_node_text(state, node)
		if !name_ok {return false}
		symbol, err := semantic.lookup_name(state.artifact, state.scope, name)
		if err != .None && err != .Unresolved {state.error = .Artifact_Failure; return false}
		if symbol != 0 {
			kind, kind_error := semantic.symbol_kind(state.artifact, symbol)
			if kind_error != .None {state.error = .Artifact_Failure; return false}
			if kind == .Type_Name {return false}
			type, type_error := semantic.symbol_type(state.artifact, symbol)
			if type_error != .None {state.error = .Artifact_Failure; return false}
			return type != 0
		}
		if check_select_pending(state, name) {return false}
		builtin_resolver := Resolver{artifact = state.artifact}
		_, builtin := resolve_builtin(&builtin_resolver, name)
		return !builtin
	case .Parenthesized_Expression:
		kids: [4]syntax.Node_ID
		count := check_children(nodes, id, kids[:])
		if count < 0 {return false}
		inner: syntax.Node_ID
		for i in 0..<count {
			child, child_ok := check_at(nodes, kids[i])
			if !child_ok {return false}
			if child.kind == .Operator {continue}
			if inner != 0 {return false}
			inner = kids[i]
		}
		return inner != 0 && array_extra_expression_safe(state, nodes, inner, depth + 1)
	case .Unary_Expression:
		kids: [2]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 2 {return false}
		op, op_ok := check_at(nodes, kids[0])
		if !op_ok || op.kind != .Operator {return false}
		text, text_ok := check_node_text(state, op)
		if text_ok && text == "!" && depth == 0 {
			operand, operand_ok := check_at(nodes, kids[1])
			if !operand_ok || operand.kind != .Literal_Expression {return false}
			if int(operand.tokens.start) >= len(state.tokens) {return false}
			#partial switch state.tokens[int(operand.tokens.start)].kind {
			case .Integer, .Rune: return true
			}
			return false
		}
		return text_ok && (text == "+" || text == "-") && array_extra_expression_safe(state, nodes, kids[1], depth + 1)
	case .Call_Expression:
		kids: [2]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 2 {return false}
		callee, callee_ok := check_at(nodes, kids[0])
		list, list_ok := check_at(nodes, kids[1])
		if !callee_ok || callee.kind != .Identifier_Expression || !list_ok || list.kind != .Argument_List {return false}
		args: [1]syntax.Node_ID
		if check_children(nodes, kids[1], args[:]) != 0 {return false}
		name, name_ok := check_node_text(state, callee)
		if !name_ok || check_select_pending(state, name) {return false}
		symbol, err := semantic.lookup_name(state.artifact, state.scope, name)
		if err != .None && err != .Unresolved {state.error = .Artifact_Failure; return false}
		if symbol != 0 {return false}
		builtin_resolver := Resolver{artifact = state.artifact}
		_, builtin := resolve_builtin(&builtin_resolver, name)
		return !builtin
	case .Binary_Expression:
		kids: [3]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 3 {return false}
		op, op_ok := check_at(nodes, kids[1])
		if !op_ok || op.kind != .Operator {return false}
		text, text_ok := check_node_text(state, op)
		if !text_ok || (text != "+" && text != "-" && text != "*" && text != "/" && text != "%") {return false}
		return array_extra_expression_safe(state, nodes, kids[0], depth + 1) && array_extra_expression_safe(state, nodes, kids[2], depth + 1)
	}
	return false
}

// Checks one array or slice literal: positional entries convert
// toward the element type with per-entry bounds past a fixed
// count, short counts report at the whole literal, and keyed
// entries check as constant-integer designators. The first entry
// sets the keyed or positional mode; minority keyed values count
// positionally without converting while positional entries after
// a keyed one only report mixture. Findings drain into the wire;
// clean literals answer the head type while failed ones poison,
// matching the structure-literal tail.
@(private="package")
check_array_composite :: proc(state: ^Check_State, node: syntax.Node, nodes: []syntax.Node, kids: [2]syntax.Node_ID, type_id: semantic.Type_ID, elem: semantic.Type_ID, count: u64, fixed: bool, scratch: mem.Allocator) -> Check_Value {
	element_count := 0
	for item in nodes { if item.parent == kids[1] { element_count += 1 } }
	elements := make([]syntax.Node_ID, element_count, scratch)
	constant_elements := make([]semantic.Array_Constant_Element, element_count, scratch)
	seen := make([]Designator_Index, element_count, scratch)
	if element_count > 0 && (elements == nil || constant_elements == nil || seen == nil) {
		state.error = .Capacity
		return {ok = false}
	}
	if check_children(nodes, kids[1], elements) != element_count { return {ok = false} }
	failed := false
	invalid_element := false
	nonconstant_element := false
	unsafe_structure := false
	nested_value_failure := false
	constant_count := 0
	all_constant := fixed && (element_count > 0 || count == 0)
	positional_count := 0
	mode_keyed := false
	entries_seen := false
	seen_count := 0
	for i := 0; i < element_count; i += 1 {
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
			if keyed {
				// A minority keyed value counts positionally:
				// its key drops unevaluated and its value drops
				// unconverted, matching the reference.
				positional_count += 1
			}
			continue
		}
		if keyed {
			keyed_value: semantic.Operand
			keyed_index: u64
			keyed_structural := false
			keyed_structural_only := false
			keyed_value_failure := false
			switch composite_check_array_keyed(state, &failed, nodes, elements[i], entry, elem, count, fixed, seen[:], &seen_count, scratch, &keyed_index, &keyed_value, &invalid_element, &keyed_structural, &keyed_structural_only, &keyed_value_failure) {
			case .Continue:
				if keyed_value.type != 0 && keyed_value.constant == 0 { nonconstant_element = true }
				if all_constant {
					constant, ok := composite_array_constant(state, elem, keyed_value, entry.span, scratch)
					if !ok { all_constant = false } else {
						constant_elements[constant_count] = {index = keyed_index, value = constant}
						constant_count += 1
					}
				}
				if state.error != .None { return {ok = false} }
				continue
			case .Halt:
				return {ok = false}
			case .Deferred:
				return {deferred = true, ok = true}
			case .Poisoned:
				failed = true
				if keyed_value_failure { nested_value_failure = true }
				if keyed_structural && !keyed_structural_only { unsafe_structure = true }
				if !keyed_structural { invalid_element = true }
				all_constant = false
				continue
			}
		}
		bounds_reported := false
		unary_not_default := false
		unary_not_constant_default := false
		if state.default_zero_span.file != 0 && entry.kind == .Unary_Expression {
			if op, op_ok := check_operator_child(state, elements[i]); op_ok {
				if text, text_ok := check_node_text(state, op); text_ok && text == "!" {
					builtin_resolver := Resolver{artifact = state.artifact}
					integer_type, integer_ok := resolve_builtin(&builtin_resolver, "int")
					if !integer_ok {state.error = .Artifact_Failure; return {ok = false}}
					equal, equal_err := semantic.types_equal(state.artifact, elem, integer_type)
					if equal_err != .None {state.error = .Artifact_Failure; return {ok = false}}
					unary_not_constant_default = equal && element_count == 1 && node.span == state.default_zero_span
					unary_not_default = !unary_not_constant_default
				}
			}
		}
		if fixed && count == 0 && u64(positional_count) >= count && !unary_not_default && array_extra_expression_safe(state, nodes, elements[i], 0) {
			#partial switch entry.kind {
			case .Identifier_Expression, .Binary_Expression, .Unary_Expression, .Parenthesized_Expression, .Call_Expression:
				extra_found, extra_error := semantic.check_array_extra(u64(positional_count), count, entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if extra_error != .None {if !composite_drain(state, &failed, extra_found, extra_error) {return {ok = false}}}
				already_bounds, other_error := false, false
				for j in 0..<state.msg_used {
					message := state.messages[j]
					if message.severity != .Error || message.primary.file != entry.span.file || message.primary.start != entry.span.start {continue}
					if extra_found > 0 && message.code == state.wire_messages[0].code && message.primary == entry.span && message.message == state.wire_messages[0].message {
						already_bounds = true
					} else {other_error = true}
				}
				if !other_error {
					if already_bounds {failed = true} else if !composite_drain(state, &failed, extra_found, extra_error) {return {ok = false}}
					bounds_reported = true
				}
			}
		}
		if state.error != .None {return {ok = false}}
		saved_extra_site := state.array_extra_site
		saved_merge_notes := state.array_extra_merge_notes
		if bounds_reported {state.array_extra_site = entry.span}
		state.array_extra_merge_notes = false
		if bounds_reported && entry.kind == .Unary_Expression {
			op, op_ok := check_operator_child(state, elements[i])
			if op_ok {if text, text_ok := check_node_text(state, op); text_ok && text == "!" {state.array_extra_merge_notes = true}}
		}
		value := check_array_element_goal(state, nodes, elements[i], elem, scratch)
		state.array_extra_site = saved_extra_site
		state.array_extra_merge_notes = saved_merge_notes
		if !value.ok {
			return {ok = false}
		}
		if value.deferred {
			return {deferred = true, ok = true}
		}
		if value.poisoned && value.call_proc == 0 {
			if value.structural_failure {
				failed = true
				if value.contains_value_failure { nested_value_failure = true }
				if !value.structural_only { unsafe_structure = true }
			} else if !unary_not_constant_default || !bounds_reported { nonconstant_element = true }
			all_constant = false
			// A poisoned entry already reported at its own
			// site: it still fills its slot while later
			// entries keep checking, matching the reference.
			positional_count += 1
			continue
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
				if !bounds_reported && !value.call_binding_failed {
					if !check_report_void_use(state, entry_node.span, value.spelling) {
						return {ok = false}
					}
				}
				value.gated = true
			}
		}
		entry_text, entry_text_ok := check_node_text(state, entry_node)
		if !entry_text_ok {
			return {ok = false}
		}
		if value.poisoned && !value.gated {
			all_constant = false
			positional_count += 1
			continue
		}
		if value.operand.constant == 0 && !value.is_nil { nonconstant_element = true }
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
		if fixed && u64(positional_count) >= count {
			if value.is_nil { nonconstant_element = true }
			// A discrete entry past the count reports bounds
			// without converting; spliced call results below
			// always convert per result, matching the reference.
			if !bounds_reported {
				extra_found, extra_error := semantic.check_array_extra(u64(positional_count), count, entry_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !composite_drain(state, &failed, extra_found, extra_error) {
					return {ok = false}
				}
			}
			positional_count += 1
			continue
		}
		for w := 0; w < width; w += 1 {
			operand := value.operand
			folded := value.folded
			if result_count > 0 {
				operand = semantic.Operand{type = results[w]}
				folded = ""
			}
			if !skip {
				entry_failed := false
				if value.is_nil {
					nil_found: int
					nil_error: semantic.Error
					operand, nil_found, nil_error = semantic.check_composite_nil(state.artifact, elem, entry_node.span, entry_text, "", state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
					if !composite_drain(state, &entry_failed, nil_found, nil_error) { return {ok = false} }
					if operand.constant == 0 { nonconstant_element = true }
				} else if !composite_check_operand(state, &entry_failed, elem, operand, entry_node.span, entry_text, folded, " in an array literal", scratch) {
					return {ok = false}
				}
				if entry_failed { failed = true; invalid_element = true }
			}
			if all_constant {
				constant, ok := composite_array_constant(state, elem, operand, entry_node.span, scratch)
				if !ok || skip { all_constant = false } else {
					constant_elements[constant_count] = {index = u64(positional_count), value = constant}
					constant_count += 1
				}
				if state.error != .None { return {ok = false} }
			}
			positional_count += 1
		}
	}
	too_few := !mode_keyed && fixed && positional_count > 0 && u64(positional_count) < count
	if too_few {
		few_found, few_error := semantic.check_array_few(count, positional_count, node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !composite_drain(state, &failed, few_found, few_error) {
			return {ok = false}
		}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	if failed {
		if (invalid_element || nonconstant_element || nested_value_failure) && !too_few { return Check_Value{operand = {type = type_id}, spelling = text, ok = true} }
		return Check_Value{spelling = text, poisoned = true, structural_failure = true, structural_only = !invalid_element && !nonconstant_element && !unsafe_structure, contains_value_failure = invalid_element || nonconstant_element || nested_value_failure, ok = true}
	}
	if fixed && element_count == 0 && count > 0 && state.default_zero_span.file != 0 && node.span == state.default_zero_span {
		zero := composite_zero_value(state, elem, 0)
		if state.error != .None { return {ok = false} }
		if zero != 0 {
			constant, err := semantic.artifact_constant_array_fill(state.artifact, type_id, zero)
			if err != .None { state.error = .Artifact_Failure; return {ok = false} }
			return Check_Value{operand = {type = type_id, constant = constant}, spelling = text, ok = true}
		}
	}
	if all_constant {
		constant, err := semantic.artifact_constant_array(state.artifact, type_id, constant_elements[:constant_count])
		if err != .None { state.error = .Artifact_Failure; return {ok = false} }
		return Check_Value{operand = {type = type_id, constant = constant}, spelling = text, ok = true}
	}
	return Check_Value{operand = {type = type_id}, spelling = text, ok = true}
}

@(private="package", require_results)
composite_zero_value :: proc(state: ^Check_State, type: semantic.Type_ID, depth: int) -> semantic.Constant_ID {
	if depth > 64 { return 0 }
	current, identity_error := semantic.type_identity(state.artifact, type)
	if identity_error != .None { state.error = .Artifact_Failure; return 0 }
	for _ in 0..=64 {
		info, info_error := semantic.type_info(state.artifact, current)
		if info_error != .None { state.error = .Artifact_Failure; return 0 }
		if info.kind == .Distinct { current = info.elem_a; continue }
		constant: semantic.Constant_ID
		err: semantic.Error
		#partial switch info.kind {
		case .Integer:
			constant, err = semantic.artifact_constant_integer(state.artifact, type, "0")
		case .Boolean:
			constant, err = semantic.artifact_constant_boolean(state.artifact, type, "false")
		case .Float:
			constant, err = semantic.artifact_constant_bits(state.artifact, type, info.bits, 0)
		case .String:
			constant, err = semantic.artifact_constant_string(state.artifact, type, "")
		case .Array:
			if info.count == 0 {
				constant, err = semantic.artifact_constant_array(state.artifact, type, nil)
			} else {
				element := composite_zero_value(state, info.elem_a, depth + 1)
				if element == 0 { return 0 }
				constant, err = semantic.artifact_constant_array_fill(state.artifact, type, element)
			}
		case:
			return 0
		}
		if err != .None { state.error = .Artifact_Failure; return 0 }
		return constant
	}
	return 0
}

// One array designator index: the wrapped sixty-four-bit value
// with its sign, matching the reference's wrapping key parse.
Designator_Index :: struct {
	negative:  bool,
	magnitude: u64,
}

// Parses one designator key spelling as a wrapping sixty-four-bit
// index with its sign: an optional `+`/`-` prefix with ASCII
// digits accumulates modulo 2^64, so huge keys wrap exactly like
// the reference. Anything else fails closed.
@(private="package", require_results)
composite_parse_designator_index :: proc(text: string) -> (index: Designator_Index, ok: bool) {
	if len(text) == 0 {
		return {}, false
	}
	at := 0
	negative := false
	if text[at] == '-' {
		negative = true
		at += 1
	} else if text[at] == '+' {
		at += 1
	}
	if at >= len(text) {
		return {}, false
	}
	magnitude: u64 = 0
	for i := at; i < len(text); i += 1 {
		digit := text[i]
		if digit < '0' || digit > '9' {
			return {}, false
		}
		magnitude = magnitude * 10 + u64(digit - '0')
	}
	if magnitude == 0 {
		negative = false
	}
	return Designator_Index{negative = negative, magnitude = magnitude}, true
}

// Checks one array designator entry: the key evaluates and must
// be a constant integer, repeats and out-of-range indices report
// at the whole entry, and the value converts toward the element
// type. Unknown shapes stop the composite silently; deferred and
// poisoned keys propagate without invoking the checker.
@(private="package")
composite_check_array_keyed :: proc(state: ^Check_State, failed: ^bool, nodes: []syntax.Node, id: syntax.Node_ID, entry: syntax.Node, elem: semantic.Type_ID, count: u64, fixed: bool, seen: []Designator_Index, seen_count: ^int, scratch: mem.Allocator, out_index: ^u64, out_value: ^semantic.Operand, invalid_element, structural_failure, structural_only, value_failure: ^bool) -> Composite_Step {
	parts: [3]syntax.Node_ID
	if check_children(nodes, id, parts[:]) != 3 {
		return .Halt
	}
	separator, separator_ok := check_at(nodes, parts[1])
	if !separator_ok || separator.kind != .Operator {
		return .Halt
	}
	mark, mark_ok := check_node_text(state, separator)
	if !mark_ok || mark != "=" {
		return .Halt
	}
	key := check_eval(state, parts[0], scratch)
	if !key.ok {
		return .Halt
	}
	if key.deferred {
		return .Deferred
	}
	if key.poisoned && key.call_proc == 0 {
		// A poisoned key already reported at its own site:
		// later entries still check, matching the reference.
		failed^ = true
		return .Continue
	}
	key_node, key_at_ok := check_at(nodes, parts[0])
	if !key_at_ok {
		return .Halt
	}
	if !check_gate_call_value(state, &key, key_node.span) {
		return .Halt
	}
	if key.gated {
		failed^ = true
		return .Continue
	}
	if key.poisoned {
		failed^ = true
		return .Continue
	}
	if key.operand.constant == 0 {
		field_found, field_error := semantic.check_array_field(entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !composite_drain(state, failed, field_found, field_error) {
			return .Halt
		}
		return .Continue
	}
	const_info, const_error := semantic.constant_info(state.artifact, key.operand.constant)
	if const_error != .None {
		state.error = .Artifact_Failure
		return .Halt
	}
	if const_info.kind != .Integer || len(key.folded) == 0 {
		field_found, field_error := semantic.check_array_field(entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !composite_drain(state, failed, field_found, field_error) {
			return .Halt
		}
		return .Continue
	}
	index, index_ok := composite_parse_designator_index(key.folded)
	if !index_ok {
		field_found, field_error := semantic.check_array_field(entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !composite_drain(state, failed, field_found, field_error) {
			return .Halt
		}
		return .Continue
	}
	kind := "slice"
	if fixed {
		kind = "array"
		if index.negative || index.magnitude >= count {
			// Out-of-range designators report bounds without
			// recording: repeats of them report bounds again,
			// matching the reference.
			bound_found, bound_error := semantic.check_array_designator(index.negative, index.magnitude, count, entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !composite_drain(state, failed, bound_found, bound_error) {
				return .Halt
			}
			return .Continue
		}
	}
	for i := 0; i < seen_count^; i += 1 {
		if seen[i] == index {
			dup_found, dup_error := semantic.check_array_duplicate(index.magnitude, kind, entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !composite_drain(state, failed, dup_found, dup_error) {
				return .Halt
			}
			return .Continue
		}
	}
	if seen_count^ < len(seen) {
		seen[seen_count^] = index
		seen_count^ += 1
	}
	out_index^ = index.magnitude
	return composite_check_value(state, failed, nodes, elem, parts[2], " in an array literal", "", scratch, out_value, invalid_element, structural_failure, structural_only, value_failure)
}

// Checks one keyed matrix entry: the key evaluates and must be a
// constant integer designator inside the flat cell count, with
// out-of-range indices reporting bounds and repeats reporting
// duplicates at the whole entry span; non-integer keys report the
// array field shape, matching the reference. The value converts
// toward the element type with the matrix place tail. Findings
// drain into the wire; clean entries keep walking while deferred
// values retry the composite later.
@(private="package")
composite_check_matrix_keyed :: proc(state: ^Check_State, failed: ^bool, nodes: []syntax.Node, id: syntax.Node_ID, entry: syntax.Node, elem: semantic.Type_ID, count: u64, seen: []Designator_Index, seen_count: ^int, scratch: mem.Allocator) -> Composite_Step {
	parts: [3]syntax.Node_ID
	if check_children(nodes, id, parts[:]) != 3 {
		return .Halt
	}
	separator, separator_ok := check_at(nodes, parts[1])
	if !separator_ok || separator.kind != .Operator {
		return .Halt
	}
	mark, mark_ok := check_node_text(state, separator)
	if !mark_ok || mark != "=" {
		return .Halt
	}
	key := check_eval_goal(state, nodes, parts[0], 0, scratch)
	if !key.ok {
		return .Halt
	}
	if key.deferred {
		return .Deferred
	}
	if key.poisoned && key.call_proc == 0 {
		return .Continue
	}
	key_node, key_at_ok := check_at(nodes, parts[0])
	if !key_at_ok {
		return .Halt
	}
	if !check_gate_call_value(state, &key, key_node.span) {
		return .Halt
	}
	if key.gated {
		return .Continue
	}
	if key.poisoned {
		return .Continue
	}
	if key.operand.constant == 0 {
		field_found, field_error := semantic.check_array_field(entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !composite_drain(state, failed, field_found, field_error) {
			return .Halt
		}
		return .Continue
	}
	const_info, const_error := semantic.constant_info(state.artifact, key.operand.constant)
	if const_error != .None {
		state.error = .Artifact_Failure
		return .Halt
	}
	if const_info.kind != .Integer || len(key.folded) == 0 {
		field_found, field_error := semantic.check_array_field(entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !composite_drain(state, failed, field_found, field_error) {
			return .Halt
		}
		return .Continue
	}
	index, index_ok := composite_parse_designator_index(key.folded)
	if !index_ok {
		field_found, field_error := semantic.check_array_field(entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !composite_drain(state, failed, field_found, field_error) {
			return .Halt
		}
		return .Continue
	}
	if index.negative || index.magnitude >= count {
		bound_found, bound_error := semantic.check_matrix_designator(index.negative, index.magnitude, count, entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !composite_drain(state, failed, bound_found, bound_error) {
			return .Halt
		}
		return .Continue
	}
	for i := 0; i < seen_count^; i += 1 {
		if seen[i] == index {
			dup_found, dup_error := semantic.check_matrix_duplicate(index.magnitude, entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !composite_drain(state, failed, dup_found, dup_error) {
				return .Halt
			}
			return .Continue
		}
	}
	if seen_count^ < len(seen) {
		seen[seen_count^] = index
		seen_count^ += 1
	}
	return composite_check_value(state, failed, nodes, elem, parts[2], " in a matrix literal", "", scratch)
}

// Checks one matrix literal: flat positional entries convert
// toward the element type with per-entry bounds past the cell
// count, whole-literal short counts, and constant-integer
// designators with entry-span bounds and repeats. Keyed entries
// after positional ones report mixture; findings drain into the
// wire; clean literals answer the matrix type and failed ones
// poison, matching the structure-literal tail.
@(private="package")
check_matrix_composite :: proc(state: ^Check_State, node: syntax.Node, nodes: []syntax.Node, list: syntax.Node_ID, type_id: semantic.Type_ID, rows, cols: u64, elem: semantic.Type_ID, scratch: mem.Allocator) -> Check_Value {
	count := rows * cols
	elements: [64]syntax.Node_ID
	element_count := check_children(nodes, list, elements[:])
	if element_count < 0 {
		return {ok = false}
	}
	failed := false
	positional_count := u64(0)
	mode_keyed := false
	entries_seen := false
	seen: [64]Designator_Index
	seen_count := 0
	for i := 0; i < element_count; i += 1 {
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
			if keyed {
				positional_count += 1
			}
			continue
		}
		if keyed {
			switch composite_check_matrix_keyed(state, &failed, nodes, elements[i], entry, elem, count, seen[:], &seen_count, scratch) {
			case .Continue:
				continue
			case .Halt:
				return {ok = false}
			case .Deferred:
				return {deferred = true, ok = true}
			case .Poisoned:
				return {ok = false}
			}
		}
		value := check_eval_goal(state, nodes, elements[i], elem, scratch)
		if !value.ok {
			return {ok = false}
		}
		if value.deferred {
			return {deferred = true, ok = true}
		}
		if value.poisoned && value.call_proc == 0 {
			positional_count += 1
			continue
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
				if !value.call_binding_failed {
					if !check_report_void_use(state, entry_node.span, value.spelling) {
						return {ok = false}
					}
				}
				value.gated = true
			}
		}
		entry_text, entry_text_ok := check_node_text(state, entry_node)
		if !entry_text_ok {
			return {ok = false}
		}
		if value.poisoned && !value.gated {
			positional_count += 1
			continue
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
		if u64(positional_count) >= count {
			extra_found, extra_error := semantic.check_matrix_extra(u64(positional_count), count, entry_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !composite_drain(state, &failed, extra_found, extra_error) {
				return {ok = false}
			}
			positional_count += 1
			continue
		}
		for w := 0; w < width; w += 1 {
			operand := value.operand
			folded := value.folded
			if result_count > 0 {
				operand = semantic.Operand{type = results[w]}
				folded = ""
			}
			if !skip {
				if !composite_check_operand(state, &failed, elem, operand, entry_node.span, entry_text, folded, " in a matrix literal", scratch) {
					return {ok = false}
				}
			}
			positional_count += 1
		}
	}
	if !mode_keyed && positional_count > 0 && u64(positional_count) < count {
		few_found, few_error := semantic.check_matrix_few(count, u64(positional_count), node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !composite_drain(state, &failed, few_found, few_error) {
			return {ok = false}
		}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	if failed {
		return Check_Value{spelling = text, poisoned = true, ok = true}
	}
	return Check_Value{operand = {type = type_id}, spelling = text, ok = true}
}

// Checks one map literal: keyed entries convert keys and values
// toward the key and value types while positional entries only
// report. Findings drain into the wire; the answer always keeps
// the unchecked result.
@(private="package")
check_map_composite :: proc(state: ^Check_State, node: syntax.Node, nodes: []syntax.Node, kids: [2]syntax.Node_ID, type_id: semantic.Type_ID, key_goal, elem_goal: semantic.Type_ID, scratch: mem.Allocator) -> Check_Value {
	elements: [64]syntax.Node_ID
	element_count := check_children(nodes, kids[1], elements[:])
	if element_count < 0 {
		return {ok = false}
	}
	failed := false
	if element_count > 0 && !state.dynamic_literals {
		if !check_report_notes(state, node.span, "SEM027", "Compound literals of dynamic types are disabled by default", "\tSuggestion: If you want to enable them for this specific file, add '#+feature dynamic-literals' at the top of the file", "\tWarning: Please understand that dynamic literals will implicitly allocate using the current 'context.allocator' in that scope") { return {ok = false} }
		failed = true
	}
	for i := 0; i < element_count; i += 1 {
		entry, entry_ok := check_at(nodes, elements[i])
		if !entry_ok {
			return {ok = false}
		}
		if entry.kind != .Element_Value {
			only_found, only_error := semantic.check_map_positional(entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !composite_drain(state, &failed, only_found, only_error) {
				return {ok = false}
			}
			continue
		}
		parts: [3]syntax.Node_ID
		if check_children(nodes, elements[i], parts[:]) != 3 {
			return {ok = false}
		}
		separator, separator_ok := check_at(nodes, parts[1])
		if !separator_ok || separator.kind != .Operator {
			return {ok = false}
		}
		mark, mark_ok := check_node_text(state, separator)
		if !mark_ok || mark != "=" {
			return {ok = false}
		}
		switch composite_check_value(state, &failed, nodes, key_goal, parts[0], " in a map literal", "", scratch) {
		case .Continue:
		case .Halt:
			return {ok = false}
		case .Deferred:
			return {deferred = true, ok = true}
		case .Poisoned:
			return {ok = false}
		}
		switch composite_check_value(state, &failed, nodes, elem_goal, parts[2], " in a map literal", "", scratch) {
		case .Continue:
		case .Halt:
			return {ok = false}
		case .Deferred:
			return {deferred = true, ok = true}
		case .Poisoned:
			return {ok = false}
		}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	if failed {
		return Check_Value{spelling = text, poisoned = true, ok = true}
	}
	return Check_Value{operand = {type = type_id}, spelling = text, ok = true}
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
	return composite_check_value(state, failed, nodes, field, parts[2], " in a structure literal", "", scratch)
}

// Evaluates and converts one composite entry value toward its
// goal type with the caller place tail naming the literal kind.
// An explicit goal spelling overrides the rendered goal name;
// empty renders from the goal type. Void and multi-result calls
// report at the value span without converting; deferred and
// poisoned values propagate without invoking the checker.
@(private="package")
composite_check_value :: proc(state: ^Check_State, failed: ^bool, nodes: []syntax.Node, goal: semantic.Type_ID, id: syntax.Node_ID, place, goal_spelling: string, scratch: mem.Allocator, out_value: ^semantic.Operand = nil, invalid_element: ^bool = nil, structural_failure: ^bool = nil, structural_only: ^bool = nil, value_failure: ^bool = nil) -> Composite_Step {
	value := check_array_element_goal(state, nodes, id, goal, scratch)
	if !value.ok {
		return .Halt
	}
	if value.deferred {
		return .Deferred
	}
	if value.poisoned && value.call_proc == 0 {
		if structural_failure != nil { structural_failure^ = value.structural_failure }
		if structural_only != nil { structural_only^ = value.structural_only }
		if value_failure != nil { value_failure^ = value.contains_value_failure }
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
	if value.is_nil && goal != 0 {
		spelling, spelling_ok := check_node_text(state, target)
		if !spelling_ok { return .Halt }
		result, found, nil_error := semantic.check_composite_nil(state.artifact, goal, target.span, spelling, goal_spelling, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if invalid_element != nil && check_error_reported(state, found) { invalid_element^ = true }
		if !composite_drain(state, failed, found, nil_error) { return .Halt }
		if out_value != nil { out_value^ = result }
		return .Continue
	}
	if out_value != nil { out_value^ = value.operand }
	if goal == 0 {
		return .Continue
	}
	spelling, spelling_ok := check_node_text(state, target)
	if !spelling_ok {
		return .Halt
	}
	found, value_error := semantic.check_composite_value(state.artifact, goal, value.operand, target.span, spelling, value.folded, goal_spelling, place, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if invalid_element != nil && check_error_reported(state, found) { invalid_element^ = true }
	if !composite_drain(state, failed, found, value_error) {
		return .Halt
	}
	return .Continue
}

// Converts one fanned-out composite entry operand toward its goal
// type with the caller place tail naming the literal kind,
// skipping already-reported operands. Answers false only on tool
// failure.
@(private="package")
composite_check_operand :: proc(state: ^Check_State, failed: ^bool, goal: semantic.Type_ID, operand: semantic.Operand, span: source.Span, spelling, folded, place: string, scratch: mem.Allocator) -> bool {
	if goal == 0 {
		return true
	}
	found, value_error := semantic.check_composite_value(state.artifact, goal, operand, span, spelling, folded, "", place, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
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
	if base.gated {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return {operand = base.operand, spelling = text, ok = true, call_proc = base.call_proc, gated = true}
	}
	if base.invalid_nil_operand || check_untyped_nil_constant(state, base.operand) {
		return check_invalid_nil_projection(state, node)
	}
	if base.invalid_cast_type {
		return check_invalid_cast_projection(state, node)
	}
	if base.poisoned {
		return {poisoned = true, ok = true}
	}
	low: Maybe(semantic.Operand)
	low_is_nil := false
	low_is_type := false
	bound_poisoned := false
	low_spelling := ""
	low_span := node.span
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
		if evaluated.gated || evaluated.poisoned {
			zero, zero_ok := check_zero_bound(state)
			if !zero_ok {
				return {poisoned = true, ok = true}
			}
			low = zero
			bound_poisoned = evaluated.poisoned
		} else {
			low = evaluated.operand
			low_is_nil = evaluated.is_nil
			low_is_type = evaluated.is_type
		}
		text, text_ok := check_node_text(state, low_node)
		if !text_ok {
			return {ok = false}
		}
		low_spelling = text
		low_span = low_node.span
	}
	high: Maybe(semantic.Operand)
	high_is_nil := false
	high_is_type := false
	high_spelling := ""
	high_span := node.span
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
		if evaluated.gated || evaluated.poisoned {
			zero, zero_ok := check_zero_bound(state)
			if !zero_ok {
				return {poisoned = true, ok = true}
			}
			high = zero
			bound_poisoned = bound_poisoned || evaluated.poisoned
		} else {
			high = evaluated.operand
			high_is_nil = evaluated.is_nil
			high_is_type = evaluated.is_type
		}
		text, text_ok := check_node_text(state, high_node)
		if !text_ok {
			return {ok = false}
		}
		high_spelling = text
		high_span = high_node.span
	}
	base_spelling, base_text_ok := check_node_text(state, slice_base_node)
	if !base_text_ok {
		return {ok = false}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	answer, answer_diagnostics, answer_error := semantic.check_slice(state.artifact, base.operand, low, high, node.span, low_span, high_span, slice_base_node.span, low_spelling, high_spelling, base_spelling, index_base_domain(state, base, scratch), state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], state.bounds_checks, low_is_nil, high_is_nil, low_is_type, high_is_type)
	if answer_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	failed := bound_poisoned || answer_error != .None || check_error_reported(state, answer_diagnostics)
	if !check_drain(state, answer_diagnostics) {
		return {ok = false}
	}
	if failed {
		// Failed slices keep their type so outer positions
		// still check against it instead of reporting the
		// undetermined shape on top of the bound finding.
		return {operand = answer, spelling = text, poisoned = true, ok = true}
	}
	folded := ""
	if answer.constant != 0 {
		folded = check_folded(state, answer.constant)
	}
	return {operand = answer, spelling = text, folded = folded, ok = true}
}

// Renders one index/slice base's domain spelling for diagnostics:
// nominal `S`, structural `struct {x: int}`, pointers, and arrays
// in reference spelling. Anything unrenderable keeps the empty
// spelling so the checker falls back to its own domain name.
@(private="package")
index_base_domain :: proc(state: ^Check_State, base: Check_Value, scratch: mem.Allocator) -> string {
	if base.operand.type == 0 {
		return ""
	}
	if rendered, rendered_ok := semantic.render_member_type(state.artifact, base.operand.type, state.description, scratch); rendered_ok {
		return rendered
	}
	return ""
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
	if base.gated {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return {operand = base.operand, spelling = text, ok = true, call_proc = base.call_proc, gated = true, addr_hop = base.addr_hop}
	}
	if base.invalid_nil_operand || check_untyped_nil_constant(state, base.operand) {
		return check_invalid_nil_projection(state, node)
	}
	if base.invalid_cast_type {
		return check_invalid_cast_projection(state, node)
	}
	if base.poisoned && base.operand.type == 0 {
		return {poisoned = true, ok = true}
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
	// Zero-count arrays in a generic body are `$N` placeholders
	// whose bound no instantiation has fixed yet: indexing answers
	// the element type without bounds findings. Ordinary walks
	// keep the checking path, so real `[0]` arrays still report.
	if state.generic_body {
		info, info_error := semantic.type_info(state.artifact, base.operand.type)
		if info_error == .None && info.kind == .Array && info.count == 0 && info.elem_a != 0 {
			elem := base.operand
			elem.type = info.elem_a
			elem.constant = 0
			return {operand = elem, spelling = text, ok = true}
		}
	}
	answer, answer_diagnostics, answer_error := semantic.check_index(state.artifact, base.operand, index.operand, node.span, index_node.span, index_base_node.span, index_spelling, base_spelling, index_base_domain(state, base, scratch), "", state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], state.bounds_checks, index.is_nil, index.is_type)
	if answer_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	failed := answer_error != .None || check_error_reported(state, answer_diagnostics)
	if !check_drain(state, answer_diagnostics) {
		return {ok = false}
	}
	if failed {
		// Failed indices keep their element type so outer
		// positions still check against it instead of reporting
		// the undetermined shape on top of the bound finding.
		return {operand = answer, spelling = text, poisoned = true, ok = true}
	}
	folded := ""
	if answer.constant != 0 {
		folded = check_folded(state, answer.constant)
	}
	// A computed hop wins over the accumulated one: indexing
	// through a pointer, slice, or map stays addressable past
	// any root, while string bytes never are.
	hop := base.addr_hop
	if computed := check_base_hop(state, base.operand.type); computed != .None {
		hop = computed
	}
	return {operand = answer, spelling = text, folded = folded, ok = true, addr_hop = hop}
}

@(private="package")
check_invalid_nil_projection :: proc(state: ^Check_State, node: syntax.Node) -> Check_Value {
	text, ok := check_node_text(state, node)
	if !ok { return {ok = false} }
	return {spelling = text, poisoned = true, invalid_nil_operand = true, ok = true}
}

@(private="package")
check_invalid_cast_projection :: proc(state: ^Check_State, node: syntax.Node) -> Check_Value {
	text, ok := check_node_text(state, node)
	if !ok { return {ok = false} }
	return {spelling = text, poisoned = true, invalid_cast_type = true, ok = true}
}

// Evaluates one `m[r, c]` matrix index: the base and both bounds
// evaluate in order with the same gating, deferral, and poison
// rules as single indexing. Clean cells answer the element type
// and stay addressable past the base, matching `m[0, 0] = 9` and
// `&m[0, 1]` in the reference.
@(private="package")
check_matrix_index_expr :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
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
	if check_children(nodes, kids[1], parts[:]) != 3 {
		return {ok = false}
	}
	separator, separator_ok := check_at(nodes, parts[1])
	if !separator_ok || separator.kind != .Operator {
		return {ok = false}
	}
	mark, mark_ok := check_node_text(state, separator)
	if !mark_ok || mark != "," {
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
	if base.gated {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return {operand = base.operand, spelling = text, ok = true, call_proc = base.call_proc, gated = true, addr_hop = base.addr_hop}
	}
	if base.poisoned {
		return {poisoned = true, ok = true}
	}
	if base.is_nil {
		base_spelling, base_text_ok := check_node_text(state, index_base_node)
		text, text_ok := check_node_text(state, node)
		if !base_text_ok || !text_ok { return {ok = false} }
		found, err := semantic.check_matrix_nil_base(base_spelling, index_base_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if err == .Exhausted { state.error = .Capacity; return {ok = false} }
		if err != .None || !check_drain(state, found) { return {ok = false} }
		return {spelling = text, poisoned = true, ok = true}
	}
	if base.is_type {
		base_spelling, base_text_ok := check_node_text(state, index_base_node)
		text, text_ok := check_node_text(state, node)
		if !base_text_ok || !text_ok { return {ok = false} }
		found, err := semantic.check_matrix_type_base(base_spelling, index_base_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if err == .Exhausted { state.error = .Capacity; return {ok = false} }
		if err != .None || !check_drain(state, found) { return {ok = false} }
		return {spelling = text, poisoned = true, ok = true}
	}
	matrix_scalar_constant := false
	if index_base_node.kind == .Identifier_Expression && base.operand.constant != 0 {
		constant, constant_error := semantic.constant_info(state.artifact, base.operand.constant)
		if constant_error == .None {
			#partial switch constant.kind {
			case .Boolean, .String, .Rational, .Float_Bits:
				matrix_scalar_constant = true
			}
		}
	}
	if index_base_node.kind == .Literal_Expression && base.operand.constant != 0 {
		base_spelling, base_text_ok := check_node_text(state, index_base_node)
		if !base_text_ok { return {ok = false} }
		matrix_scalar_constant = len(base_spelling) > 0 && base_spelling[0] != '\''
	}
	if matrix_scalar_constant {
		base_spelling, base_text_ok := check_node_text(state, index_base_node)
		text, text_ok := check_node_text(state, node)
		if !base_text_ok || !text_ok { return {ok = false} }
		found, err := semantic.check_matrix_constant_base(state.artifact, base.operand, base_spelling, index_base_node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if err == .Exhausted { state.error = .Capacity; return {ok = false} }
		if err != .None || !check_drain(state, found) { return {ok = false} }
		return {spelling = text, poisoned = true, ok = true}
	}
	matrix_recovery := false
	matrix_pointer := false
	matrix_invalid := false
	canonical, canonical_error := semantic.type_identity(state.artifact, base.operand.type)
	if canonical_error == .None && canonical != 0 {
		elem, through_pointer, shape_error := semantic.matrix_index_base_type(state.artifact, canonical)
		if shape_error != .None { state.error = .Artifact_Failure; return {ok = false} }
		matrix_recovery = elem != 0
		matrix_pointer = through_pointer && matrix_recovery
		info, info_error := semantic.type_info(state.artifact, canonical)
		if info_error == .None && base.operand.constant == 0 && !base.is_type {
			#partial switch info.kind {
			case .Boolean, .Integer, .Float, .Array, .Slice, .Map, .String, .Struct, .Union, .Any, .CString, .Raw_Pointer, .Typeid, .Proc, .Multi_Pointer:
				matrix_invalid = true
			}
		}
		if info_error == .None && info.kind == .Pointer {
			pointee, pointee_error := semantic.type_identity(state.artifact, info.elem_a)
			if pointee_error == .None && pointee != 0 {
				pointee_info, pointee_info_error := semantic.type_info(state.artifact, pointee)
				if pointee_info_error == .None && base.operand.constant == 0 && !base.is_type {
					#partial switch pointee_info.kind {
					case .Boolean, .Integer, .Float, .Array, .Slice, .Map, .String, .Struct, .Union, .Any, .CString, .Raw_Pointer, .Typeid, .Proc, .Pointer, .Multi_Pointer:
						matrix_invalid = true
					}
				}
			}
		}
	}
	if matrix_invalid {
		base_spelling, base_text_ok := check_node_text(state, index_base_node)
		text, text_ok := check_node_text(state, node)
		if !base_text_ok || !text_ok { return {ok = false} }
		_, found, err := semantic.check_matrix_index(state.artifact, base.operand, {}, {}, node.span, {}, {}, index_base_node.span, "", "", base_spelling, index_base_domain(state, base, scratch), state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], state.bounds_checks)
		if err == .Exhausted { state.error = .Capacity; return {ok = false} }
		if err != .None || !check_drain(state, found) { return {ok = false} }
		return {spelling = text, poisoned = true, ok = true}
	}
	row := check_eval(state, parts[0], scratch)
	if !row.ok {
		return {ok = false}
	}
	if row.deferred {
		return {deferred = true, ok = true}
	}
	row_node, row_ok := check_at(nodes, parts[0])
	if !row_ok {
		return {ok = false}
	}
	if !check_gate_compound_value(state, &row, row_node.span) {
		return {ok = false}
	}
	if row.gated {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return {spelling = text, poisoned = true, ok = true}
	}
	row_poisoned := row.poisoned
	if row_poisoned {
		if !matrix_recovery { return {poisoned = true, ok = true} }
		zero, zero_ok := check_zero_bound(state)
		if !zero_ok { return {poisoned = true, ok = true} }
		row.operand = zero
	}
	col := check_eval(state, parts[2], scratch)
	if !col.ok {
		return {ok = false}
	}
	if col.deferred {
		return {deferred = true, ok = true}
	}
	col_node, col_ok := check_at(nodes, parts[2])
	if !col_ok {
		return {ok = false}
	}
	if !check_gate_compound_value(state, &col, col_node.span) {
		return {ok = false}
	}
	if col.gated {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return {spelling = text, poisoned = true, ok = true}
	}
	col_poisoned := col.poisoned
	if col_poisoned {
		if !matrix_recovery { return {poisoned = true, ok = true} }
		zero, zero_ok := check_zero_bound(state)
		if !zero_ok { return {poisoned = true, ok = true} }
		col.operand = zero
	}
	base_spelling, base_text_ok := check_node_text(state, index_base_node)
	if !base_text_ok {
		return {ok = false}
	}
	row_spelling, row_text_ok := check_node_text(state, row_node)
	if !row_text_ok {
		return {ok = false}
	}
	col_spelling, col_text_ok := check_node_text(state, col_node)
	if !col_text_ok {
		return {ok = false}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	answer, answer_diagnostics, answer_error := semantic.check_matrix_index(state.artifact, base.operand, row.operand, col.operand, node.span, row_node.span, col_node.span, index_base_node.span, row_spelling, col_spelling, base_spelling, index_base_domain(state, base, scratch), state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], state.bounds_checks, row.is_nil, col.is_nil, row.is_type, col.is_type)
	if answer_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	failed := row_poisoned || col_poisoned || answer_error != .None || check_error_reported(state, answer_diagnostics)
	if !check_drain(state, answer_diagnostics) {
		return {ok = false}
	}
	if failed {
		return {operand = answer, spelling = text, poisoned = true, ok = true}
	}
	hop := base.addr_hop
	if matrix_pointer { hop = .Pointer }
	return {operand = answer, spelling = text, ok = true, addr_hop = hop}
}
