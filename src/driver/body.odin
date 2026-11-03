package driver

import "core:mem"

import "../source"
import "../syntax"
import "../semantic"
import "../parser"
import "../literal"

// Maximum body nodes parsed for statement checking. Larger bodies
// keep the unchecked path.
BODY_NODES :: 2048

// Maximum children collected per statement or list node. Wider
// shapes keep the unchecked path.
BODY_KIDS :: 64

// One procedure result: whether every result binds a name,
// plus the single result type for return checking. Zero means
// void or unresolvable, which keeps return values unchecked. The
// spelling renders the result type in diagnostics.
Body_Results :: struct {
	count:           int,
	all_named:       bool,
	result_type:     semantic.Type_ID,
	result_spelling: string,
	types:           [BODY_RESULT_TYPES]semantic.Type_ID,
	type_count:      int,
	spellings:       [BODY_RESULT_TYPES]string,
}

// Ordered result types per multi-result body.
BODY_RESULT_TYPES :: 32

// One body walk: the swapped buffer and scope, the names declared
// in it, plus the outcome flags. Reported findings conclude the
// procedure without retry; deferred values retry it; anything else
// stays silent. A diverged walk reports once at the diverger span
// when the next statement arrives, then skips the rest silently.
// Branch statement trees accumulate in blocks for completion and
// are freed with the walk.
// One enclosing statement label: its name and the branch target
// kind for labeled break and continue resolution.
Body_Label :: struct {
	name:   string,
	target: semantic.Label_Target,
}

Body_Walker :: struct {
	state:    ^Check_State,
	active:   []syntax.Node,
	scope:    semantic.Scope_ID,
	body_root: syntax.Node_ID,
	assertion_name: string,
	procedure_name: string,
	// Signature scope holding parameters and named results, and
	// the direct body block scope beneath it. Body-level
	// declarations shadow signature names; only the direct body
	// scope may directly shadow a named result.
	sig_scope:  semantic.Scope_ID,
	body_scope: semantic.Scope_ID,
	// Explicitly named result names for direct-shadowing
	// detection. Synthesized names never record, so ordinary
	// words keep declaring normally.
	result_names:      [BODY_RESULT_TYPES]string,
	result_name_count: int,
	scratch:  mem.Allocator,
	declared: [dynamic]string,
	blocks:   [dynamic][]semantic.Body_Stmt,
	// Switch clause arrays accumulated for completion and freed
	// with the walk; switches counts the case-body depth for
	// branch placement.
	cases: [dynamic][]semantic.Body_Case,
	// Enclosing statement labels for labeled branch resolution
	// plus every label declared in the walk for duplicate checks;
	// both are freed with the walk.
	labels:      [dynamic]Body_Label,
	label_names: [dynamic]string,
	// Deferred-block depth: returns and labeled branches report
	// inside defers while loop and switch depth resets.
	defers: int,
	results:  Body_Results,
	diverged: bool,
	diverger: source.Span,
	// Diverging keyword for the unreachable diagnostic: break or
	// continue from branches, anything else means return.
	diverge_branch: semantic.Branch_Kind,
	// A clean `panic` or `unreachable` statement diverged the walk:
	// the follow-on diagnostic names the diverging call instead
	// of a return or branch keyword. Saved and restored with the
	// divergence above.
	diverge_call: bool,
	dead:     bool,
	loops:    int,
	switches: int,
	// Type-switch case-body depth: `fallthrough` reports inside
	// type switches while value switches allow it.
	type_switches: int,
	reported: bool,
	deferred: bool,
	incomplete: bool,
	return_constant: semantic.Constant_ID,
	return_callee: semantic.Symbol_ID,
	return_span: source.Span,
	// Inline `#unroll` loop depth: unlabeled `break` and `continue`
	// directly inside report the inline restriction instead of
	// binding, while labeled branches resolve normally. Held at
	// zero outside unroll bodies and restored around each walk.
	inline_loops: int,
	// `#reverse` iteration context: while a reversed `for` walks,
	// the `for` keyword span identifies restriction findings.
	// Set and cleared around the inner walk, so siblings stay clean.
	reverse: bool,
	reverse_span: source.Span,
}

// Renders a decimal number into the caller's buffer, which must
// hold 20 digits. Mirrors the semantic digit renderer without
// crossing the component seam for a diagnostic-only name.
@(private="package", require_results)
check_proc_digits :: proc(value: u64, out: []u8) -> (string, bool) {
	if len(out) < 20 {
		return "", false
	}
	if value == 0 {
		out[19] = '0'
		return string(out[19:20]), true
	}
	at := len(out)
	remaining := value
	for remaining > 0 {
		if at == 0 {
			return "", false
		}
		at -= 1
		out[at] = u8(remaining % 10) + '0'
		remaining /= 10
	}
	return string(out[at:]), true
}

// Synthesizes a distinct name for one unnamed multi-result:
// `result` plus the result index, with a numeric suffix while a
// source name claims the candidate. The name renders into the
// caller's buffer, which the symbol builder pools synchronously,
// and stays distinct from every source name and every other
// unnamed index root, so member symbols never collide.
@(private="package", require_results)
check_proc_result_name :: proc(info: ^Sig_Info, index: int, out: []u8) -> (string, bool) {
	digits: [20]u8
	number, number_ok := check_proc_digits(u64(index), digits[:])
	if !number_ok || len("result") + len(number) + 6 > len(out) {
		return "", false
	}
	suffix := 0
	for {
		at := copy(out, "result")
		at += copy(out[at:], number)
		if suffix > 0 {
			marks: [20]u8
			tail, tail_ok := check_proc_digits(u64(suffix), marks[:])
			if !tail_ok {
				return "", false
			}
			out[at] = '_'
			at += 1
			at += copy(out[at:], tail)
		}
		candidate := string(out[:at])
		taken := false
		for j in 0..<info.result_count {
			for k in 0..<info.results[j].name_count {
				if info.results[j].names[k].text == candidate {
					taken = true
				}
			}
		}
		if !taken {
			return candidate, true
		}
		suffix += 1
		if suffix > 1024 {
			return "", false
		}
	}
}

// Finds the operand of an explicit cast of nil, retaining parenthesized
// operand spelling while ignoring parentheses around the whole cast.
@(private="package", require_results)
parameter_typed_nil_source :: proc(state: ^Check_State, nodes: []syntax.Node, root: syntax.Node_ID) -> (source.Span, string, bool) {
	current := root
	for _ in 0..<64 {
		node, node_ok := check_at(nodes, current)
		if !node_ok { return {}, "", false }
		kids: [4]syntax.Node_ID
		count := check_children(nodes, current, kids[:])
		if node.kind == .Cast_Expression && count == 3 {
			operand, operand_ok := check_at(nodes, kids[2])
			if !operand_ok { return {}, "", false }
			spelling, spelling_ok := check_node_text(state, operand)
			return operand.span, spelling, spelling_ok
		}
		if node.kind != .Parenthesized_Expression || count < 1 { return {}, "", false }
		current = 0
		for i in 0..<count {
			part, ok := check_at(nodes, kids[i])
			if ok && part.kind != .Operator { current = kids[i]; break }
		}
		if current == 0 { return {}, "", false }
	}
	return {}, "", false
}

// Records one parameter declaration's default when it evaluates to
// a compile-time constant in the parameter scope, so earlier
// parameters and file constants resolve while calls fill omitted
// arguments. Only clean constants record: a default the checker
// reports never fills calls, so the finding stays single. Deferred,
// poisoned, unevaluated, and non-constant shapes record nothing and
// keep the type; genuine findings from the evaluation stay
// reported. The builder never defers for defaults.
@(private="package")
// Outcome of one default check for recording: clean constants
// record, reported conversion-family failures tombstone so calls
// skip them silently, and anything else records nothing.
Default_Status :: enum {
	Clean,
	Tombstone,
	Drop,
}

// Records one parameter declaration's default when it evaluates to
// a compile-time constant in the parameter scope, so earlier
// parameters and file constants resolve while calls fill omitted
// arguments. Reported conversion failures tombstone instead, so
// the finding stays single at the declaration; anything else
// records nothing and keeps the type. Genuine findings from the
// evaluation stay reported. The builder never defers for defaults.
@(private="package")
check_proc_param_default :: proc(state: ^Check_State, nodes: []syntax.Node, params_scope: semantic.Scope_ID, params: []Sig_Param, index: int, pattern: semantic.Type_ID, type_spelling: string, symbols: []semantic.Symbol_ID, scratch: mem.Allocator) {
	name := ""
	if params[index].name_count > 0 {
		name = params[index].names[0].text
	}
	value, status := check_proc_default_value(state, nodes, params_scope, params, name, pattern, type_spelling, params[index].default, scratch)
	if state.error != .None {
		return
	}
	if status == .Drop {
		return
	}
	if status == .Tombstone {
		for symbol in symbols {
			if tomb_error := semantic.artifact_param_default(state.artifact, symbol, 0, ""); tomb_error == .Exhausted || tomb_error == .Too_Large {
				state.error = .Capacity
				return
			} else if tomb_error != .None {
				return
			}
		}
		return
	}
	_, _, typed_nil := parameter_typed_nil_source(state, nodes, params[index].default)
	typed_nil = value.is_nil || (typed_nil && value.operand.known_nil)
	if !value.ok || value.deferred || value.poisoned || (value.operand.constant == 0 && !typed_nil) {
		return
	}
	default_text := ""
	if default_node, default_ok := check_at(nodes, params[index].default); default_ok {
		if spelling, spelling_ok := check_node_text(state, default_node); spelling_ok {
			default_text = spelling
		}
	}
	for symbol in symbols {
		default_error: semantic.Error
		if typed_nil {
			default_error = semantic.artifact_param_default_nil(state.artifact, symbol, default_text)
		} else {
			default_error = semantic.artifact_param_default(state.artifact, symbol, value.operand.constant, default_text)
		}
		if default_error == .Exhausted {
			state.error = .Capacity
			return
		} else if default_error != .None {
			return
		}
	}
}

// Evaluates one parameter or result default in the parameter scope
// and checks it against its binding type with the signature rules:
// void and multi-result calls report their gates, bare identifiers
// naming parameters report, nil converts toward the binding, and
// every other default converts with the shared rules. Deferred,
// poisoned, gated, nil-empty, and unevaluated shapes keep the
// legacy quiet path; genuine evaluation findings stay reported.
// Answers the evaluated value with whether the check reported, so
// callers record only clean constants. Single-name bindings only;
// shared-name defaults stay with the grammar. The builder never
// defers for defaults.
@(private="package")
check_proc_default_value :: proc(state: ^Check_State, nodes: []syntax.Node, params_scope: semantic.Scope_ID, params: []Sig_Param, name: string, pattern: semantic.Type_ID, type_spelling: string, default: syntax.Node_ID, scratch: mem.Allocator) -> (value: Check_Value, status: Default_Status) {
	saved := state.scope
	state.scope = params_scope
	composite_inner := offset_strip_parens(state, default)
	_, bare := composite_bare_list(nodes, composite_inner)
	saved_zero_span := state.default_zero_span
	state.default_zero_span = {}
	if inner_node, inner_ok := check_at(nodes, composite_inner); inner_ok && inner_node.kind == .Composite_Expression {
		state.default_zero_span = inner_node.span
	}
	if composite_inner != default && bare && pattern != 0 {
		saved_goal, saved_id := state.composite_goal, state.composite_goal_id
		saved_invalid := state.composite_invalid_goal
		state.composite_goal, state.composite_goal_id = pattern, composite_inner
		state.composite_invalid_goal = false
		value = check_eval(state, default, scratch)
		state.composite_goal, state.composite_goal_id = saved_goal, saved_id
		state.composite_invalid_goal = saved_invalid
	} else {
		value = check_eval_goal(state, nodes, default, pattern, scratch)
	}
	state.default_zero_span = saved_zero_span
	default_addressable := false
	if inner_node, inner_ok := check_at(nodes, composite_inner); inner_ok && inner_node.kind == .Identifier_Expression {
		default_addressable = check_declare_addressable(state, nodes, composite_inner, value)
	}
	state.scope = saved
	if state.error != .None || !value.ok {
		return value, .Drop
	}
	if value.poisoned && value.structural_only { return value, .Tombstone }
	if value.deferred || value.poisoned || value.gated {
		return value, .Drop
	}
	if value.is_type {
		inner_node, inner_ok := check_at(nodes, composite_inner)
		if inner_ok && inner_node.kind == .Identifier_Expression {
			inner_text, inner_text_ok := check_node_text(state, inner_node)
			if !inner_text_ok {return value, .Drop}
			found, err := semantic.check_ambiguous_type_value(inner_text, inner_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			_ = check_reported(state, found, err)
			return value, .Drop
		}
	}
	default_node, default_ok := check_at(nodes, default)
	if !default_ok {
		return value, .Drop
	}
	default_text, text_ok := check_node_text(state, default_node)
	if !text_ok {
		return value, .Drop
	}
	default_span := default_node.span
	default_spelling := default_text
	if value.operand.constant == 0 && !value.is_nil && !value.operand.known_nil {
		inner_node, inner_ok := check_at(nodes, composite_inner)
		if inner_ok && inner_node.kind == .Dereference_Expression {
			kids: [2]syntax.Node_ID
			if check_children(nodes, composite_inner, kids[:]) == 2 {
				operator, operator_ok := check_at(nodes, kids[1])
				inner_text, inner_text_ok := check_node_text(state, inner_node)
				if !inner_text_ok {return value, .Drop}
				if operator_ok && operator.kind == .Operator {default_span, default_spelling = operator.span, inner_text}
			}
		}
	}
	if composite_inner != default && value.operand.constant == 0 && !value.is_nil {
		inner_node, inner_ok := check_at(nodes, composite_inner)
		if inner_ok && (inner_node.kind == .Unary_Expression || inner_node.kind == .Binary_Expression || inner_node.kind == .Call_Expression) {
			inner_text, inner_text_ok := check_node_text(state, inner_node)
			if !inner_text_ok {return value, .Drop}
			default_span, default_spelling = inner_node.span, inner_text
		}
	}
	// Void and multi-result calls report their gates at the default.
	if value.call_proc != 0 {
		yielded, yield_ok := check_call_result_count(state, value.call_proc)
		if !yield_ok {
			return value, .Drop
		}
		if yielded == 0 {
			gate_found, gate_error := semantic.check_void_compound_use(state.artifact, default_span, default_spelling, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, gate_found, gate_error) {
				return value, .Drop
			}
			return value, .Drop
		}
		if yielded > 1 {
			gate_found, gate_error := semantic.check_call_result_use(state.artifact, default_span, default_spelling, yielded, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, gate_found, gate_error) {
				return value, .Drop
			}
			return value, .Drop
		}
	}
	if pattern == 0 {
		return value, .Clean
	}
	bare_name := ""
	is_bare := false
	current := default
	for {
		inner_node, inner_ok := check_at(nodes, current)
		if !inner_ok {
			return value, .Drop
		}
		if inner_node.kind == .Identifier_Expression {
			bare_text, bare_ok := check_node_text(state, inner_node)
			if !bare_ok {
				return value, .Drop
			}
			bare_name = bare_text
			is_bare = true
			break
		}
		if inner_node.kind != .Parenthesized_Expression {
			break
		}
		kids: [8]syntax.Node_ID
		count := check_children(nodes, current, kids[:])
		if count < 0 {
			return value, .Drop
		}
		inner: syntax.Node_ID
		for i := 0; i < count; i += 1 {
			part, part_ok := check_at(nodes, kids[i])
			if !part_ok {
				return value, .Drop
			}
			if part.kind == .Operator {
				continue
			}
			if inner != 0 {
				return value, .Drop
			}
			inner = kids[i]
		}
		if inner == 0 {
			return value, .Drop
		}
		current = inner
	}
	names_param := false
	if is_bare {
		for j := 0; j < len(params); j += 1 {
			for k := 0; k < params[j].name_count; k += 1 {
				if params[j].names[k].text == bare_name {
					names_param = true
					break
				}
			}
			if names_param {
				break
			}
		}
	}
	if composite_inner != default && is_bare && (names_param || (value.operand.type != 0 && value.operand.constant == 0)) {
		inner_node, inner_ok := check_at(nodes, composite_inner)
		if !inner_ok { return value, .Drop }
		inner_text, inner_text_ok := check_node_text(state, inner_node)
		if !inner_text_ok { return value, .Drop }
		default_span, default_spelling = inner_node.span, inner_text
	}
	if composite_inner != default && !names_param {
		inner_node, inner_ok := check_at(nodes, composite_inner)
		if inner_ok && (inner_node.kind == .Identifier_Expression || inner_node.kind == .Literal_Expression || inner_node.kind == .Unary_Expression || inner_node.kind == .Binary_Expression || inner_node.kind == .Call_Expression) {
			scalar := value.is_nil
			if value.operand.constant != 0 {
				constant, constant_error := semantic.constant_info(state.artifact, value.operand.constant)
				if constant_error == .None {
					#partial switch constant.kind {
					case .Integer, .Rational, .Float_Bits, .Boolean, .String: scalar = true
					}
				}
			}
			if scalar {
				inner_text, inner_text_ok := check_node_text(state, inner_node)
				if !inner_text_ok { return value, .Drop }
				default_span, default_spelling = inner_node.span, inner_text
			}
		}
	}
	if bare && composite_inner != default && value.operand.constant == 0 {
		if inner_node, inner_ok := check_at(nodes, composite_inner); inner_ok {
			if inner_text, inner_text_ok := check_node_text(state, inner_node); inner_text_ok {
				default_span, default_spelling = inner_node.span, inner_text
			}
		}
	}
	nil_span, nil_spelling, typed_nil := parameter_typed_nil_source(state, nodes, default)
	typed_nil = typed_nil && value.operand.known_nil
	if typed_nil {
		default_span = nil_span
		default_spelling = nil_spelling
	}
	if inner_node, inner_ok := check_at(nodes, composite_inner); inner_ok && (inner_node.kind == .Unary_Expression || inner_node.kind == .Binary_Expression || inner_node.kind == .Composite_Expression) {
		if rendered, rendered_ok := default_expression_spelling(state, nodes, composite_inner, scratch); rendered_ok {
			default_spelling = rendered
		}
		if state.error != .None {return value, .Drop}
	}
	default_operand := value.operand
	if !typed_nil { default_operand.known_nil = false }
	binding := semantic.Signature_Binding{
		name = name,
		type = pattern,
		type_spelling = type_spelling,
		has_default = true,
		default = default_operand,
		default_nil = value.is_nil || (value.operand.type == 0 && value.operand.constant == 0),
		default_span = default_span,
		default_name = bare_name,
		default_bare = is_bare,
		default_bare_param = names_param,
		default_addressable = is_bare && !names_param && default_addressable,
		default_spelling = default_spelling,
		default_folded = value.folded,
	}
	types: [1]semantic.Type_ID
	bindings := [1]semantic.Signature_Binding{binding}
	found, sig_error := semantic.check_signature(state.artifact, bindings[:], nil, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], types[:])
	if !check_reported(state, found, sig_error) {
		return value, .Drop
	}
	// Bare identifiers naming parameters and non-constant
	// compounds take their own shapes and never fill calls;
	// every other reported failure tombstones so the finding
	// stays single at the declaration.
	nil_case := value.is_nil || (value.operand.type == 0 && value.operand.constant == 0)
	if names_param || (!is_bare && !nil_case && !typed_nil && value.operand.constant == 0) {
		return value, .Drop
	}
	if found > 0 {
		return value, .Tombstone
	}
	return value, .Clean
}

// Render a bounded operator expression from syntax without source trivia.
// Unrecognized shapes keep their existing spelling.
@(private="package")
default_expression_spelling :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> (string, bool) {
	needed, visited := 0, 0
	if !default_render_expression(state, nodes, id, nil, &needed, &visited, 0) {return "", false}
	out := make([]u8, needed, scratch)
	if out == nil {state.error = .Capacity; return "", false}
	at := 0
	visited = 0
	if !default_render_expression(state, nodes, id, out, &at, &visited, 0) {return "", false}
	return string(out[:at]), true
}

@(private="package")
default_render_expression :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, out: []u8, at, visited: ^int, depth: int) -> bool {
	if depth > 64 || visited^ >= 128 {return false}
	visited^ += 1
	node, node_ok := check_at(nodes, id)
	if !node_ok {return false}
	#partial switch node.kind {
	case .Identifier_Expression, .Literal_Expression, .Name:
		text, text_ok := check_node_text(state, node)
		return text_ok && default_render_piece(out, at, text)
	case .Composite_Expression:
		kids: [1]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 1 {return false}
		list, list_ok := check_at(nodes, kids[0])
		if !list_ok || list.kind != .Element_List {return false}
		entries: [1]syntax.Node_ID
		if check_children(nodes, kids[0], entries[:]) != 1 {return false}
		if !array_extra_expression_safe(state, nodes, entries[0], 0) {return false}
		return default_render_piece(out, at, "{") && default_render_expression(state, nodes, entries[0], out, at, visited, depth + 1) && default_render_piece(out, at, "}")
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
		return inner != 0 && default_render_piece(out, at, "(") && default_render_expression(state, nodes, inner, out, at, visited, depth + 1) && default_render_piece(out, at, ")")
	case .Unary_Expression:
		kids: [2]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 2 {return false}
		op, op_ok := check_at(nodes, kids[0])
		if !op_ok || op.kind != .Operator {return false}
		op_text, op_text_ok := check_node_text(state, op)
		if !op_text_ok || (op_text != "+" && op_text != "-" && op_text != "!" && op_text != "*" && op_text != "~" && op_text != "&" && op_text != "**") {return false}
		return default_render_piece(out, at, op_text) && default_render_expression(state, nodes, kids[1], out, at, visited, depth + 1)
	case .Selector_Expression:
		kids: [3]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 3 {return false}
		op, op_ok := check_at(nodes, kids[1])
		if !op_ok || op.kind != .Operator {return false}
		op_text, op_text_ok := check_node_text(state, op)
		return op_text_ok && default_render_expression(state, nodes, kids[0], out, at, visited, depth + 1) && default_render_piece(out, at, op_text) && default_render_expression(state, nodes, kids[2], out, at, visited, depth + 1)
	case .Pointer_Type:
		kids: [2]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 2 {return false}
		op, op_ok := check_at(nodes, kids[0])
		if !op_ok || op.kind != .Operator {return false}
		op_text, op_text_ok := check_node_text(state, op)
		return op_text_ok && op_text == "^" && default_render_piece(out, at, op_text) && default_render_expression(state, nodes, kids[1], out, at, visited, depth + 1)
	case .Call_Expression:
		kids: [2]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 2 {return false}
		callee, callee_ok := check_at(nodes, kids[0])
		list, list_ok := check_at(nodes, kids[1])
		if !callee_ok || callee.kind != .Identifier_Expression || !list_ok || list.kind != .Argument_List {return false}
		args: [1]syntax.Node_ID
		arg_count := check_children(nodes, kids[1], args[:])
		if arg_count == 0 {
			target, target_ok := check_node_text(state, callee)
			return target_ok && default_render_piece(out, at, target) && default_render_piece(out, at, "()")
		}
		if arg_count != 1 {return false}
		name: string
		arg: syntax.Node_ID
		if !generic_read_argument(state, nodes, args[0], &name, &arg) || name != "" {return false}
		target, target_ok := check_node_text(state, callee)
		if !target_ok {return false}
		return default_render_piece(out, at, target) && default_render_piece(out, at, "(") && default_render_expression(state, nodes, arg, out, at, visited, depth + 1) && default_render_piece(out, at, ")")
	case .Binary_Expression:
		kids: [3]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 3 {return false}
		op, op_ok := check_at(nodes, kids[1])
		if !op_ok || op.kind != .Operator {return false}
		op_text, op_text_ok := check_node_text(state, op)
		if !op_text_ok {return false}
		_, mapped := check_binary_op(op_text)
		return (mapped || op_text == "%%") && default_render_expression(state, nodes, kids[0], out, at, visited, depth + 1) && default_render_piece(out, at, " ") && default_render_piece(out, at, op_text) && default_render_piece(out, at, " ") && default_render_expression(state, nodes, kids[2], out, at, visited, depth + 1)
	}
	return false
}

@(private="package")
default_render_piece :: proc(out: []u8, at: ^int, text: string) -> bool {
	if out == nil {
		if len(text) > max(int) - at^ {return false}
		at^ += len(text)
		return true
	}
	if len(text) > len(out) - at^ {return false}
	at^ += copy(out[at^:], text)
	return true
}

// Builds the procedure type for one non-generic signature: resolved
// parameter and result types over member scopes with the raw
// convention text. Anything outside that shape (polymorphic parts,
// unresolvable names, untyped parameters, where clauses, tags)
// keeps the unchecked path without findings; still-untyped
// dependencies resolve through the body walk's own retry, so the
// builder never reports and never defers. Results resolve with the
// parameters in scope, so a result naming a parameter finds it.
// Unnamed results take synthesized distinct names. Parameter
// defaults record when constantly evaluable. Truly absent signature
// names report once and stub to type 0 so the procedure still
// records and its body still checks; declared-but-untyped
// dependencies (except the procedure itself) defer for retry;
// anything else fails silently as before. An absent convention
// defaults to default_conv: foreign signatures pass `"c"` so the
// stored type matches the reference, plain procedures pass empty.
@(private="package")
check_proc_type :: proc(state: ^Check_State, self: string, scope: semantic.Scope_ID, nodes: []syntax.Node, proc_type: syntax.Node_ID, default_conv: string, scratch: mem.Allocator) -> (type: semantic.Type_ID, ok: bool) {
	saved_active := state.active
	state.active = nodes
	defer state.active = saved_active
	if resolve_has_poly(nodes, proc_type, 0) {
		return 0, false
	}
	info: Sig_Info
	if !generic_read_signature(state, nodes, proc_type, &info) {
		return 0, false
	}
	if !check_proc_convention(state, nodes, proc_type) {
		return 0, false
	}
	if len(info.convention) == 0 {
		info.convention = default_conv
	}
	// Signature defaults evaluate with the declared procedure's own
	// implicit `context`: only the default and `odin` conventions
	// carry one. Saved and restored like the body-walk boundary so
	// nested signatures see their own convention.
	saved_proc_depth := state.proc_depth
	saved_context_available := state.context_available
	state.proc_depth += 1
	inner := check_strip_convention(info.convention)
	state.context_available = inner == "" || inner == "odin"
	defer {
		state.proc_depth = saved_proc_depth
		state.context_available = saved_context_available
	}
	for i in 0..<info.param_count {
		_ = check_pointer_annotation_zero(state, nodes, info.params[i].types, scratch)
		check_type_conventions(state, nodes, info.params[i].types)
		if state.error != .None {return 0, false}
	}
	for i in 0..<info.result_count {
		_ = check_pointer_annotation_zero(state, nodes, info.results[i].types, scratch)
	}
	if state.error != .None {return 0, false}
	params_scope, params_error := semantic.artifact_scope(state.artifact, scope, .Block)
	if params_error == .Exhausted {
		state.error = .Capacity
		return 0, false
	}
	if params_error != .None {return 0, false}
	patterns: [32]semantic.Type_ID
	spellings: [32]string
	no_alias_valid: [32]bool
	by_ptr_valid: [32]bool
	no_capture_valid: [32]bool
	any_int_valid: [32]bool
	param_symbols: [32][16]semantic.Symbol_ID
	param_counts: [32]int
	for i in 0..<info.param_count {
		if info.params[i].types == 0 {
			if (!info.params[i].no_alias && !info.params[i].by_ptr && !info.params[i].no_capture && !info.params[i].any_int) || info.params[i].default == 0 { return 0, false }
			value := check_eval(state, info.params[i].default, scratch)
			if state.error != .None || !value.ok || value.poisoned || value.deferred { return 0, false }
			if value.is_nil || (value.operand.type == 0 && value.operand.constant == 0) {
				span, span_ok := signature_parameter_span(state, info.params[i], nodes)
				default_node, default_ok := check_at(nodes, info.params[i].default)
				if !span_ok || !default_ok { return 0, false }
				span.end = default_node.span.end
				found, err := semantic.check_parameter_nil_inference(span, info.params[i].no_capture, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				_ = check_reported(state, found, err)
				return 0, false
			}
			inferred, infer_error := semantic.infer_parameter_default_type(state.artifact, value.operand, state.description)
			if infer_error != .None { state.error = .Artifact_Failure; return 0, false }
			patterns[i] = inferred
			no_alias_valid[i] = check_no_alias_type(state, info.params[i], nodes, inferred)
			by_ptr_valid[i] = check_by_ptr_type(state, info.params[i], nodes, inferred)
			no_capture_valid[i] = check_no_capture_type(state, info.params[i], nodes, inferred)
			any_int_valid[i] = check_any_int_type(state, info.params[i], nodes, inferred, 0, scratch)
			if state.error != .None { return 0, false }
		} else {
			resolved, resolve_error := resolve_type(state.artifact, params_scope, state.snapshot, nodes, info.params[i].types, state.description, scratch, &state.matrix_dims)
			if resolve_error == .None && resolved.spec == 0 && resolved.pattern != 0 {
				patterns[i] = resolved.pattern
				spellings[i] = check_alias_goal(state, params_scope, nodes, info.params[i].types, resolved.pattern, resolved.spelling, scratch)
				no_alias_valid[i] = check_no_alias_type(state, info.params[i], nodes, resolved.pattern)
				by_ptr_valid[i] = check_by_ptr_type(state, info.params[i], nodes, resolved.pattern)
				no_capture_valid[i] = check_no_capture_type(state, info.params[i], nodes, resolved.pattern)
				any_int_valid[i] = check_any_int_type(state, info.params[i], nodes, resolved.pattern, 0, scratch)
				if state.error != .None { return 0, false }
			} else if resolve_error == .Undeclared_Name {
				found, lookup_error := semantic.lookup_name(state.artifact, params_scope, resolved.missing_name)
				if lookup_error != .None && lookup_error != .Unresolved {state.error = .Artifact_Failure; return 0, false}
				local := false
				if found != 0 {
					owner, owner_error := semantic.symbol_scope(state.artifact, found)
					if owner_error != .None {state.error = .Artifact_Failure; return 0, false}
					local = owner == params_scope
				}
				if !local && check_defer_name(state, self, resolved.missing_name) {return 0, false}
				bare_type := signature_bare_type_name(nodes, info.params[i].types)
				if bare_type != 0 && (info.params[i].any_int || resolved.missing_name == self) {
					if info.params[i].no_capture { check_no_capture_shape(state, info.params[i], nodes, false) }
					if info.params[i].any_int { check_any_int_invalid(state, info.params[i], nodes) }
				} else if info.params[i].any_int && resolved.missing_name == self {
					if !check_any_int_unresolved(state, info.params[i], nodes, proc_type, resolved) { return 0, false }
				}
				if !check_proc_report_signature_type(state, params_scope, self, resolved.missing_name, resolved.missing_span) {return 0, false}
				patterns[i] = 0
			} else {
				return 0, false
			}
		}
		for j in 0..<info.params[i].name_count {
			id, symbol_error := semantic.artifact_symbol(state.artifact, info.params[i].names[j].text, params_scope, .Variable, patterns[i], false, info.params[i].names[j].span)
			if symbol_error == .Exhausted {
				state.error = .Capacity
				return 0, false
			}
			if symbol_error != .None || id == 0 {
				return 0, false
			}
			if info.params[i].any_int && any_int_valid[i] {
				if mark_error := semantic.artifact_mark_parameter_any_int(state.artifact, id); mark_error != .None {
					state.error = .Artifact_Failure
					return 0, false
				}
			}
			if info.params[i].no_capture && no_capture_valid[i] && semantic.pattern_has_poly_var(state.artifact, patterns[i], 0) {
				if mark_error := semantic.artifact_mark_parameter_no_capture(state.artifact, id); mark_error != .None {
					state.error = .Artifact_Failure
					return 0, false
				}
			}
			if info.params[i].by_ptr && by_ptr_valid[i] {
				if mark_error := semantic.artifact_mark_parameter_by_ptr(state.artifact, id); mark_error != .None {
					state.error = .Artifact_Failure
					return 0, false
				}
			}
			if info.params[i].no_alias && no_alias_valid[i] {
				if mark_error := semantic.artifact_mark_parameter_no_alias(state.artifact, id); mark_error != .None {
					state.error = .Artifact_Failure
					return 0, false
				}
			}
			if patterns[i] == 0 {
				if !check_mark_stubbed(state, id) {
					return 0, false
				}
			}
			param_symbols[i][param_counts[i]] = id
			param_counts[i] += 1
		}
	}
	results_scope, results_error := semantic.artifact_scope(state.artifact, scope, .Block)
	if results_error == .Exhausted {
		state.error = .Capacity
		return 0, false
	}
	if results_error != .None {return 0, false}
	for i in 0..<info.param_count {
		if info.params[i].default == 0 {
			continue
		}
		inner_type := offset_strip_parens(state, info.params[i].types)
		if patterns[i] != 0 && generic_type_is_typeid(state, nodes, inner_type) {
			canonical, canonical_error := semantic.type_identity(state.artifact, patterns[i])
			if canonical_error != .None {state.error = .Artifact_Failure; return 0, false}
			type_info, type_error := semantic.type_info(state.artifact, canonical)
			if type_error != .None {state.error = .Artifact_Failure; return 0, false}
			if type_info.kind == .Typeid {
				type_node, type_ok := check_at(nodes, inner_type)
				if !type_ok {return 0, false}
				found, err := semantic.check_poly_param_default(true, type_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, found, err) {return 0, false}
				continue
			}
		}
		check_proc_param_default(state, nodes, params_scope, info.params[:info.param_count], i, patterns[i], spellings[i], param_symbols[i][:param_counts[i]], scratch)
		if state.error != .None {
			return 0, false
		}
	}
	self_stubbed_bare := false
	for i in 0..<info.param_count {
		if patterns[i] != 0 { continue }
		bare := signature_bare_type_name(nodes, info.params[i].types)
		bare_node, bare_ok := check_at(nodes, bare)
		if !bare_ok { continue }
		bare_name, name_ok := check_node_text(state, bare_node)
		if !name_ok || bare_name != self { continue }
		for j in 0..<info.params[i].name_count {
			if info.params[i].names[j].text == self { self_stubbed_bare = true }
		}
	}
	if info.result_count == 1 {
		if info.result.types == 0 {
			return 0, false
		}
		check_type_conventions(state, nodes, info.result.types)
		resolved, resolve_error := resolve_type(state.artifact, params_scope, state.snapshot, nodes, info.result.types, state.description, scratch, &state.matrix_dims)
		if resolve_error == .Undeclared_Name && check_defer_name(state, self, resolved.missing_name) {
			return 0, false
		}
		if resolve_error == .Undeclared_Name {
			if !check_proc_report_signature_type(state, params_scope, self, resolved.missing_name, resolved.missing_span, self_stubbed_bare) {
				return 0, false
			}
			resolved.pattern = 0
		} else if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
			return 0, false
		}
		if info.result.default != 0 && resolved.pattern != 0 {
			result_spelling := check_alias_goal(state, params_scope, nodes, info.result.types, resolved.pattern, resolved.spelling, scratch)
			_, result_reported := check_proc_default_value(state, nodes, params_scope, info.params[:info.param_count], "", resolved.pattern, result_spelling, info.result.default, scratch)
			_ = result_reported
			if state.error != .None {
				return 0, false
			}
		}
		// One shared declaration binds every name to the same
		// type, so `(a, b: int)` records two results; a bare type
		// keeps the synthesized `result` name.
		repeats := info.result.name_count
		if repeats == 0 {
			repeats = 1
		}
		for j in 0..<repeats {
			result_name := "result"
			result_span := source.Span{}
			if info.result.name_count > 0 {
				result_name = info.result.names[j].text
				result_span = info.result.names[j].span
			}
			result_id, symbol_error := semantic.artifact_symbol(state.artifact, result_name, results_scope, .Variable, resolved.pattern, false, result_span)
			if symbol_error == .Exhausted {
				state.error = .Capacity
				return 0, false
			}
			if symbol_error != .None || result_id == 0 {
				return 0, false
			}
			if resolved.pattern == 0 {
				if !check_mark_stubbed(state, result_id) {
					return 0, false
				}
			}
		}
	} else if info.result_count > 1 {
		for i in 0..<info.result_count {
			if info.results[i].types == 0 {
				return 0, false
			}
			check_type_conventions(state, nodes, info.results[i].types)
			resolved, resolve_error := resolve_type(state.artifact, params_scope, state.snapshot, nodes, info.results[i].types, state.description, scratch, &state.matrix_dims)
			if resolve_error == .Undeclared_Name && check_defer_name(state, self, resolved.missing_name) {
				return 0, false
			}
			if resolve_error == .Undeclared_Name {
				if !check_proc_report_signature_type(state, params_scope, self, resolved.missing_name, resolved.missing_span, self_stubbed_bare) {
					return 0, false
				}
				resolved.pattern = 0
			} else if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
				return 0, false
			}
			if info.results[i].default != 0 && resolved.pattern != 0 {
				result_spelling := check_alias_goal(state, params_scope, nodes, info.results[i].types, resolved.pattern, resolved.spelling, scratch)
				_, result_reported := check_proc_default_value(state, nodes, params_scope, info.params[:info.param_count], "", resolved.pattern, result_spelling, info.results[i].default, scratch)
				_ = result_reported
				if state.error != .None {
					return 0, false
				}
			}
			result_span := source.Span{}
			result_name := ""
			if info.results[i].name_count > 0 {
				result_name = info.results[i].names[0].text
				result_span = info.results[i].names[0].span
			} else {
				name_buffer: [32]u8
				synthesized, synthesized_ok := check_proc_result_name(&info, i, name_buffer[:])
				if !synthesized_ok {
					return 0, false
				}
				result_name = synthesized
			}
			result_id, symbol_error := semantic.artifact_symbol(state.artifact, result_name, results_scope, .Variable, resolved.pattern, false, result_span)
			if symbol_error == .Exhausted {
				state.error = .Capacity
				return 0, false
			}
			if symbol_error != .None || result_id == 0 {
				return 0, false
			}
			if resolved.pattern == 0 {
				if !check_mark_stubbed(state, result_id) {
					return 0, false
				}
			}
		}
	}
	made, made_error := semantic.artifact_proc(state.artifact, params_scope, results_scope, info.convention)
	if made_error == .Exhausted {
		state.error = .Capacity
		return 0, false
	}
	if made_error != .None || made == 0 {
		return 0, false
	}
	if written, written_ok := group_written_signature(state, nodes, proc_type, &info, scratch); written_ok {
		if semantic.artifact_proc_signature_text(state.artifact, made, written) != .None {
			state.error = .Artifact_Failure
			return 0, false
		}
	} else if state.error != .None {
		return 0, false
	}
	check_note_optional_tag(state, nodes, proc_type, made)
	return made, true
}

// A procedure value cannot serve as its own signature type.
@(private="package", require_results)
check_proc_report_signature_type :: proc(state: ^Check_State, scope: semantic.Scope_ID, self, name: string, span: source.Span, self_stubbed_bare := false) -> bool {
	if self == "" || name != self { return check_proc_report_undeclared(state, scope, name, span) }
	for i in 0..<state.msg_used {
		if state.messages[i].code == "SEM025" && state.messages[i].primary == span { return true }
	}
	symbol, lookup_error := semantic.lookup_name(state.artifact, scope, name)
	if lookup_error != .None && lookup_error != .Unresolved { state.error = .Artifact_Failure; return false }
	if self_stubbed_bare && symbol != 0 && state.stubbed != nil {
		if _, marked := state.stubbed[symbol]; marked {
			found, err := semantic.check_failed_type_name(name, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			return check_reported(state, found, err)
		}
	}
	found, err := semantic.check_parameter_value_type(name, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	return check_reported(state, found, err)
}

// Reports one truly absent signature name at its site outside
// any body walk. Answers whether the finding drained.
@(private="package")
check_proc_report_undeclared :: proc(state: ^Check_State, scope: semantic.Scope_ID, name: string, span: source.Span) -> bool {
	for i in 0..<state.msg_used {
		if state.messages[i].code == "SEM025" && state.messages[i].primary == span { return true }
	}
	// The implicit `context` name never resolves as a type: report
	// its own shape instead of the undeclared one.
	if name == "context" {
		return check_report_context(state, span, true)
	}
	symbol, use_diagnostics, use_error := semantic.check_use(state.artifact, scope, name, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if use_error == .Exhausted {
		state.error = .Capacity
		return false
	}
	if use_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	if check_foreign_library_use(state, scope, name, span, symbol) {return state.error == .None}
	if use_diagnostics != 0 || symbol == 0 { return check_drain(state, use_diagnostics) }
	if state.stubbed != nil {
		if _, marked := state.stubbed[symbol]; marked {
			found, err := semantic.check_failed_type_name(name, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			return check_reported(state, found, err)
		}
	}
	found, err := semantic.check_parameter_value_type(name, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	return check_reported(state, found, err)
}

// Validates one procedure type's calling convention against the
// reference vocabulary: the literal decodes first (so `"c\x64ecl"`
// answers `cdecl`), then unknown decoded spellings report quoting
// the written literal at the convention token, and checking
// continues with the stored spelling so callers and bodies keep
// their own findings. Anything else, including absent
// conventions, passes silently so later stages keep their own
// paths. Normal calls answer false only on tool failure; quiet calls
// also answer false for an unknown decoded convention without reporting.
@(private="package")
check_proc_convention :: proc(state: ^Check_State, nodes: []syntax.Node, proc_type: syntax.Node_ID, point := false, quiet := false) -> bool {
	kids: [10]syntax.Node_ID
	count := check_children(nodes, proc_type, kids[:])
	if count < 0 {
		return true
	}
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok || child.kind != .Calling_Convention {
			continue
		}
		if state.error != .None {
			return false
		}
		written, written_ok := check_node_text(state, child)
		if !written_ok {
			return state.error == .None
		}
		decoded, decode_ok := check_convention_text(state, nodes, kids[i])
		if !decode_ok {
			return state.error == .None
		}
		if check_calling_kind(decoded) {
			return true
		}
		if quiet {return false}
		span := child.span
		if point {span.end = span.start}
		check_report_bad_convention(state, span, written)
		return state.error == .None
	}
	return true
}

// Answers one calling-convention node's decoded literal text for
// vocabulary checks: escapes decode like ordinary string literals.
// Anything undecodable, or a non-string token, answers unhappy so
// the caller keeps its existing path.
@(private="package", require_results)
check_convention_text :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> (string, bool) {
	node, node_ok := check_at(nodes, id)
	if !node_ok {
		return "", false
	}
	if int(node.tokens.start) >= len(state.tokens) {
		return "", false
	}
	token := state.tokens[int(node.tokens.start)]
	#partial switch token.kind {
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String:
	case:
		return "", false
	}
	if u64(token.origin) >= u64(len(state.raw)) {
		return "", false
	}
	raw := state.raw[int(token.origin)]
	decoded, decode_error := literal.decode_text(state.snapshot, raw, state.strings)
	if decode_error != .None || decoded.has_errors {
		return "", false
	}
	return string(state.strings[:decoded.byte_count]), true
}

// Answers whether one decoded calling-convention name is a
// reference convention: `odin`, `contextless`, `c`, `cdecl`,
// `stdcall`, `fastcall`, `sysv`, `win64`, `system`, `naked`, or
// `none`, case-sensitively. Anything else answers false.
@(private="package", require_results)
check_calling_kind :: proc(text: string) -> bool {
	switch text {
	case "odin", "contextless", "c", "cdecl", "stdcall", "fastcall", "sysv", "win64", "system", "naked", "none":
		return true
	}
	return false
}

// Reports one unknown calling convention quoting the written
// literal at its span. Answers false only on tool failure.
@(private="package")
check_report_bad_convention :: proc(state: ^Check_State, span: source.Span, written: string) -> bool {
	if message, message_ok := check_pool_compose(state, "Syntax Error: Unknown procedure calling convention: '", written, "'"); message_ok {
		check_report(state, span, "SEM025", message)
	}
	return state.error == .None
}

// Checks a resolved map key at its map type span. Unresolved keys retain
// their ordinary name-resolution diagnostics.
@(private="package")
check_resolved_map_key :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, node: syntax.Node) {
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 { return }
	parameters: syntax.Node_ID
	for i in 0..<count {
		child, ok := check_at(nodes, kids[i])
		if ok && child.kind == .Type_Parameters { parameters = kids[i]; break }
	}
	key: [2]syntax.Node_ID
	if parameters == 0 || check_children(nodes, parameters, key[:]) != 1 { return }
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, state.allocator, state.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	resolved, err := resolve_type(state.artifact, state.scope, state.snapshot, nodes, key[0], state.description, scratch, &state.matrix_dims)
	if err == .Artifact_Failure { state.error = .Artifact_Failure; return }
	if err != .None || resolved.pattern == 0 || resolved.spec != 0 { return }
	valid, key_error := semantic.is_map_key_type(state.artifact, resolved.pattern)
	if key_error != .None { return }
	if valid { return }
	spelling, ok := semantic.render_deref_type(state.artifact, resolved.pattern, state.description, scratch)
	if !ok { return }
	_ = recovery_report_map_key(state, spelling, node.span)
}

// Detects map nesting and an enclosing parameter prefix using syntax handles.
@(private="package")
check_map_recovery_independent :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> bool {
	node, ok := check_at(nodes, id)
	if !ok { return false }
	parent := node.parent
	for parent != 0 {
		owner, owner_ok := check_at(nodes, parent)
		if !owner_ok { return false }
		if owner.kind == .Map_Type { return false }
		if owner.kind == .Parameter_Declaration {
			param: Sig_Param
			if generic_read_param(state, nodes, parent, &param) && param.any_int { return false }
		}
		parent = owner.parent
	}
	for candidate, index in nodes {
		if candidate.kind != .Map_Type || syntax.Node_ID(index + 1) == id { continue }
		parent = candidate.parent
		for parent != 0 {
			if parent == id { return false }
			owner, owner_ok := check_at(nodes, parent)
			if !owner_ok { return false }
			parent = owner.parent
		}
	}
	return true
}

// Reports unresolved names in one map component, retaining the structural
// spelling needed for key validation. Pending declarations wait for retry.
@(private="package")
check_unresolved_map_part :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, map_span: source.Span, key: bool) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, state.allocator, state.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	resolved, err := resolve_type(state.artifact, state.scope, state.snapshot, nodes, id, state.description, scratch, &state.matrix_dims)
	if err == .Artifact_Failure { state.error = .Artifact_Failure; return }
	if err == .Unsupported_Shape {
		if missing, found := recovery_find_missing(state, nodes, id, 0); found { resolved, err = missing, .Undeclared_Name }
		if state.error != .None { return }
	}
	if err != .Undeclared_Name || (check_defer_name(state, "", resolved.missing_name) && !recovery_failed_symbol(state, resolved.missing_name)) { return }
	extra := make([dynamic]Resolve_Result, 0, 4, scratch)
	if extra == nil { state.error = .Capacity; return }
	defer delete(extra)
	out: [2048]u8
	used := 0
	if !recovery_type_append(state, nodes, id, resolved.missing_span, out[:], &used, scratch, &extra, true, 0) {
		if used < 0 { state.error = .Capacity }
		return
	}
	if key {
		valid, known := recovery_map_key(state, nodes, id, scratch, false, 0)
		if state.error != .None { return }
		if known && !valid && !recovery_report_map_key(state, string(out[:used]), map_span) { return }
	}
	if !recovery_report_missing(state, nodes, 0, resolved) { return }
	for missing in extra {
		if !recovery_report_missing(state, nodes, 0, missing) { return }
	}
}

// Checks each unresolved component separately so neither key nor value
// suppresses the other's finding.
@(private="package")
check_unresolved_map :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, node: syntax.Node) {
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 { return }
	parameters, element: syntax.Node_ID
	for i in 0..<count {
		child, ok := check_at(nodes, kids[i])
		if !ok { return }
		if child.kind == .Operator { continue }
		if child.kind == .Type_Parameters { parameters = kids[i] } else { element = kids[i] }
	}
	key: [2]syntax.Node_ID
	if parameters == 0 || element == 0 || check_children(nodes, parameters, key[:]) != 1 { return }
	check_unresolved_map_part(state, nodes, key[0], node.span, true)
	if state.error != .None { return }
	check_unresolved_map_part(state, nodes, element, node.span, false)
}

// Finds a map key whose declared type has not been assigned yet. A map
// resolves its value first, so that dependency may otherwise be hidden.
@(private="package")
check_pending_map_key :: proc(state: ^Check_State, scope: semantic.Scope_ID, nodes: []syntax.Node, id: syntax.Node_ID, self: string, scratch: mem.Allocator, depth: int) -> bool {
	if state.map_key_settling || depth > 64 { return false }
	node, ok := check_at(nodes, id)
	if !ok { return false }
	kids: [64]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 { return false }
	if node.kind == .Map_Type {
		for i in 0..<count {
			child, child_ok := check_at(nodes, kids[i])
			if !child_ok || child.kind != .Type_Parameters { continue }
			key: [2]syntax.Node_ID
			if check_children(nodes, kids[i], key[:]) != 1 { break }
			resolved, err := resolve_type(state.artifact, scope, state.snapshot, nodes, key[0], state.description, scratch, &state.matrix_dims)
			if err == .Artifact_Failure { state.error = .Artifact_Failure; return false }
			if err == .Unsupported_Shape {
				if missing, found := recovery_find_missing(state, nodes, key[0], 0); found { resolved, err = missing, .Undeclared_Name }
				if state.error != .None { return false }
			}
			if err == .Undeclared_Name && resolved.missing_name != self {
				symbol, lookup_error := semantic.lookup_name(state.artifact, scope, resolved.missing_name)
				if lookup_error == .None && symbol != 0 {
					type, type_error := semantic.symbol_type(state.artifact, symbol)
					if type_error == .None && type == 0 {
						for symbol_id, index in state.symbols {
							if symbol_id == symbol && !state.done[index] { return true }
						}
				}
				}
			}
			break
		}
	}
	for i in 0..<count {
		if check_pending_map_key(state, scope, nodes, kids[i], self, scratch, depth + 1) { return true }
		if state.error != .None { return false }
	}
	return false
}

// Validates every calling convention in one type subtree against
// the reference vocabulary, reporting each unknown spelling at
// its own token. Values already validate through procedure-type
// construction; this covers every pure type position (aliases,
// annotations, parameters, results, fields, composites, casts),
// including nested procedure types. Matrix dimensions validate
// here too: row and column expressions evaluate with diagnostics,
// the element checks its domain, and valid shapes cache their
// minted type by span for resolution (pending dependencies replay
// the undeclared protocol). Literals decode before
// comparison so escaped spellings behave; undecodable spellings
// keep the silent path. Depth caps pathological nesting by
// stopping silently. Answers false when any finding reported,
// true otherwise (and on tool failure, when the state already
// latched it).
@(private="package")
check_type_conventions :: proc(state: ^Check_State, nodes: []syntax.Node, root: syntax.Node_ID) -> bool {
	return check_type_conventions_depth(state, nodes, root, 0)
}

// Maximum type nesting examined for conventions. Deeper shapes
// stay silent; recovered trees are finite so the cap only guards
// pathological input.
TYPE_CONVENTION_DEPTH :: 64

// Checks proven zero divisors inside pointer annotations without resolving
// unrelated type or value syntax. Repeated signature visits report once.
@(private="package")
check_pointer_annotation_zero :: proc(state: ^Check_State, nodes: []syntax.Node, root: syntax.Node_ID, scratch: mem.Allocator) -> bool {
	saved := state.active
	state.active = nodes
	defer state.active = saved
	current := root
	pointer_seen := false
	for _ in 0..<32 {
		current = offset_strip_parens(state, current)
		node, ok := check_at(nodes, current)
		if !ok || node.kind != .Pointer_Type {break}
		pointer_seen = true
		kids: [2]syntax.Node_ID
		if check_children(nodes, current, kids[:]) != 2 {return false}
		current = kids[1]
	}
	if !pointer_seen {return false}
	return check_known_zero_divisor(state, nodes, current, scratch)
}

// Checks a bounded decimal division or remainder with a proven zero divisor.
@(private="package")
check_known_zero_divisor :: proc(state: ^Check_State, nodes: []syntax.Node, root: syntax.Node_ID, scratch: mem.Allocator) -> bool {
	current := offset_strip_parens(state, root)
	node, ok := check_at(nodes, current)
	if !ok || node.kind != .Binary_Expression {return false}
	op, op_ok := check_operator_child(state, current)
	if !op_ok {return false}
	op_text, text_ok := check_node_text(state, op)
	if !text_ok || (op_text != "/" && op_text != "%") {return false}
	sides: [2]syntax.Node_ID
	if check_operands(state, current, sides[:]) != 2 {return false}
	left, left_ok := check_at(nodes, offset_strip_parens(state, sides[0]))
	if !left_ok || left.kind != .Literal_Expression {return false}
	left_text, left_text_ok := check_node_text(state, left)
	if !left_text_ok || len(left_text) == 0 || !check_pointer_annotation_zero_expr(state, nodes, sides[1]) {return false}
	for i in 0..<len(left_text) {if left_text[i] < '0' || left_text[i] > '9' {return false}}
	right_node, span_ok := check_at(nodes, sides[1])
	if !span_ok {return false}
	for i in 0..<state.msg_used {
		message := state.messages[i]
		if message.primary == right_node.span && semantic.reported_zero_divisor(state.messages[i:i+1]) {return true}
	}
	before := state.msg_used
	_ = check_eval(state, current, scratch)
	return state.error == .None && semantic.reported_zero_divisor(state.messages[before:state.msg_used])
}

// Checks a bounded zero divisor in a fixed-array annotation with a known
// unshadowed element type; unproven element and bound shapes stay untouched.
@(private="package")
check_array_annotation_zero :: proc(state: ^Check_State, nodes: []syntax.Node, root: syntax.Node_ID, scratch: mem.Allocator) -> bool {
	saved := state.active
	state.active = nodes
	defer state.active = saved
	array := offset_strip_parens(state, root)
	node, ok := check_at(nodes, array)
	if !ok || node.kind != .Array_Type {return false}
	kids: [8]syntax.Node_ID
	count := check_children(nodes, array, kids[:])
	if count < 0 {return false}
	parameters, element: syntax.Node_ID
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {return false}
		if child.kind == .Operator {continue}
		if child.kind == .Type_Parameters {
			if parameters != 0 {return false}
			parameters = kids[i]
		} else {
			if element != 0 {return false}
			element = kids[i]
		}
	}
	elem, elem_ok := check_at(nodes, element)
	if parameters == 0 || !elem_ok || elem.kind != .Identifier_Expression {return false}
	name, name_ok := check_node_text(state, elem)
	if !name_ok || (name != "int" && name != "bool") || check_select_pending(state, name) {return false}
	symbol, err := semantic.lookup_name(state.artifact, state.scope, name)
	if err != .None && err != .Unresolved {state.error = .Artifact_Failure; return false}
	if symbol != 0 {return false}
	bound: [1]syntax.Node_ID
	if check_children(nodes, parameters, bound[:]) != 1 {return false}
	return check_known_zero_divisor(state, nodes, bound[0], scratch)
}

// Recognizes zero or a subtraction of identical decimal literals.
@(private="package")
check_pointer_annotation_zero_expr :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> bool {
	inner := offset_strip_parens(state, id)
	node, ok := check_at(nodes, inner)
	if !ok {return false}
	if node.kind == .Literal_Expression {
		text, text_ok := check_node_text(state, node)
		return text_ok && text == "0"
	}
	if node.kind != .Binary_Expression {return false}
	op, op_ok := check_operator_child(state, inner)
	if !op_ok {return false}
	op_text, text_ok := check_node_text(state, op)
	if !text_ok || op_text != "-" {return false}
	sides: [2]syntax.Node_ID
	if check_operands(state, inner, sides[:]) != 2 {return false}
	left, left_ok := check_at(nodes, offset_strip_parens(state, sides[0]))
	right, right_ok := check_at(nodes, offset_strip_parens(state, sides[1]))
	if !left_ok || !right_ok || left.kind != .Literal_Expression || right.kind != .Literal_Expression {return false}
	left_text, left_text_ok := check_node_text(state, left)
	right_text, right_text_ok := check_node_text(state, right)
	if !left_text_ok || !right_text_ok || len(left_text) == 0 || left_text != right_text {return false}
	for i in 0..<len(left_text) {if left_text[i] < '0' || left_text[i] > '9' {return false}}
	return true
}

@(private="package")
check_type_conventions_depth :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, depth: int) -> bool {
	if depth > TYPE_CONVENTION_DEPTH {
		return true
	}
	node, node_ok := check_at(nodes, id)
	if !node_ok {
		return true
	}
	if node.kind == .Calling_Convention {
		written, written_ok := check_node_text(state, node)
		if !written_ok {
			return state.error == .None
		}
		decoded, decode_ok := check_convention_text(state, nodes, id)
		if !decode_ok {
			return state.error == .None
		}
		if check_calling_kind(decoded) {
			return true
		}
		check_report_bad_convention(state, node.span, written)
		return false
	}
	if node.kind == .Parameter_Declaration {
		parent, parent_ok := check_at(nodes, node.parent)
		if parent_ok && parent.kind == .Parameter_List {
			parameter: Sig_Param
			if generic_read_param(state, nodes, id, &parameter) && (parameter.no_alias || parameter.by_ptr || parameter.no_capture || parameter.any_int) && parameter.types != 0 {
				type_node, type_ok := check_at(nodes, parameter.types)
				nonpointer, pointer := false, false
				if type_ok {
					#partial switch type_node.kind {
					case .Slice_Type, .Array_Type, .Dynamic_Array_Type, .Fixed_Dynamic_Array_Type, .Map_Type, .Matrix_Type, .Struct_Type, .Union_Type, .Enum_Type:
						nonpointer = true
					case .Pointer_Type, .Multi_Pointer_Type, .Procedure_Type:
						pointer = true
					}
				}
				has_poly := resolve_has_poly(nodes, parameter.types, 0)
				if parameter.no_alias && nonpointer { check_no_alias_nonpointer(state, parameter, nodes) }
				if parameter.by_ptr && pointer { check_by_ptr_pointer(state, parameter, nodes) }
				if parameter.no_capture && !has_poly && (pointer || nonpointer) { check_no_capture_shape(state, parameter, nodes, pointer) }
				if (!nonpointer && !pointer && !has_poly) || parameter.any_int {
					resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, nodes, parameter.types, state.description, state.allocator, &state.matrix_dims)
					bare_type := signature_bare_type_name(nodes, parameter.types)
					if resolve_error == .Unsupported_Shape && bare_type != 0 {
						resolved, resolve_error = resolve_type(state.artifact, state.scope, state.snapshot, nodes, bare_type, state.description, state.allocator, &state.matrix_dims)
					}
					if resolve_error == .Unsupported_Shape && parameter.any_int {
						if missing, found := recovery_find_missing(state, nodes, parameter.types, 0); found { resolved, resolve_error = missing, .Undeclared_Name }
						if state.error != .None { return false }
					}
					if resolve_error == .None && resolved.pattern != 0 && resolved.spec == 0 {
						_ = check_no_alias_type(state, parameter, nodes, resolved.pattern)
						_ = check_by_ptr_type(state, parameter, nodes, resolved.pattern)
						_ = check_no_capture_type(state, parameter, nodes, resolved.pattern)
						_ = check_any_int_type(state, parameter, nodes, resolved.pattern, 0, state.allocator)
					} else if resolve_error == .Undeclared_Name && parameter.any_int && type_ok && (!check_defer_name(state, "", resolved.missing_name) || recovery_failed_symbol(state, resolved.missing_name)) {
						if !check_any_int_unresolved(state, parameter, nodes, parent.parent, resolved) { return false }
					} else if resolve_error == .Unsupported_Shape && parameter.any_int && type_ok && type_node.kind == .Dynamic_Array_Type && !has_poly {
						if !check_any_int_dynamic_array(state, parameter, nodes, type_node.span) { return false }
					} else if resolve_error == .Artifact_Failure { state.error = .Artifact_Failure; return false }
				}
			}
			proc_node, proc_ok := check_at(nodes, parent.parent)
			owner, owner_ok := check_at(nodes, proc_node.parent)
			if proc_ok && proc_node.kind == .Procedure_Type && (!owner_ok || owner.kind != .Procedure_Expression) {
				if generic_read_param(state, nodes, id, &parameter) && parameter.types != 0 && parameter.default == 0 {
					arena: mem.Dynamic_Arena
					mem.dynamic_arena_init(&arena, state.allocator, state.allocator)
					_ = check_pointer_annotation_zero(state, nodes, parameter.types, mem.dynamic_arena_allocator(&arena))
					mem.dynamic_arena_destroy(&arena)
					if state.error != .None {return false}
				}
				if generic_read_param(state, nodes, id, &parameter) && parameter.default != 0 && parameter.name_count == 1 && !parameter.names[0].poly {
					inner := signature_bare_type_name(nodes, parameter.types)
					if generic_type_is_typeid(state, nodes, inner) {
						type_node, type_ok := check_at(nodes, inner)
						if !type_ok {return false}
						found, err := semantic.check_poly_param_default(true, type_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
						if err != .None {return check_reported(state, found, err)}
						reported := false
						for i in 0..<state.msg_used {
							message := state.messages[i]
							if found > 0 && message.code == state.wire_messages[0].code && message.primary == type_node.span && message.message == state.wire_messages[0].message {reported = true; break}
						}
						if !reported {
							if !check_reported(state, found, err) {return false}
						}
					}
				}
			}
		}
	}
	if node.kind == .Field_Declaration {
		list, list_ok := check_at(nodes, node.parent)
		list_kids: [2]syntax.Node_ID
		if list_ok && list.kind == .Field_List && check_children(nodes, node.parent, list_kids[:]) == 1 {
			fields: [3]syntax.Node_ID
			if check_children(nodes, id, fields[:]) == 3 {
				names, names_ok := check_at(nodes, fields[0])
				op, op_ok := check_at(nodes, fields[1])
				op_text, op_text_ok := check_node_text(state, op)
				one_name: [1]syntax.Node_ID
				if names_ok && names.kind == .Name_List && op_ok && op.kind == .Operator && op_text_ok && op_text == ":" && check_children(nodes, fields[0], one_name[:]) == 1 {
					arena: mem.Dynamic_Arena
					mem.dynamic_arena_init(&arena, state.allocator, state.allocator)
					_ = check_pointer_annotation_zero(state, nodes, fields[2], mem.dynamic_arena_allocator(&arena))
					mem.dynamic_arena_destroy(&arena)
					if state.error != .None {return false}
				}
			}
		}
	}
	if node.kind == .Array_Type {
		check_array_pure_count(state, nodes, id)
		if state.error != .None {return false}
	}
	if node.kind == .Matrix_Type {
		if !check_matrix_dims(state, nodes, id) {
			return false
		}
	}
	if node.kind == .Map_Type {
		check_resolved_map_key(state, nodes, id, node)
		if check_map_recovery_independent(state, nodes, id) { check_unresolved_map(state, nodes, id, node) }
	}
	kids: [64]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 {
		return true
	}
	ok := true
	for i in 0..<count {
		if !check_type_conventions_depth(state, nodes, kids[i], depth + 1) {
			ok = false
		}
		if state.error != .None {
			return false
		}
	}
	return ok
}

// Checks one non-generic procedure: records its procedure type,
// then checks straight-line body statements with return completion.
@(private="package")
check_proc_completion :: proc(state: ^Check_State, index: int, proc_type, body: syntax.Node_ID, nodes: []syntax.Node, scratch: mem.Allocator) -> (handled: bool, status: Check_Step) {
	if made, made_ok := check_proc_type(state, state.decls[index].name, state.scope, nodes, proc_type, "", scratch); made_ok {
		if assign_error := semantic.artifact_assign_symbol_type(state.artifact, state.symbols[index], made); assign_error != .None {
			state.error = .Artifact_Failure
			return true, .Skipped
		}
		// Signature-dependent init/fini rules validate now that the
		// type resolved, sharing the foreign helper: generic
		// signatures validated earlier from syntactic parts.
		decl := state.decls[index]
		if decl.has_attr && (decl.attr_flags.init_attr || decl.attr_flags.fini_attr) && !resolve_has_poly(nodes, proc_type, 0) {
			proc_span := decl.value_span
			if proc_node, proc_ok := check_at(nodes, proc_type); proc_ok {
				proc_span = proc_node.span
			}
			sig_reported, _ := check_proc_sig_attrs(state, state.outline, decl.attr_wrapper, decl.name_span, proc_span, made, scratch, true)
			if state.error != .None {
				return true, .Skipped
			}
			_ = sig_reported
		}
	}
	return check_proc_body_walk(state, state.decls[index].name, state.scope, false, proc_type, body, nodes, scratch, -1, {}, state.symbols[index])
}

// Shared procedure body walk for file-level procedures and nested
// literals: the scope parent, nesting, and completion name are the
// only caller-owned inputs. Nested literals pass the enclosing body
// scope with fresh labels, loops, results, and declarations; the
// nested members scope kinds the lookup boundary, hiding outer
// variables while sibling and self procedures, other constants,
// and package names keep resolving.
@(private="package")
check_proc_body_walk :: proc(state: ^Check_State, name: string, scope_parent: semantic.Scope_ID, nested: bool, proc_type, body: syntax.Node_ID, nodes: []syntax.Node, scratch: mem.Allocator, generic_index: int, inst: Generic_Inst, owner: semantic.Symbol_ID) -> (handled: bool, status: Check_Step) {
	saved_generic := state.generic_body
	state.generic_body = generic_index >= 0
	defer {
		state.generic_body = saved_generic
	}
	// Optional-exit depths reset at procedure boundaries: loop,
	// switch, defer, and inline depths start empty like labels and
	// loop state. The walker link and result snapshot follow below
	// once the walker exists. Save and restore around nested walks.
	saved_or_loops := state.or_loops
	saved_or_switches := state.or_switches
	saved_or_defers := state.or_defers
	saved_or_inline := state.or_inline
	saved_or_results := state.or_results
	saved_or_walker := state.or_walker
	state.or_loops = 0
	state.or_switches = 0
	state.or_defers = 0
	state.or_inline = 0
	defer {
		state.or_loops = saved_or_loops
		state.or_switches = saved_or_switches
		state.or_defers = saved_or_defers
		state.or_inline = saved_or_inline
		state.or_results = saved_or_results
		state.or_walker = saved_or_walker
	}
	results, results_ok := body_result_info(state, nodes, proc_type)
	if !results_ok {
		return true, .Skipped
	}
	region, region_ok := check_at(nodes, body)
	if !region_ok {
		return true, .Skipped
	}
	// The `none` convention forbids bodies: report at the body
	// open like the reference, then continue walking so body
	// contents keep their own findings. The same read sets the
	// implicit-`context` scope: only the default and `odin`
	// conventions carry one, so nested literals see their own
	// convention. Depth and availability save and restore around
	// nested walks like the depths above; an unreadable signature
	// keeps availability, since the walk skips past it anyway.
	saved_proc_depth := state.proc_depth
	saved_context_available := state.context_available
	state.proc_depth += 1
	state.context_available = true
	defer {
		state.proc_depth = saved_proc_depth
		state.context_available = saved_context_available
	}
	assertion_name := ""
	if scope_info: Sig_Info; generic_read_signature(state, nodes, proc_type, &scope_info) {
		inner := check_strip_convention(scope_info.convention)
		state.context_available = inner == "" || inner == "odin"
		if state.context_available && scope_info.param_count == 0 && scope_info.result_count == 0 && generic_index < 0 {
			assertion_name = name
		}
		if inner == "none" {
			point := source.Span{region.span.file, region.span.start, region.span.start}
			check_report(state, point, "SEM025", "Procedures with the calling convention \"none\" are not allowed a body")
		}
	}
	members, scope_error := semantic.artifact_scope(state.artifact, scope_parent, .Nested if nested else .Block)
	if scope_error != .None || members == 0 {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	declared := make([dynamic]string, 0, 8, state.allocator)
	if declared == nil {
		state.error = .Capacity
		return true, .Skipped
	}
	blocks := make([dynamic][]semantic.Body_Stmt, 0, 8, state.allocator)
	if blocks == nil {
		state.error = .Capacity
		return true, .Skipped
	}
	case_blocks := make([dynamic][]semantic.Body_Case, 0, 4, state.allocator)
	if case_blocks == nil {
		state.error = .Capacity
		return true, .Skipped
	}
	label_stack := make([dynamic]Body_Label, 0, 4, state.allocator)
	if label_stack == nil {
		state.error = .Capacity
		return true, .Skipped
	}
	label_seen := make([dynamic]string, 0, 4, state.allocator)
	if label_seen == nil {
		state.error = .Capacity
		return true, .Skipped
	}
	walker := Body_Walker{state = state, scope = members, assertion_name = assertion_name, procedure_name = name, sig_scope = members, scratch = scratch, declared = declared, blocks = blocks, cases = case_blocks, labels = label_stack, label_names = label_seen, results = results}
	// The walk appends through its own headers, which reallocate
	// past their initial capacities, so the walk's headers own the
	// cleanup: freeing the locals above would double-free the
	// original backing and leak the grown one.
	defer {
		delete(walker.declared[:], state.allocator)
	}
	defer {
		for branch in walker.blocks {
			delete(branch, state.allocator)
		}
		delete(walker.blocks[:], state.allocator)
	}
	defer {
		for clauses in walker.cases {
			delete(clauses, state.allocator)
		}
		delete(walker.cases[:], state.allocator)
	}
	defer {
		delete(walker.labels[:], state.allocator)
	}
	defer {
		delete(walker.label_names[:], state.allocator)
	}
	params_ok := false
	if generic_index >= 0 {
		params_ok = body_declare_generic(&walker, nodes, proc_type, state.generics[generic_index], inst)
	} else {
		params_ok = body_declare_params(&walker, nodes, proc_type)
	}
	if state.error != .None {
		return true, .Skipped
	}
	if !params_ok && !walker.deferred {walker.incomplete = true}
	body_resolve_results(&walker, nodes, proc_type)
	if state.error != .None {
		return true, .Skipped
	}
	// The optional-exit walker link and result snapshot follow the
	// new procedure; depths above already reset for the boundary.
	state.or_walker = &walker
	state.or_results = walker.results
	// The body block nests beneath the signature scope, so
	// body-level declarations shadow parameters while named
	// results keep their binding against direct shadowing.
	// Scope failures are internal and abort the walk. The
	// walker's scope moves now, but state.scope only moves
	// under the save/restore below, so early returns never
	// leak a stale scope into later checking.
	if !body_open_scope(&walker) {
		return true, .Skipped
	}
	walker.body_scope = walker.scope
	retained, region_found := parsed_unit_region(state.parsed, .Body, region.tokens)
	active, body_root := retained.nodes, retained.root
	buffer: []syntax.Node
	defer if buffer != nil {
		delete(buffer, state.allocator)
	}
	if region_found {
		end := int(body_root)
		for end < len(active) && active[end].parent >= body_root {end += 1}
		if end - int(body_root) + 3 > BODY_NODES {
			state.error = .Capacity
			return true, .Skipped
		}
	}
	if !region_found {
		buffer = make([]syntax.Node, BODY_NODES, state.allocator)
		if buffer == nil {
			state.error = .Capacity
			return true, .Skipped
		}
		parsed, parse_error := parser.parse_body(state.snapshot, state.tokens, region.tokens, state.workspace, false, buffer, state.messages[state.msg_used:])
		if parse_error != .None {
			state.error = .Artifact_Failure
			if parse_error == .Insufficient_Buffers {state.error = .Capacity}
			return true, .Skipped
		}
		if parsed.has_errors || parsed.node_count == 0 || parsed.node_count > len(buffer) || parsed.body == 0 {
			return true, .Skipped
		}
		active = buffer[:parsed.node_count]
		body_root = parsed.body
	}
	root, root_ok := check_at(active, body_root)
	if !root_ok || root.kind != .Block_Statement {
		return true, .Skipped
	}
	stmt_count := 0
	for node in active {
		if node.parent == body_root && node.kind != .Empty_Statement {
			stmt_count += 1
		}
	}
	stmts := make([]semantic.Body_Stmt, stmt_count, state.allocator)
	if stmt_count > 0 && stmts == nil {
		state.error = .Capacity
		return true, .Skipped
	}
	defer if stmts != nil {
		delete(stmts, state.allocator)
	}
	saved_active := state.active
	saved_scope := state.scope
	state.active = active
	state.scope = walker.scope
	defer {
		state.active = saved_active
		state.scope = saved_scope
	}
	walker.active = active
	walker.body_root = body_root
	body_hoist_consts(&walker, active, body_root)
	if state.error != .None {
		return true, .Skipped
	}
	completed := body_walk_statements(&walker, active, body_root, stmts, params_ok)
	if state.error != .None {
		return true, .Skipped
	}
	if walker.incomplete {
		if walker.deferred {return true, .Deferred}
		return true, .Skipped
	}
	if !completed {
		if walker.reported {
			return true, .Checked
		}
		if walker.deferred {
			return true, .Deferred
		}
		return true, .Skipped
	}
	if walker.reported {
		return true, .Checked
	}
	if walker.deferred {
		return true, .Deferred
	}
	if results.count == 0 {
		if state.retain_semantics && !nested && generic_index < 0 && owner != 0 && stmt_count == 0 {
			type, type_error := semantic.symbol_type(state.artifact, owner)
			if type_error != .None {state.error = .Artifact_Failure; return true, .Skipped}
			if type != 0 {
				if semantic.artifact_record_empty_procedure(state.artifact, {owner, region.span}) != .None {state.error = .Artifact_Failure; return true, .Skipped}
			}
		}
		if state.retain_semantics && !nested && generic_index < 0 && owner != 0 && stmt_count == 1 && walker.return_callee != 0 && walker.return_callee != owner {
			direct := false
			for node in active {if node.parent == body_root && node.kind == .Expression_Statement {direct = true; break}}
			owner_scope, owner_error := semantic.symbol_scope(state.artifact, owner)
			callee_scope, callee_error := semantic.symbol_scope(state.artifact, walker.return_callee)
			owner_type, type_error := semantic.symbol_type(state.artifact, owner)
			owner_kind, kind_error := semantic.symbol_kind(state.artifact, owner)
			if owner_error != .None || callee_error != .None || type_error != .None || kind_error != .None {state.error = .Artifact_Failure; return true, .Skipped}
			if direct && owner_scope == callee_scope && owner_kind == .Procedure && owner_type != 0 {
				if semantic.artifact_record_call_return(state.artifact, {owner, walker.return_callee, 0, walker.return_span}) != .None {state.error = .Artifact_Failure; return true, .Skipped}
			}
		}
		return true, .Checked
	}
	if region.span.end == 0 || region.span.end - 1 < region.span.start {
		return true, .Skipped
	}
	point := source.Span{region.span.file, region.span.end - 1, region.span.end}
	found, body_error := semantic.check_proc_body(name, stmts, results.count, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if body_error == .Exhausted {
		state.error = .Capacity
		return true, .Skipped
	}
	if body_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	if !check_drain(state, found) {
		return true, .Skipped
	}
	if state.retain_semantics && !nested && generic_index < 0 && owner != 0 && found == 0 && stmt_count == 1 && walker.return_constant != 0 && walker.results.type_count == 1 {
		for node in active {
			if node.parent != body_root || node.kind != .Return_Statement {continue}
			type, type_error := semantic.symbol_type(state.artifact, owner)
			if type_error != .None {state.error = .Artifact_Failure; return true, .Skipped}
			if type != 0 {
				record := semantic.Constant_Return{owner, walker.results.types[0], walker.return_constant, walker.return_span}
				if semantic.artifact_record_constant_return(state.artifact, record) != .None {state.error = .Artifact_Failure; return true, .Skipped}
			}
		}
	}
	if state.retain_semantics && !nested && generic_index < 0 && owner != 0 && found == 0 && stmt_count == 1 && walker.return_callee != 0 && walker.return_callee != owner && walker.results.type_count == 1 {
		direct_return := false
		for node in active {if node.parent == body_root && node.kind == .Return_Statement {direct_return = true; break}}
		owner_scope, owner_error := semantic.symbol_scope(state.artifact, owner)
		callee_scope, callee_error := semantic.symbol_scope(state.artifact, walker.return_callee)
		if owner_error != .None || callee_error != .None {state.error = .Artifact_Failure; return true, .Skipped}
		owner_type, type_error := semantic.symbol_type(state.artifact, owner)
		owner_kind, kind_error := semantic.symbol_kind(state.artifact, owner)
		if type_error != .None || kind_error != .None {state.error = .Artifact_Failure; return true, .Skipped}
		results: [1]semantic.Type_ID
		matches := false
		if owner_type != 0 {
			result_count, result_error := semantic.proc_result_types(state.artifact, owner_type, results[:])
			if result_error == .None && result_count == 1 {
				match, match_error := semantic.types_equal(state.artifact, results[0], walker.results.types[0])
				matches = match_error == .None && match
			}
		}
		if direct_return && owner_scope == callee_scope && owner_kind == .Procedure && matches {
			record := semantic.Call_Return{owner, walker.return_callee, walker.results.types[0], walker.return_span}
			if semantic.artifact_record_call_return(state.artifact, record) != .None {state.error = .Artifact_Failure; return true, .Skipped}
		}
	}
	return true, .Checked
}

// Splits one procedure expression into its signature and body or marker.
@(private="package", require_results)
body_proc_parts :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> (proc_type, body: syntax.Node_ID, bodyless, ok: bool) {
	node, node_ok := check_at(nodes, id)
	if !node_ok || node.kind != .Procedure_Expression {return 0, 0, false, false}
	kids: [4]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 {return 0, 0, false, false}
	marker := false
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {return 0, 0, false, false}
		if child.kind == .Procedure_Type {
			if proc_type != 0 {return 0, 0, false, false}
			proc_type = kids[i]
		} else if child.kind == .Region {
			if body != 0 {return 0, 0, false, false}
			body = kids[i]
		} else if child.kind == .Operator {
			if text, text_ok := check_node_text(state, child); text_ok && text == "---" {marker = true}
		}
	}
	bodyless = marker && body == 0 && proc_type != 0
	return proc_type, body, bodyless, proc_type != 0 && (body != 0 || bodyless)
}

// Locates a bodyless literal's signature, excluding suffix tags and the
// closing delimiter of a nonempty parameter or result list.
@(private="package")
body_bodyless_literal_span :: proc(state: ^Check_State, nodes: []syntax.Node, proc_type: syntax.Node_ID) -> (span: source.Span, tags: bool, ok: bool) {
	node, node_ok := check_at(nodes, proc_type)
	if !node_ok {return {}, false, false}
	span = node.span
	end := int(node.tokens.end)
	kids: [10]syntax.Node_ID
	count := check_children(nodes, proc_type, kids[:])
	if count < 0 {return {}, false, false}
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if child_ok && child.kind == .Procedure_Tag_List {end, tags = int(child.tokens.start), true; break}
	}
	if end <= int(node.tokens.start) || end > len(state.tokens) {return {}, false, false}
	last := end - 1
	if state.tokens[last].kind == .Close_Paren {
		before := last - 1
		for before >= int(node.tokens.start) && (state.tokens[before].kind == .Comma || (state.tokens[before].kind == .Semicolon && state.tokens[before].synthetic)) {before -= 1}
		if before >= int(node.tokens.start) && state.tokens[before].kind != .Open_Paren {last = before}
	}
	span.end = state.tokens[last].span.end
	return span, tags, true
}

// Reports the declaration-level body requirement after convention validation.
@(private="package")
check_bodyless_constant :: proc(state: ^Check_State, nodes: []syntax.Node, proc_type: syntax.Node_ID, span: source.Span) -> bool {
	before := state.msg_used
	if !check_proc_convention(state, nodes, proc_type, true) {return false}
	if state.msg_used != before {return true}
	point := source.Span{span.file, span.start, span.start}
	message := "Only a foreign procedure cannot have a body"
	if resolve_has_poly(nodes, proc_type, 0) {message = "Polymorphic procedures must have a body"}
	return check_report(state, point, TAG_SEM, message)
}

// Answers one nested procedure's type row for its name, optionally including
// an unannotated bodyless constant while its declaration remains checked:
// a recorded procedure type, or zero when the signature defers,
// fails silently, or is generic. Truly absent signature names
// report through the shared row entry exactly like file-level
// procedures, so callers check against the stub on retry.
body_literal_proc_type :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, name: string, allow_bodyless := false) -> semantic.Type_ID {
	state := walker.state
	proc_type, _, bodyless, parts_ok := body_proc_parts(state, active, id)
	if bodyless && (!allow_bodyless || !check_proc_convention(state, active, proc_type, quiet = true)) {return 0}
	if !parts_ok || resolve_has_poly(active, proc_type, 0) {
		return 0
	}
	made, made_ok := check_proc_type(state, name, walker.scope, active, proc_type, "", walker.scratch)
	if state.error != .None || !made_ok {
		return 0
	}
	return made
}

// Walks one nested procedure literal with a boundary walker, so
// branches and returns bind inside while closures resolve outward.
// Plain non-generic literals only; anything else stays unchecked.
// Inner findings mark the outer walk reported, keeping the
// findings-conclude-the-pass invariant. Answers whether the inner
// walk deferred.
@(private="package")
body_walk_nested_proc :: proc(walker: ^Body_Walker, active: []syntax.Node, name_kids: [BODY_KIDS]syntax.Node_ID, name_count, value_index: int, id: syntax.Node_ID) -> bool {
	state := walker.state
	proc_type, body, _, parts_ok := body_proc_parts(state, active, id)
	if !parts_ok || body == 0 {
		walker.incomplete = true
		return false
	}
	if resolve_has_poly(active, proc_type, 0) {
		walker.incomplete = true
		return false
	}
	name_id := name_kids[0]
	if value_index < name_count {
		name_id = name_kids[value_index]
	}
	name_node, name_ok := check_at(active, name_id)
	if !name_ok {
		walker.incomplete = true
		return false
	}
	name_text, text_ok := check_node_text(state, name_node)
	if !text_ok {
		walker.incomplete = true
		return false
	}
	// Suffix-tag policy for nested procedures reports here so
	// instantiation-time findings locate the nested signature.
	// Generic bodies only walk on instantiation, which gives the
	// required declaration/instantiation provenance.
	if check_proc_tag_policy(state, active, proc_type, walker.scope, walker.scratch) {
		if state.error != .None {
			return false
		}
		walker.reported = true
		return false
	}
	if state.error != .None {
		return false
	}
	before := state.msg_used
	_, status := check_proc_body_walk(state, name_text, walker.scope, true, proc_type, body, active, walker.scratch, -1, {}, 0)
	if status == .Skipped {walker.incomplete = true}
	if state.msg_used > before {
		walker.reported = true
	}
	return status == .Deferred
}

// Answers one signature's result count and whether every result
// binds a name. Anything outside a bare result list of named
// parameter declarations or bare types fails the shape.
@(private="package")
body_result_info :: proc(state: ^Check_State, nodes: []syntax.Node, proc_type: syntax.Node_ID) -> (results: Body_Results, ok: bool) {
	children, count, children_ok := resolve_children(nodes, proc_type)
	if !children_ok {
		return {}, false
	}
	list: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(nodes, children[i])
		if !child_ok {
			return {}, false
		}
		if child.kind == .Result_List {
			if list != 0 {
				return {}, false
			}
			list = children[i]
		}
	}
	if list == 0 {
		return {count = 0}, true
	}
	items, item_count, items_ok := resolve_children(nodes, list)
	if !items_ok {
		return {}, false
	}
	if item_count == 0 {
		return {count = 0}, true
	}
	if item_count > BODY_RESULT_TYPES {
		return {}, false
	}
	// One shared declaration contributes every name, so
	// `(a, b: int)` counts two results; bare types count one each.
	total := 0
	named := 0
	for i := 0; i < item_count; i += 1 {
		item, item_ok := check_at(nodes, items[i])
		if !item_ok {
			return {}, false
		}
		if item.kind != .Parameter_Declaration {
			total += 1
			continue
		}
		var: Sig_Param
		if !generic_read_param(state, nodes, items[i], &var) {
			return {}, false
		}
		if var.name_count > 0 {
			total += var.name_count
			named += var.name_count
		} else {
			total += 1
		}
	}
	if total > BODY_RESULT_TYPES {
		return {}, false
	}
	return {count = total, all_named = named == total}, true
}

// Collects one node's children in order. Wider shapes fail.
body_child_ids :: proc(nodes: []syntax.Node, id: syntax.Node_ID, out: []syntax.Node_ID) -> int {
	count := 0
	for node, i in nodes {
		if node.parent != id {
			continue
		}
		if count >= len(out) {
			return -1
		}
		out[count] = syntax.Node_ID(i + 1)
		count += 1
	}
	return count
}

// Unwraps one expression side: a list contributes its items, any
// other node counts as a single value.
body_expr_ids :: proc(active: []syntax.Node, id: syntax.Node_ID, out: []syntax.Node_ID) -> int {
	node, node_ok := check_at(active, id)
	if !node_ok {
		return -1
	}
	if node.kind != .Expression_List {
		if len(out) == 0 {
			return -1
		}
		out[0] = id
		return 1
	}
	return body_child_ids(active, id, out)
}

// Resolves one type node for body scope use. Polymorphic shapes
// fail without findings.
// Resolves one signature type for parameters and results. Success
// answers the type; a declared-but-untyped dependency defers the
// walk for retry; a truly absent name reports once and answers
// reported so callers stub the name with type 0 and keep checking
// the body; anything else answers silent without findings.
body_resolve_type :: proc(walker: ^Body_Walker, nodes: []syntax.Node, id: syntax.Node_ID, self: string) -> (type: semantic.Type_ID, ok, reported: bool) {
	state := walker.state
	if resolve_has_poly(nodes, id, 0) {
		return 0, false, false
	}
	// Calling conventions validate against the reference vocabulary
	// before resolution so poisoned types still report at their own
	// token; resolution then proceeds normally.
	if check_pending_map_key(state, walker.scope, nodes, id, self, walker.scratch, 0) {
		walker.deferred = true
		return 0, false, false
	}
	before_type := state.msg_used
	check_type_conventions(state, nodes, id)
	resolved, resolve_error := resolve_type(state.artifact, walker.scope, state.snapshot, nodes, id, walker.state.description, walker.scratch, &walker.state.matrix_dims)
	if resolve_error == .None && resolved.spec == 0 && resolved.pattern != 0 {
		return resolved.pattern, true, false
	}
	if resolve_error == .Undeclared_Name && check_defer_name(state, self, resolved.missing_name) {
		walker.deferred = true
		return 0, false, false
	}
	if resolve_error == .Undeclared_Name && check_select_pending(state, resolved.missing_name) {
		walker.deferred = true
		return 0, false, false
	}
	if resolve_error == .Undeclared_Name {
		// The implicit `context` name never resolves as a type:
		// report its own shape instead of the undeclared one.
		if resolved.missing_name == "context" {
			if !check_report_context(state, resolved.missing_span, true) {
				return 0, false, false
			}
			return 0, false, true
		}
		if !check_proc_report_undeclared(state, walker.scope, resolved.missing_name, resolved.missing_span) {
			return 0, false, false
		}
		walker.reported = true
		return 0, false, true
	}
	if semantic.reported_zero_divisor(state.messages[before_type:state.msg_used]) {return 0, false, true}
	return 0, false, false
}

// Declares procedure parameters and named result names in the
// body scope. Deferred types skip statement checking for retry;
// reported absent types stub untyped names and keep checking;
// anything else still runs.
@(private="package")
body_declare_params :: proc(walker: ^Body_Walker, nodes: []syntax.Node, proc_type: syntax.Node_ID) -> bool {
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(nodes, proc_type, kids[:])
	if count < 0 {
		return false
	}
	list: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return false
		}
		if child.kind == .Parameter_List {
			if list != 0 {
				return false
			}
			list = kids[i]
		}
	}
	if list == 0 {
		return body_declare_results(walker, nodes, proc_type)
	}
	items: [BODY_KIDS]syntax.Node_ID
	item_count := body_child_ids(nodes, list, items[:])
	if item_count < 0 {
		return false
	}
	for i := 0; i < item_count; i += 1 {
		item, item_ok := check_at(nodes, items[i])
		if !item_ok || item.kind != .Parameter_Declaration {
			continue
		}
		if !body_declare_param(walker, nodes, items[i], .Parameter) {
			return false
		}
	}
	return body_declare_results(walker, nodes, proc_type)
}

// Declares one called generic's body scope for one instantiation:
// type variables as type names first (bound to their inferred
// types, uninferred ones keeping the variable), then parameters
// with their substituted patterns in flat slot order. Anything
// outside the recorded shape (name drift, missing slots,
// duplicate names, instantiation drift) fails without findings,
// keeping the unchecked path; named results still declare through
// the ordinary entry, which skips polymorphic shapes silently.
@(private="package")
body_declare_generic :: proc(walker: ^Body_Walker, nodes: []syntax.Node, proc_type: syntax.Node_ID, record: Generic_Sig, inst: Generic_Inst) -> bool {
	state := walker.state
	if len(inst.variables) != len(record.vars) || len(inst.patterns) != len(record.params) {
		return false
	}
	for variable, i in record.vars {
		name, name_error := semantic.poly_name(state.artifact, variable)
		if name_error != .None || len(name) == 0 {
			state.error = .Artifact_Failure
			return false
		}
		if !body_note_name(walker, name) {
			return false
		}
		symbol, symbol_error := semantic.artifact_symbol(state.artifact, name, walker.scope, .Type_Name, inst.variables[i], false, source.Span{})
		if symbol_error != .None || symbol == 0 {
			state.error = .Artifact_Failure
			return false
		}
	}
	info: Sig_Info
	if !generic_read_signature(state, nodes, proc_type, &info) {
		return false
	}
	slot := 0
	for i in 0..<info.param_count {
		if info.params[i].by_ptr && slot < len(inst.patterns) {
			_ = check_by_ptr_type(state, info.params[i], nodes, inst.patterns[slot])
			if state.error != .None { return false }
		}
		if info.params[i].no_capture && slot < len(inst.patterns) {
			_ = check_no_capture_type(state, info.params[i], nodes, inst.patterns[slot])
			if state.error != .None { return false }
		}
		for j in 0..<info.params[i].name_count {
			if slot < 0 || slot >= len(record.params) {
				return false
			}
			if record.params[slot].name != info.params[i].names[j].text {
				return false
			}
			text := info.params[i].names[j].text
			span := info.params[i].names[j].span
			if semantic.pattern_has_poly_var(state.artifact, inst.patterns[slot], 0) {
				if !body_declare_untyped_name(walker, text, span, false) {
					return false
				}
			} else if !body_declare_name(walker, text, span, inst.patterns[slot]) {
				return false
			}
			if !check_mark_unaddressable(state, walker.scope, text, .Parameter) {
				return false
			}
			slot += 1
		}
	}
	if slot != len(record.params) {
		return false
	}
	return body_declare_generic_results(walker, nodes, proc_type)
}

// Declares one body name without a type, so later uses defer
// instead of misreporting. Duplicate names refuse like the typed
// entry; anything else still runs.
// Declares one name without a type. Reported-absent stubs pass
// stub to mark the symbol, so later uses conclude invalid
// instead of deferring; polymorphic and forwarded names stay
// unmarked and keep deferring for retry.
@(private="package")
body_declare_untyped_name :: proc(walker: ^Body_Walker, name: string, span: source.Span, stub: bool) -> bool {
	state := walker.state
	if !body_note_name(walker, name) {
		return false
	}
	symbol, symbol_error := semantic.artifact_symbol(state.artifact, name, walker.scope, .Variable, 0, false, span)
	if symbol_error != .None || symbol == 0 {
		state.error = .Artifact_Failure
		return false
	}
	if stub {
		return check_mark_stubbed(state, symbol)
	}
	return true
}

// Declares one called generic's named results: concrete types
// declare normally while polymorphic ones stay untyped, so
// instantiation-dependent assignments keep silent. Anything
// outside the named-result shape fails without findings, keeping
// the unchecked path.
@(private="package")
body_declare_generic_results :: proc(walker: ^Body_Walker, nodes: []syntax.Node, proc_type: syntax.Node_ID) -> bool {
	state := walker.state
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(nodes, proc_type, kids[:])
	if count < 0 {
		return false
	}
	list: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return false
		}
		if child.kind == .Result_List {
			if list != 0 {
				return true
			}
			list = kids[i]
		}
	}
	if list == 0 {
		return true
	}
	items: [BODY_KIDS]syntax.Node_ID
	item_count := body_child_ids(nodes, list, items[:])
	if item_count < 0 {
		return true
	}
	for i := 0; i < item_count; i += 1 {
		item, item_ok := check_at(nodes, items[i])
		if !item_ok || item.kind != .Parameter_Declaration {
			continue
		}
		var: Sig_Param
		if !generic_read_param(state, nodes, items[i], &var) {
			return false
		}
		if var.name_count == 0 || var.types == 0 {
			continue
		}
		resolved, resolve_ok, resolve_reported := body_resolve_type(walker, nodes, var.types, var.names[0].text if var.name_count > 0 else "")
		if !resolve_ok {
			if !resolve_reported {
				return false
			}
			for j := 0; j < var.name_count; j += 1 {
				if !body_declare_untyped_name(walker, var.names[j].text, var.names[j].span, true) {
					return false
				}
			}
			continue
		}
		if semantic.pattern_has_poly_var(state.artifact, resolved, 0) {
			for j := 0; j < var.name_count; j += 1 {
				if !body_declare_untyped_name(walker, var.names[j].text, var.names[j].span, false) {
					return false
				}
			}
			continue
		}
		if !body_declare_param(walker, nodes, items[i], .None) {
			return false
		}
	}
	return true
}

// Declares one parameter declaration's names in the body scope.
// Deferred types skip statement checking for retry; reported
// absent types stub untyped names so the body still checks;
// anything else still runs. Named results share the helper with
// a None mark because they are addressable locals, while
// procedure parameters mark.
body_declare_param :: proc(walker: ^Body_Walker, nodes: []syntax.Node, id: syntax.Node_ID, mark: Address_Mark) -> bool {
	state := walker.state
	var: Sig_Param
	if !generic_read_param(state, nodes, id, &var) {
		return false
	}
	if var.name_count == 0 || var.types == 0 {
		return true
	}
	// Named results (the None mark) record their explicit names
	// for direct-shadowing detection; parameters never do.
	if mark == .None {
		for j := 0; j < var.name_count; j += 1 {
			if len(var.names[j].text) == 0 || walker.result_name_count >= BODY_RESULT_TYPES {
				break
			}
			walker.result_names[walker.result_name_count] = var.names[j].text
			walker.result_name_count += 1
		}
	}
	dynamic_error_reported := false
	if mark == .Parameter {
		type_node, type_node_ok := check_at(nodes, var.types)
		if type_node_ok && type_node.kind == .Dynamic_Array_Type {
			missing, found := recovery_find_missing(state, nodes, var.types, 0)
			if state.error != .None { return false }
			if found && check_defer_name(state, walker.procedure_name, missing.missing_name) && !recovery_failed_symbol(state, missing.missing_name) {
				walker.deferred = true
				return false
			}
			if found {
				item, item_ok := check_at(nodes, id)
				if item_ok {
					list, list_ok := check_at(nodes, item.parent)
					if list_ok && list.kind == .Parameter_List {
						check_type_conventions(state, nodes, id)
						if var.any_int {
							if !check_any_int_unresolved(state, var, nodes, list.parent, missing) { return false }
						} else if !recovery_report_missing(state, nodes, list.parent, missing) { return false }
						for i in 0..<state.msg_used {
							if state.messages[i].severity == .Error && state.messages[i].primary == missing.missing_span {
								dynamic_error_reported = true
								break
							}
						}
					}
				}
			} else if (var.any_int || var.no_alias || var.no_capture) && !resolve_has_poly(nodes, var.types, 0) {
				check_type_conventions(state, nodes, id)
				span, span_ok := signature_parameter_span(state, var, nodes)
				if span_ok {
					dynamic_error_reported = no_alias_already_reported(state, span) || no_capture_already_reported(state, span)
					for i in 0..<state.msg_used {
						message := state.messages[i]
						if message.code == "SEM017" && message.primary == span && len(message.message) >= 52 && message.message[:52] == "A parameter with '#any_int' must be an integer, got " {
							dynamic_error_reported = true
							break
						}
					}
				}
			}
		}
	}
	type, type_ok, type_reported := body_resolve_type(walker, nodes, var.types, walker.procedure_name)
	if !type_ok && dynamic_error_reported && !walker.deferred { type_reported = true; walker.reported = true }
	if !type_ok {
		if !type_reported {
			return false
		}
		// A reported-but-absent type stubs each name untyped (never
		// through the typed declarer, which cannot assign type 0)
		// so the body still checks around the finding.
		for j := 0; j < var.name_count; j += 1 {
			if body_already_noted(walker, var.names[j].text) {
				continue
			}
			if !body_declare_untyped_name(walker, var.names[j].text, var.names[j].span, true) {
				return false
			}
			if !check_mark_unaddressable(state, walker.scope, var.names[j].text, mark) {
				return false
			}
		}
		return true
	}
	for j := 0; j < var.name_count; j += 1 {
		// The signature scope already holds every parameter name,
		// so a repeat here would duplicate its redeclaration
		// finding; the first binding still resolves body uses.
		if body_already_noted(walker, var.names[j].text) {
			continue
		}
		if !body_declare_name(walker, var.names[j].text, var.names[j].span, type) {
			return false
		}
		if !check_mark_unaddressable(state, walker.scope, var.names[j].text, mark) {
			return false
		}
	}
	return true
}

// Resolves the result types for return checking. Deferred result
// types keep return values unchecked; reported absent types stub
// to type 0 with the `invalid type` spelling so values report
// against the stub.
body_resolve_results :: proc(walker: ^Body_Walker, nodes: []syntax.Node, proc_type: syntax.Node_ID) {
	state := walker.state
	if walker.results.count < 1 || walker.results.count > BODY_RESULT_TYPES {
		return
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(nodes, proc_type, kids[:])
	if count < 0 {
		return
	}
	list: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return
		}
		if child.kind == .Result_List {
			if list != 0 {
				return
			}
			list = kids[i]
		}
	}
	if list == 0 {
		return
	}
	items: [BODY_KIDS]syntax.Node_ID
	item_count := body_child_ids(nodes, list, items[:])
	if item_count < 0 {
		return
	}
	// One shared declaration fills one slot per name with the same
	// type and spelling, so `(a, b: int)` answers two ints.
	slot := 0
	for i := 0; i < item_count; i += 1 {
		item, item_ok := check_at(nodes, items[i])
		if !item_ok {
			return
		}
		repeats := 1
		type_node := items[i]
		if item.kind == .Parameter_Declaration {
			var: Sig_Param
			if !generic_read_param(state, nodes, items[i], &var) {
				return
			}
			if var.types == 0 {
				return
			}
			type_node = var.types
			if var.name_count > 0 {
				repeats = var.name_count
			}
		}
		resolved, resolve_ok, resolve_reported := body_resolve_type(walker, nodes, type_node, "")
		if !resolve_ok {
			if !resolve_reported {
				return
			}
			for k := 0; k < repeats; k += 1 {
				if slot >= BODY_RESULT_TYPES {
					return
				}
				walker.results.types[slot] = 0
				walker.results.spellings[slot] = "invalid type"
				slot += 1
			}
			if walker.results.count == 1 {
				walker.results.result_type = 0
				walker.results.result_spelling = "invalid type"
			}
			continue
		}
		type_node_ref, type_ok := check_at(nodes, type_node)
		if !type_ok {
			return
		}
		type_spelling, spelling_ok := check_node_text(state, type_node_ref)
		if !spelling_ok {
			return
		}
		if walker.results.count == 1 {
			walker.results.result_type = resolved
			walker.results.result_spelling = type_spelling
		}
		for k := 0; k < repeats; k += 1 {
			if slot >= BODY_RESULT_TYPES {
				return
			}
			walker.results.types[slot] = resolved
			walker.results.spellings[slot] = type_spelling
			slot += 1
		}
	}
	walker.results.type_count = slot
}

// Declares named result names in the body scope so bodies can
// assign them. Anything outside named result declarations leaves
// statement checking unchanged.
body_declare_results :: proc(walker: ^Body_Walker, nodes: []syntax.Node, proc_type: syntax.Node_ID) -> bool {
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(nodes, proc_type, kids[:])
	if count < 0 {
		return false
	}
	list: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return false
		}
		if child.kind == .Result_List {
			if list != 0 {
				return true
			}
			list = kids[i]
		}
	}
	if list == 0 {
		return true
	}
	items: [BODY_KIDS]syntax.Node_ID
	item_count := body_child_ids(nodes, list, items[:])
	if item_count < 0 {
		return true
	}
	for i := 0; i < item_count; i += 1 {
		item, item_ok := check_at(nodes, items[i])
		if !item_ok || item.kind != .Parameter_Declaration {
			continue
		}
		if !body_declare_param(walker, nodes, items[i], .None) {
			return false
		}
	}
	return true
}

// Walks body statements in order, checking each and filling
// completion kinds. Conditionals check their conditions and walk
// their branches; anything outside plain declarations,
// assignments, expressions, defers, returns, and if/when
// statements aborts the walk so deeper control flow never
// misreports; completion runs only on a completed walk.
@(private="package")
body_walk_statements :: proc(walker: ^Body_Walker, active: []syntax.Node, root: syntax.Node_ID, stmts: []semantic.Body_Stmt, params_ok: bool) -> bool {
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, root, kids[:])
	if count < 0 {
		return false
	}
	written := 0
	for i := 0; i < count; i += 1 {
		if active[int(kids[i]) - 1].kind == .Empty_Statement {continue}
		if written >= len(stmts) || !body_walk_single(walker, active, kids[i], &stmts[written], params_ok, false) {
			return false
		}
		written += 1
	}
	return written == len(stmts)
}

// Checks one body statement in order, filling its completion kind.
// Anything outside the checked shapes fails so the caller keeps
// the unchecked path. is_last marks the final statement directly
// in a switch case body for fallthrough placement.
body_walk_single :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt, params_ok: bool, is_last: bool) -> bool {
	node, node_ok := check_at(active, id)
	if !node_ok {
		return false
	}
	if walker.dead || walker.diverged {
		if walker.diverged {
			walker.diverged = false
			walker.dead = true
			body_report_unreachable(walker)
			if walker.state.error != .None {
				return false
			}
		}
		if params_ok {
			check_unreachable_assert_literal(walker, active, id)
			if walker.state.error != .None {return false}
		}
		stmt^ = semantic.Body_Stmt{kind = .Plain}
		return true
	}
	kind: semantic.Body_Kind = .Plain
	#partial switch node.kind {
	case .Local_Declaration:
		if params_ok {
			body_check_local(walker, active, id)
			if walker.state.error == .None && !walker.deferred {
				body_record_attr_flags(walker, active, id)
			}
		}
	case .Attributed_Declaration:
		// Attribute wrappers reach the attached statement
		// through checking layers: the outer wrapper validates
		// against the ultimate local declaration, then the
		// inner statement walks normally (checking wrappers
		// keep their policy, nested wrappers their own
		// validation). Flags record after the walk.
		if !params_ok {
			return false
		}
		inner, wrapper := body_unwrap_attr(active, id)
		if ultimate, ultimate_ok := body_ultimate_local(active, inner); ultimate_ok {
			if names, _, _, _, _, split_ok := body_classify_local(walker.state, active, ultimate); split_ok && names != 0 {
				if !body_check_attr_local(walker, active, wrapper, ultimate, names) {
					if walker.state.error != .None {
						return false
					}
					stmt^ = semantic.Body_Stmt{kind = .Plain}
					return true
				}
			}
		}
		if !body_walk_single(walker, active, inner, stmt, params_ok, is_last) {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		if !walker.deferred {
			body_record_attr_flags(walker, active, id)
			if walker.state.error != .None {
				return false
			}
		}
		return true
	case .Assignment_Statement:
		if params_ok {
			body_check_assign(walker, active, id)
		}
	case .Expression_Statement:
		if params_ok {
			if body_check_expr(walker, active, id) {
				kind = .Diverge
				body_note_diverge_call(walker, node.span)
			}
		}
	case .Defer_Statement:
		if params_ok {
			body_check_defer(walker, active, id)
		}
	case .If_Statement:
		if params_ok {
			body_check_if(walker, active, id, stmt)
		} else {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		return true
	case .When_Statement:
		if params_ok {
			body_check_when(walker, active, id, stmt)
		} else {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		return true
	case .Foreign_Block_Declaration:
		if params_ok {
			check_body_foreign(walker, active, id)
		} else {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		return true
	case .Checking_Statement:
		// A checking-policy wrapper walks its attached statement
		// under the wrapper's effective policy instead of ending
		// the walk: bounds wrappers set the check state's bound
		// policy around the walk, so nesting resolves
		// innermost-first and following statements keep theirs.
		if params_ok {
			if !body_check_checking(walker, active, id, stmt, params_ok) {
				return false
			}
		} else {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		return true
	case .Block_Statement:
		// A bare block walks in a child scope like a labeled
		// block, so its declarations stay inside. Skipping it
		// would silence whole bodies, matching nothing.
		if params_ok {
			_, block_ok := body_walk_branch(walker, active, id, false)
			if !block_ok {
				return false
			}
		} else {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		return true
	case .Labeled_Statement:
		if params_ok {
			body_check_labeled(walker, active, id, stmt)
		} else {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		return true
	case .For_Statement, .Range_For_Statement:
		if params_ok {
			body_check_for(walker, active, id, stmt)
		} else {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		return true
	case .Unroll_For_Statement:
		if params_ok {
			body_check_unroll(walker, active, id, stmt)
		} else {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		return true
	case .Switch_Statement:
		if params_ok {
			body_check_switch(walker, active, id, stmt, false)
		} else {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		return true
	case .Branch_Statement:
		if params_ok {
			body_check_branch(walker, active, id, is_last)
		} else {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		return true
	case .Type_Switch_Statement:
		if params_ok {
			body_check_type_switch(walker, active, id, stmt, false)
		} else {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		return true
	case .Control_Directive_Statement:
		if !params_ok {
			return false
		}
		if !body_check_directive(walker, active, id, stmt) {
			return false
		}
		if walker.state.error != .None {
			return false
		}
		return true
	case .Return_Statement:
		if walker.defers > 0 {
			body_check_defer_return(walker, node.span)
			if walker.state.error != .None {
				return false
			}
			stmt^ = semantic.Body_Stmt{kind = .Plain}
			return true
		}
		if params_ok {
			body_check_return(walker, active, id)
		}
		if body_return_completes(walker, active, id) {
			kind = .Return
			body_note_diverged(walker, node.span, .Invalid)
		} else if walker.results.count == 0 {
			body_note_diverged(walker, node.span, .Invalid)
		} else if walker.results.all_named {
			// A bare return fills named results: it completes
			// and diverges like a valued one. Bare returns
			// against unnamed results keep the arity path,
			// which concludes without completion.
			kind = .Return
			body_note_diverged(walker, node.span, .Invalid)
		}
	case .Empty_Statement:
	case:
		return false
	}
	stmt^ = semantic.Body_Stmt{kind = kind}
	if walker.state.error != .None {
		return false
	}
	return true
}

// Notes one diverged path: any later statement in the walk is
// unreachable. The caller already excluded bare returns with
// unnamed results, which never diverge. Fallthrough never
// diverges; only returns, breaks, and continues arrive.
body_note_diverged :: proc(walker: ^Body_Walker, span: source.Span, kind: semantic.Branch_Kind) {
	if kind == .Fallthrough {
		return
	}
	walker.diverged = true
	walker.diverger = span
	walker.diverge_branch = kind
}

// Notes one diverged path through a clean `panic` or
// `unreachable` statement: later statements report the
// diverging-call shape instead of the return shape, and the
// statement completes like a return. Calls inside defers never
// arrive here, so deferred divergence stays silent.
body_note_diverge_call :: proc(walker: ^Body_Walker, span: source.Span) {
	walker.diverged = true
	walker.diverger = span
	walker.diverge_branch = .Invalid
	walker.diverge_call = true
}

// Reports statements after the diverged return or branch. Earlier
// findings never suppress it.
body_report_unreachable :: proc(walker: ^Body_Walker) {
	state := walker.state
	if walker.diverge_call {
		found, unreachable_error := semantic.check_diverging_call(walker.diverger, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, unreachable_error) {
			return
		}
		if !check_drain(state, found) {
			return
		}
		return
	}
	if walker.diverge_branch == .Break || walker.diverge_branch == .Continue {
		found, unreachable_error := semantic.check_unreachable_branch(walker.diverge_branch, walker.diverger, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, unreachable_error) {
			return
		}
		if !check_drain(state, found) {
			return
		}
		return
	}
	found, unreachable_error := semantic.check_unreachable_return(walker.diverger, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, unreachable_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
}

// Reports whether a return statement carries values. Bare returns
// never complete a valued path on their own.
body_return_completes :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) -> bool {
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return false
	}
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return false
		}
		if child.kind == .Operator {
			continue
		}
		return true
	}
	return false
}

// Folds one evaluated value into the walk flags: failures skip the
// statement, deferred values retry the procedure, poisoned values
// conclude it without follow-ons.
body_fold_value :: proc(walker: ^Body_Walker, value: Check_Value) -> bool {
	if !value.ok {
		walker.incomplete = true
		return false
	}
	if value.deferred {
		walker.deferred = true
		return false
	}
	if value.poisoned {
		walker.reported = true
		return false
	}
	return true
}

@(private="package")
body_record_completion :: proc(walker: ^Body_Walker, before: int, complete: bool) {
	state := walker.state
	if complete || state.error != .None || walker.deferred {return}
	for message in state.messages[before:state.msg_used] {
		if message.severity == .Error {return}
	}
	walker.incomplete = true
}

// Marks the walk reported when a checker batch carries errors.
body_fold_report :: proc(walker: ^Body_Walker, diagnostics: int, error: semantic.Error) -> bool {
	if error == .Exhausted {
		walker.state.error = .Capacity
		return false
	}
	if error != .None {
		walker.reported = true
		return true
	}
	if check_error_reported(walker.state, diagnostics) {
		walker.reported = true
	}
	return true
}

// Splits one local declaration into its name list, type, values,
// and value operator, answering whether it declares constants.
// Anything outside the declaration shape answers unhappy without
// findings; both statement checking and constant pre-recording
// share this split so they classify identically.
body_classify_local :: proc(state: ^Check_State, active: []syntax.Node, id: syntax.Node_ID) -> (names, type_node, values, value_op: syntax.Node_ID, is_const, ok: bool) {
	_, node_ok := check_at(active, id)
	if !node_ok {
		return 0, 0, 0, 0, false, false
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return 0, 0, 0, 0, false, false
	}
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return 0, 0, 0, 0, false, false
		}
		#partial switch child.kind {
		case .Operator:
			text, text_ok := check_node_text(state, child)
			if !text_ok || (text != ":" && text != "=" && text != ":=" && text != "::") {
				return 0, 0, 0, 0, false, false
			}
			if text != ":" {
				if value_op != 0 {
					return 0, 0, 0, 0, false, false
				}
				value_op = kids[i]
			}
		case .Name_List:
			if names != 0 {
				return 0, 0, 0, 0, false, false
			}
			names = kids[i]
		case .Expression_List:
			if values != 0 {
				return 0, 0, 0, 0, false, false
			}
			values = kids[i]
		case:
			if type_node != 0 {
				return 0, 0, 0, 0, false, false
			}
			type_node = kids[i]
		}
	}
	if names == 0 {
		return 0, 0, 0, 0, false, false
	}
	if values == 0 && value_op != 0 {
		return 0, 0, 0, 0, false, false
	}
	// `:=` lexes as separate `:` and `=` operators and `::` as two
	// colons, so a missing type with `=` still infers; a doubled
	// colon freezes constants.
	colon_count := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return 0, 0, 0, 0, false, false
		}
		if child.kind == .Operator {
			if text, text_ok := check_node_text(state, child); text_ok && text == ":" {
				colon_count += 1
			}
		}
	}
	if value_op != 0 {
		op, op_ok := check_at(active, value_op)
		if !op_ok {
			return 0, 0, 0, 0, false, false
		}
		op_text, text_ok := check_node_text(state, op)
		if !text_ok {
			return 0, 0, 0, 0, false, false
		}
		is_const = op_text == "::" || colon_count >= 2
		if type_node != 0 && op_text != "=" && !is_const {
			return 0, 0, 0, 0, false, false
		}
		if type_node != 0 && values != 0 && is_const {
			return 0, 0, 0, 0, false, false
		}
	} else if colon_count >= 2 {
		is_const = true
	}
	return names, type_node, values, value_op, is_const, true
}

// Pre-records one body's direct `::` names as untyped constants
// before any statement checks, so earlier uses bind the declared
// name and defer instead of misreporting. Only constants hoist:
// `:=` names stay unrecorded and keep use-before-declaration
// behavior. Names this scope already owns (parameters, an earlier
// constant of a retry) keep their symbol; anything else records.
// Direct unannotated single-name boolean literals also record their
// value when no visible or written name can shadow the literal, so
// earlier uses resolve without changing the stub's type. Canonical
// decimal integer literals of at most 18 digits record the same way.
// Malformed declarations stay for statement checking to skip.
body_hoist_consts :: proc(walker: ^Body_Walker, active: []syntax.Node, root: syntax.Node_ID) {
	state := walker.state
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, root, kids[:])
	if count < 0 {
		return
	}
	for i := 0; i < count; i += 1 {
		stmt, stmt_ok := check_at(active, kids[i])
		if !stmt_ok {
			continue
		}
		target := kids[i]
		if stmt.kind == .Attributed_Declaration {
			unwrapped, _ := body_unwrap_attr(active, kids[i])
			target = unwrapped
			stmt, stmt_ok = check_at(active, target)
			if !stmt_ok || stmt.kind != .Local_Declaration {
				continue
			}
		} else if stmt.kind != .Local_Declaration {
			continue
		}
		names, type_node, values, _, is_const, split_ok := body_classify_local(state, active, target)
		if !split_ok || !is_const || names == 0 {
			continue
		}
		name_kids: [BODY_KIDS]syntax.Node_ID
		name_count := body_child_ids(active, names, name_kids[:])
		if name_count <= 0 {
			continue
		}
		for j := 0; j < name_count; j += 1 {
			name_node, name_ok := check_at(active, name_kids[j])
			if !name_ok || name_node.kind != .Name {
				break
			}
			name_text, text_ok := check_node_text(state, name_node)
			if !text_ok || len(name_text) == 0 || name_text == "_" {
				break
			}
			if found, lookup_error := semantic.lookup_name(state.artifact, walker.scope, name_text); lookup_error == .None && found != 0 {
				if own, scope_error := semantic.symbol_scope(state.artifact, found); scope_error == .None && own == walker.scope {
					continue
				}
			}
			// Rejected result shadows never hoist: earlier uses
			// keep binding the result instead of a stub.
			if body_result_shadowed(walker, name_text, name_node.span, false) {
				if state.error != .None {
					return
				}
				continue
			}
			if !body_note_name(walker, name_text) {
				return
			}
			symbol, symbol_error := semantic.artifact_symbol(state.artifact, name_text, walker.scope, .Constant, 0, false, name_node.span)
			if symbol_error != .None || symbol == 0 {
				state.error = .Artifact_Failure
				return
			}
			if target == kids[i] && name_count == 1 && type_node == 0 && values != 0 {
				value_kids: [BODY_KIDS]syntax.Node_ID
				if body_expr_ids(active, values, value_kids[:]) == 1 {
					value, value_ok := check_at(active, value_kids[0])
					if value_ok && value.kind == .Identifier_Expression {
						word, word_ok := check_node_text(state, value)
						if word_ok && (word == "true" || word == "false") && body_boolean_unshadowed(walker, active, word) {
							constant, constant_error := semantic.artifact_constant_boolean(state.artifact, 0, word)
							if constant_error != .None || constant == 0 {
								state.error = .Artifact_Failure
								return
							}
							check_record_const(state, symbol, 0, constant)
							if state.error != .None {return}
						}
						if state.error != .None {return}
					} else if value_ok && value.kind == .Literal_Expression && int(value.tokens.start) < len(state.tokens) && state.tokens[int(value.tokens.start)].kind == .Integer {
						word, word_ok := check_node_text(state, value)
						decimal := word_ok && len(word) > 0 && len(word) <= 18
						if decimal && len(word) > 1 && word[0] == '0' {decimal = false}
						if decimal {
							for k in 0..<len(word) {
								if word[k] < '0' || word[k] > '9' {decimal = false; break}
							}
						}
						if decimal {
							constant, constant_error := semantic.artifact_constant_integer(state.artifact, 0, word)
							if constant_error != .None || constant == 0 {
								state.error = .Artifact_Failure
								return
							}
							check_record_const(state, symbol, 0, constant)
							if state.error != .None {return}
						}
					}
				}
			}
		}
	}
	// Resolve procedure literals and direct aliases after all constant names are hoisted.
	// Each pass can add at least one symbol, so the body-size bound suffices.
	for _ in 0..<count {
		progress := false
		for i in 0..<count {
			stmt, stmt_ok := check_at(active, kids[i])
			if !stmt_ok {continue}
			target := kids[i]
			if stmt.kind == .Attributed_Declaration {
				target, _ = body_unwrap_attr(active, target)
				stmt, stmt_ok = check_at(active, target)
			}
			if !stmt_ok || stmt.kind != .Local_Declaration {continue}
			names, type_node, values, _, is_const, split_ok := body_classify_local(state, active, target)
			if !split_ok || !is_const || type_node != 0 || values == 0 {continue}
			name_kids, value_kids: [BODY_KIDS]syntax.Node_ID
			if body_child_ids(active, names, name_kids[:]) != 1 || body_expr_ids(active, values, value_kids[:]) != 1 {continue}
			name_node, name_ok := check_at(active, name_kids[0])
			if !name_ok || name_node.kind != .Name {continue}
			name, text_ok := check_node_text(state, name_node)
			if !text_ok || name == "" || name == "_" {continue}
			symbol, reuse_ok := body_reuse_symbol(walker, name, name_node.span)
			if !reuse_ok || check_foreign_library_alias(state, symbol) {continue}
			kind, kind_error := semantic.symbol_kind(state.artifact, symbol)
			if kind_error != .None {state.error = .Artifact_Failure; return}
			if kind != .Constant {continue}
			value_id := value_kids[0]
			if target == kids[i] {
				unwrapped := body_unwrap_value(active, value_id)
				if _, _, bodyless, _ := body_proc_parts(state, active, unwrapped); bodyless {value_id = unwrapped}
			}
			value, value_ok := check_at(active, value_id)
			if value_ok && value.kind == .Procedure_Expression {
				proc_type := body_literal_proc_type(walker, active, value_id, name, target == kids[i])
				if state.error != .None {return}
				if proc_type != 0 {
					if semantic.artifact_assign_symbol_kind(state.artifact, symbol, .Procedure) != .None || semantic.artifact_assign_symbol_type(state.artifact, symbol, proc_type) != .None {
						state.error = .Artifact_Failure
						return
					}
					progress = true
				}
			} else if state.select.lib_count > 0 && check_foreign_library_alias_target(state, walker.scope, active, value_kids[0], true) {
				if !check_record_foreign_library_alias(state, symbol) {return}
				progress = true
			} else if target, target_ok := body_proc_alias_target(walker, active, value_kids[0]); target_ok {
				proc_type, type_error := semantic.symbol_type(state.artifact, target)
				if type_error != .None {state.error = .Artifact_Failure; return}
				if proc_type != 0 {
					if semantic.artifact_assign_symbol_kind(state.artifact, symbol, .Procedure) != .None || semantic.artifact_assign_symbol_type(state.artifact, symbol, proc_type) != .None {
						state.error = .Artifact_Failure
						return
					}
					progress = true
				}
			}
			if state.error != .None {return}
		}
		if !progress {break}
	}
}

// A local constant can depend on a pending file library alias. Follow only
// direct constant-name edges; cycles and other values keep the ordinary path.
@(private="package", require_results)
body_pending_file_constant :: proc(walker: ^Body_Walker, nodes: []syntax.Node, root: syntax.Node_ID) -> bool {
	state := walker.state
	node, ok := check_at(nodes, body_unwrap_value(nodes, root))
	if !ok || node.kind != .Identifier_Expression {return false}
	name, name_ok := check_node_text(state, node)
	if !name_ok {return false}
	symbol, err := semantic.lookup_name(state.artifact, walker.scope, name)
	if err != .None || symbol == 0 {return false}
	owner, owner_error := semantic.symbol_scope(state.artifact, symbol)
	kind, kind_error := semantic.symbol_kind(state.artifact, symbol)
	if owner_error != .None || kind_error != .None {state.error = .Artifact_Failure; return false}
	file_scope := check_file_scope(state, walker.scope)
	if owner != file_scope || kind != .Constant {return false}
	if len(nodes) > 0 && len(state.nodes) > 0 && &nodes[0] == &state.nodes[0] {return false}
	saved_active := state.active
	defer state.active = saved_active
	for _ in 0..<len(state.decls) {
		index := -1
		for recorded, i in state.symbols {if recorded == symbol {index = i; break}}
		if index < 0 || index >= len(state.done) || state.done[index] {return false}
		decl := state.decls[index]
		if decl.form != .Constant || decl.has_type || decl.attr_wrapper != 0 || !decl.has_value {return false}
		value, parsed := check_clean_parse(state, decl.value_range)
		if !parsed {return false}
		value_node, value_ok := check_at(state.active, body_unwrap_value(state.active, value))
		if !value_ok || value_node.kind != .Identifier_Expression {return false}
		value_name, value_name_ok := check_node_text(state, value_node)
		if !value_name_ok {return false}
		target, target_error := semantic.lookup_name(state.artifact, file_scope, value_name)
		if target_error != .None && target_error != .Unresolved {state.error = .Artifact_Failure; return false}
		if check_foreign_library_binding(state, file_scope, value_name, target) {return true}
		if state.error != .None || target == 0 {return false}
		symbol = target
	}
	return false
}

// Resolves a procedure name under the local constant lookup rules.
@(private="package", require_results)
body_proc_alias_target :: proc(walker: ^Body_Walker, active: []syntax.Node, root: syntax.Node_ID) -> (semantic.Symbol_ID, bool) {
	state := walker.state
	saved_active, saved_scope := state.active, state.scope
	state.active, state.scope = active, walker.scope
	target, ok := check_proc_symbol(state, body_unwrap_value(active, root), true)
	state.active, state.scope = saved_active, saved_scope
	return target, ok
}

@(private="package", require_results)
body_boolean_unshadowed :: proc(walker: ^Body_Walker, active: []syntax.Node, word: string) -> bool {
	state := walker.state
	if check_select_pending(state, word) {return false}
	found, lookup_error := semantic.lookup_name(state.artifact, walker.scope, word)
	if lookup_error != .None && lookup_error != .Unresolved {
		state.error = .Artifact_Failure
		return false
	}
	if found != 0 {return false}
	for node in active {
		if node.kind != .Name {continue}
		name, name_ok := check_node_text(state, node)
		if !name_ok || name == word {return false}
	}
	return true
}

@(private="package", require_results)
body_forward_constant_use :: proc(state: ^Check_State, symbol: semantic.Symbol_ID, name: string, use: source.Span) -> bool {
	walker := state.or_walker
	if walker == nil || walker.body_root == 0 {return false}
	scope, scope_error := semantic.symbol_scope(state.artifact, symbol)
	if scope_error != .None {state.error = .Artifact_Failure; return false}
	if scope != walker.body_scope {return false}
	nodes := walker.active
	names := 0
	for node in nodes {
		if node.kind != .Name {continue}
		word, ok := check_node_text(state, node)
		if !ok {return false}
		if word == name {names += 1}
	}
	if names != 1 {return false}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(nodes, walker.body_root, kids[:])
	if count < 0 {return false}
	for i in 0..<count {
		node, ok := check_at(nodes, kids[i])
		if !ok || node.kind != .Local_Declaration {continue}
		decl_names, _, _, _, is_const, split_ok := body_classify_local(state, nodes, kids[i])
		if !split_ok || !is_const {continue}
		name_kids: [BODY_KIDS]syntax.Node_ID
		if body_child_ids(nodes, decl_names, name_kids[:]) != 1 {continue}
		decl, decl_ok := check_at(nodes, name_kids[0])
		if !decl_ok {return false}
		word, word_ok := check_node_text(state, decl)
		if word_ok && word == name && decl.span.file == use.file && decl.span.start > use.start {return true}
	}
	return false
}

// Answers whether one body-level declaration directly shadows a
// named result. Only the direct procedure body scope counts:
// signature declarations run above it while nested blocks,
// branches, and loops run beneath it, so those keep declaring
// normally. With report set, a hit reports SEM030 at the name
// point with the result's declaration as the label; constant
// pre-recording detects quietly so the statement itself still
// reports exactly once. A hit leaves the original result binding
// in place, so later uses keep seeing it; the caller skips
// recording the name. Anything else answers false, and emission
// failures latch the state error with a true answer so callers
// still skip the declaration.
@(private="package")
body_result_shadowed :: proc(walker: ^Body_Walker, name: string, span: source.Span, report: bool) -> bool {
	state := walker.state
	if walker.body_scope == 0 || walker.scope != walker.body_scope {
		return false
	}
	if len(name) == 0 || name == "_" {
		return false
	}
	known := false
	for i := 0; i < walker.result_name_count; i += 1 {
		if walker.result_names[i] == name {
			known = true
			break
		}
	}
	if !known {
		return false
	}
	found, lookup_error := semantic.lookup_name(state.artifact, walker.scope, name)
	if lookup_error != .None || found == 0 {
		return false
	}
	own, scope_error := semantic.symbol_scope(state.artifact, found)
	if scope_error != .None || own != walker.sig_scope {
		return false
	}
	if !report {
		return true
	}
	point := source.Span{span.file, span.start, span.start}
	shadow_diagnostics, shadow_error := semantic.check_result_shadow(state.artifact, found, name, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if shadow_error == .Exhausted {
		state.error = .Capacity
		return true
	}
	if shadow_error != .None {
		state.error = .Artifact_Failure
		return true
	}
	if !check_drain(state, shadow_diagnostics) {
		return true
	}
	if shadow_diagnostics > 0 {
		walker.reported = true
	}
	return true
}

// Reuses a same-scope stub only for the declaration that created it.
// Typed stubs are eligible only when the caller establishes the declaration identity.
// Other declarations retain their own symbols for
// duplicate validation; outer scopes never match.
body_reuse_symbol :: proc(walker: ^Body_Walker, name: string, span: source.Span, allow_typed := false) -> (semantic.Symbol_ID, bool) {
	state := walker.state
	if len(name) == 0 || name == "_" {
		return 0, false
	}
	found, lookup_error := semantic.lookup_name(state.artifact, walker.scope, name)
	if lookup_error != .None || found == 0 {
		return 0, false
	}
	own, scope_error := semantic.symbol_scope(state.artifact, found)
	if scope_error != .None || own != walker.scope {
		return 0, false
	}
	recorded_span, span_error := semantic.symbol_span(state.artifact, found)
	if span_error != .None {state.error = .Artifact_Failure; return 0, false}
	if recorded_span != span {return 0, false}
	symbol_type, type_error := semantic.symbol_type(state.artifact, found)
	if type_error != .None || (symbol_type != 0 && !allow_typed) {
		return 0, false
	}
	return found, true
}

// Retrieves a procedure type already assigned to this declaration's symbol.
@(private="package")
body_stored_proc_type :: proc(walker: ^Body_Walker, name: string, span: source.Span) -> semantic.Type_ID {
	state := walker.state
	symbol, reused := body_reuse_symbol(walker, name, span, true)
	if !reused {return 0}
	kind, kind_error := semantic.symbol_kind(state.artifact, symbol)
	if kind_error != .None {state.error = .Artifact_Failure; return 0}
	if kind != .Procedure {return 0}
	type, type_error := semantic.symbol_type(state.artifact, symbol)
	if type_error != .None {state.error = .Artifact_Failure; return 0}
	return type
}

// Answers one declaration entry's invalid-type rendering: a type
// name used as a variable initializer reports the assign-a-type
// shape at the declaration; constants alias through the earlier
// type path and keep none.
@(private="package", require_results)
declare_invalid_text :: proc(is_const: bool, entry: Expanded_Entry) -> string {
	if !is_const && entry.is_type && len(entry.invalid_text) == 0 {
		return entry.spelling
	}
	return entry.invalid_text
}

// Checks one local declaration: resolves the type, evaluates the
// values, converts, and declares each name. Unresolvable shapes
// declare untyped names so later uses defer instead of misreporting.
body_check_local :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	inner, wrapper := body_unwrap_attr(active, id)
	node, node_ok := check_at(active, inner)
	if !node_ok {
		return
	}
	names, type_node, values, value_op, is_const, split_ok := body_classify_local(state, active, inner)
	if !split_ok {
		return
	}
	_ = value_op
	// Attribute policy runs before declaration so entry findings
	// locate the wrapper and decl findings the name. Deferred
	// values retry the whole statement later.
	if wrapper != 0 {
		if !body_check_attr_local(walker, active, wrapper, inner, names) {
			return
		}
		if walker.deferred || state.error != .None {
			return
		}
	}
	name_kids: [BODY_KIDS]syntax.Node_ID
	name_count := body_child_ids(active, names, name_kids[:])
	if name_count <= 0 {
		return
	}
	for i := 0; i < name_count; i += 1 {
		name_node, name_ok := check_at(active, name_kids[i])
		if !name_ok {return}
		if name_node.kind != .Name {
			spelling, text_ok := check_node_text(state, name_node)
			if !text_ok {return}
			if rendered, rendered_ok := default_expression_spelling(state, active, name_kids[i], walker.scratch); rendered_ok {spelling = rendered}
			prefix := "A variable declaration must be an identifier, got '"
			if len(spelling) > max(int) - len(prefix) - 1 {state.error = .Capacity; return}
			buffer := make([]u8, len(prefix) + len(spelling) + 1, state.allocator)
			if buffer == nil {state.error = .Capacity; return}
			at := copy(buffer, prefix)
			at += copy(buffer[at:], spelling)
			at += copy(buffer[at:], "'")
			reported := check_report(state, name_node.span, "SEM025", string(buffer[:at]))
			delete(buffer, state.allocator)
			if !reported {return}
			walker.reported = true
			continue
		}
		name_text, text_ok := check_node_text(state, name_node)
		if !text_ok || len(name_text) == 0 || name_text == "_" {
			return
		}
	}
	if is_const && type_node == 0 && name_count == 1 && values != 0 && wrapper == 0 {
		parent, parent_ok := check_at(active, node.parent)
		if parent_ok && parent.kind != .Attributed_Declaration {
			probe: [BODY_KIDS]syntax.Node_ID
			if body_expr_ids(active, values, probe[:]) == 1 {
				proc_type, _, bodyless, _ := body_proc_parts(state, active, body_unwrap_value(active, probe[0]))
				if bodyless {
					name_node, name_ok := check_at(active, name_kids[0])
					if !name_ok {return}
					before_policy := state.msg_used
					if !check_bodyless_constant(state, active, proc_type, name_node.span) {return}
					walker.reported = true
					if state.msg_used == before_policy {return}
					if !resolve_has_poly(active, proc_type, 0) && state.messages[state.msg_used - 1].code == TAG_SEM {
						name, text_ok := check_node_text(state, name_node)
						if !text_ok {return}
						made := body_stored_proc_type(walker, name, name_node.span)
						if state.error != .None {return}
						made_ok := made != 0
						if !made_ok {made, made_ok = check_proc_type(state, name, walker.scope, active, proc_type, "", walker.scratch)}
						if state.error != .None {return}
						if made_ok && made != 0 {
							body_declare_untyped(walker, active, name_kids[:name_count], made, true, true)
							if symbol, reused := body_reuse_symbol(walker, name, name_node.span, true); reused {
								if semantic.artifact_assign_symbol_kind(state.artifact, symbol, .Procedure) != .None {state.error = .Artifact_Failure; return}
							}
						}
					}
					complete = true
					return
				}
			}
		}
	}
	// A lone procedure literal carries its own type row: callers
	// check against it once declared. Annotated declarations keep
	// their annotation; anything else stays untyped as before.
	proc_made: semantic.Type_ID
	if type_node == 0 && values != 0 {
		probe_kids: [BODY_KIDS]syntax.Node_ID
		if body_expr_ids(active, values, probe_kids[:]) == 1 {
			if proc_node, proc_ok := check_at(active, probe_kids[0]); proc_ok && proc_node.kind == .Procedure_Expression {
				if first_node, first_found := check_at(active, name_kids[0]); first_found {
					if first_text, text_found := check_node_text(state, first_node); text_found {
						if is_const && name_count == 1 {
							proc_made = body_stored_proc_type(walker, first_text, first_node.span)
							if state.error != .None {return}
						}
						if proc_made == 0 {proc_made = body_literal_proc_type(walker, active, probe_kids[0], first_text)}
						if state.error != .None {
							return
						}
					}
				}
			}
		}
	}
	declared: semantic.Type_ID
	declared_spelling := ""
	if type_node != 0 {
		declared, declared_spelling = body_local_type(walker, active, type_node, name_kids[0], name_count)
		// Only the current statement's own deferral or a tool
		// failure skips its value: a previous statement's finding
		// must not suppress this one's, so the reference's
		// cascading diagnostics all surface. Reported types still
		// land below through the zero-declaration path.
		if walker.deferred || state.error != .None {
			body_declare_untyped(walker, active, name_kids[:name_count], declared, is_const)
			return
		}
		if declared == 0 {
			// A missing type still evaluates its values for
			// follow-on findings: the reference reports those too.
			// Deferred values retry the pass; anything else
			// declares untyped around the findings.
			if values != 0 && state.error == .None && !walker.deferred {
				value_kids: [BODY_KIDS]syntax.Node_ID
				value_total := body_expr_ids(active, values, value_kids[:])
				if value_total > 0 {
					saved_const := state.const_eval
					state.const_eval = is_const
					for i := 0; i < value_total; i += 1 {
						value := check_eval(state, value_kids[i], walker.scratch)
						if state.error != .None {
							state.const_eval = saved_const
							return
						}
						if !value.ok {walker.incomplete = true}
						if value.deferred {
							walker.deferred = true
							break
						}
					}
					state.const_eval = saved_const
				}
			}
			body_declare_untyped(walker, active, name_kids[:name_count], declared, is_const)
			return
		}
		if values == 0 && is_const {
			body_declare_alias(walker, active, name_kids[:name_count], declared, 0)
			complete = true
			return
		}
	}
	evaluated: [BODY_KIDS]Check_Value
	value_kids: [BODY_KIDS]syntax.Node_ID
	evaluated_spans: [BODY_KIDS]source.Span
	evaluated_undeclared: [BODY_KIDS]bool
	value_count := 0
	malformed := false
	if values != 0 {
		value_total := body_expr_ids(active, values, value_kids[:])
		if value_total <= 0 {
			body_declare_untyped(walker, active, name_kids[:name_count], declared, is_const)
			return
		}
		if state.select.lib_count > 0 && is_const && type_node == 0 && name_count == 1 && value_total == 1 {
			name_node, name_ok := check_at(active, name_kids[0])
			name, text_ok := check_node_text(state, name_node)
			eligible := name_ok && text_ok
			if eligible && check_foreign_library_alias_target(state, walker.scope, active, value_kids[0], true) {
				if body_result_shadowed(walker, name, name_node.span, true) {return}
				if !body_note_name(walker, name) {return}
				symbol, reused := body_reuse_symbol(walker, name, name_node.span)
				if !reused {
					made, err := semantic.artifact_symbol(state.artifact, name, walker.scope, .Constant, 0, false, name_node.span)
					if err != .None || made == 0 {state.error = .Artifact_Failure; return}
					symbol = made
				}
				if !check_record_foreign_library_alias(state, symbol) {return}
				complete = true
				return
			}
			if state.error != .None {return}
			if eligible && body_pending_file_constant(walker, active, value_kids[0]) {
				walker.deferred = true
				body_declare_untyped(walker, active, name_kids[:name_count], declared, true)
				return
			}
			if state.error != .None {return}
		}
		if is_const && type_node == 0 && name_count == 1 && value_total == 1 {
			target, target_ok := body_proc_alias_target(walker, active, value_kids[0])
			if state.error != .None {return}
			if target_ok {
				proc_type, type_error := semantic.symbol_type(state.artifact, target)
				if type_error != .None {state.error = .Artifact_Failure; return}
				if proc_type != 0 {
					name_node, name_ok := check_at(active, name_kids[0])
					name, text_ok := check_node_text(state, name_node)
					if !name_ok || !text_ok {return}
					if body_result_shadowed(walker, name, name_node.span, true) {return}
					if !body_note_name(walker, name) {return}
					symbol, reused := body_reuse_symbol(walker, name, name_node.span, true)
					if !reused {
						made, err := semantic.artifact_symbol(state.artifact, name, walker.scope, .Constant, 0, false, name_node.span)
						if err != .None || made == 0 {state.error = .Artifact_Failure; return}
						symbol = made
					}
					if semantic.artifact_assign_symbol_kind(state.artifact, symbol, .Procedure) != .None || semantic.artifact_assign_symbol_type(state.artifact, symbol, proc_type) != .None {
						state.error = .Artifact_Failure
						return
					}
					complete = true
					return
				}
			}
		}
		if is_const && value_total == 1 {
			if enum_root, enum_ok := check_at(active, value_kids[0]); enum_ok && enum_root.kind == .Enum_Type {
				name_node, name_ok := check_at(active, name_kids[0])
				name_text := ""
				if name_ok {
					name_text, _ = check_node_text(state, name_node)
				}
				made, step := check_enum_type(state, walker.scope, value_kids[0], name_text, walker.scratch)
				if state.error != .None {
					return
				}
				switch step {
			case .Resolved:
				body_declare_alias(walker, active, name_kids[:name_count], made, 0)
				complete = true
				return
				case .Deferred:
					walker.deferred = true
					body_declare_untyped(walker, active, name_kids[:name_count], declared, is_const)
					return
				case .Unsupported:
				}
			}
		}
		// A constant value that resolves as a type declares a type
		// alias through the shared alias entry, mirroring file-level
		// declarations. Anything else stays on the value path: the
		// attempt reports nothing, so undeclared names and variables
		// keep their value diagnostics. Procedure literals stay on
		// the value path like file-level bindings.
		if is_const && declared == 0 && value_total == 1 {
			if alias_node, alias_ok := check_at(active, value_kids[0]); alias_ok && alias_node.kind != .Procedure_Expression {
				if body_try_type_alias(walker, active, name_kids[:name_count], value_kids[0]) {
					complete = true
					return
				}
				if state.error != .None {
					return
				}
			}
		}
		for i := 0; i < value_total; i += 1 {
			if value_count >= BODY_KIDS {
				return
			}
			// Constant value diagnostics locate the innermost
			// expression: parentheses are transparent to
			// evaluation, so follow-on spans unwrap them while
			// variable declarations keep the written span.
			if is_const {
				value_kids[i] = body_unwrap_value(active, value_kids[i])
			}
			msgs_before := state.msg_used
			if declared == 0 && !is_const && value_count == 0 && name_count > 0 {
				if name_node, name_ok := check_at(active, name_kids[0]); name_ok {
					if name_text, text_ok := check_node_text(state, name_node); text_ok {
						if value_node, value_ok := check_at(active, value_kids[i]); value_ok {
							state.infer_name = name_text
							state.infer_span = value_node.span
						}
					}
				}
			}
			// Constant values evaluate with same-scope variables
			// hidden, matching the reference's constants-before-
			// variables order; anything else keeps full visibility.
			saved_const := state.const_eval
			state.const_eval = is_const
			value := check_array_element_goal(state, active, value_kids[i], declared, walker.scratch)
			state.const_eval = saved_const
			if state.error != .None {
				return
			}
			if !value.ok {
				if body_walk_nested_proc(walker, active, name_kids, name_count, value_count, value_kids[i]) {
					walker.deferred = true
				}
				malformed = true
				evaluated[value_count] = Check_Value{poisoned = true}
				target, target_ok := check_at(active, value_kids[i])
				if target_ok {
					evaluated_spans[value_count] = target.span
					if text, text_ok := check_node_text(state, target); text_ok {
						evaluated[value_count].spelling = text
					}
				}
				value_count += 1
				continue
			}
			if value.deferred {
				walker.deferred = true
				body_declare_untyped(walker, active, name_kids[:name_count], declared, is_const)
				return
			}
			if is_const && declared == 0 && check_untyped_nil_constant(state, value.operand) {
				value.poisoned = true
			}
			if value.poisoned {
				walker.reported = true
			}
			if value_total > 1 && !body_hold_folded(walker, &value) {return}
			target, target_ok := check_at(active, value_kids[i])
			if !target_ok {
				body_declare_untyped(walker, active, name_kids[:name_count], declared, is_const)
				return
			}
			evaluated[value_count] = value
			evaluated_spans[value_count] = target.span
			if is_const && (value.invalid_nil_operand || value.invalid_zero_divisor || value.invalid_cast_type) {
				inner_value := offset_strip_parens(state, value_kids[i])
				if inner_node, inner_ok := check_at(active, inner_value); inner_ok {
					if inner_text, text_ok := check_node_text(state, inner_node); text_ok {
						evaluated[value_count].spelling = inner_text
						evaluated_spans[value_count] = check_invalid_value_span(state, inner_value)
						if value.invalid_zero_divisor {
							if rendered, rendered_ok := default_expression_spelling(state, active, inner_value, walker.scratch); rendered_ok {evaluated[value_count].spelling = rendered}
							if state.error != .None {return}
						}
					}
				}
			}
			// A poisoned value whose evaluation reported only
			// undeclared names starting at its own position already
			// concluded, as does a bare use that still does not
			// resolve: constant declarations skip the follow-on that
			// would double-report the same failure. Parentheses are
			// transparent to evaluation, so the comparison unwraps
			// them exactly like the evaluator. Clean values skip
			// the extra lookup entirely.
			if value.poisoned {
				window := state.messages[msgs_before:state.msg_used]
				only := semantic.reported_only_undeclared(window, body_unwrap_value_start(active, value_kids[i], target.span.start))
				if !only && len(value.name) > 0 && value.name != "_" {
					found, lookup_error := semantic.lookup_name(state.artifact, walker.scope, value.name)
					only = lookup_error == .Unresolved || (lookup_error == .None && found == 0)
				}
				// A constant-leading concatenation already reported
				// at the whole binary concludes without a
				// follow-on; anything else keeps the window
				// verdict so variable declarations stay silent
				// exactly as before.
				leading_failure := value.leading_value_failure && value.leading_value_start == body_unwrap_value_start(active, value_kids[i], target.span.start)
				evaluated_undeclared[value_count] = only || (is_const && (value.trailing_concat || leading_failure))
			}
			value_count += 1
		}
	}
	if is_const && malformed {
		typed := declared
		if typed == 0 {
			typed = proc_made
		}
		body_declare_untyped(walker, active, name_kids[:name_count], typed, is_const, proc_made != 0 && name_count == 1)
		// The nested walk checked this literal separately; preserve its
		// procedure identity for later aliases and calls.
		if state.error == .None && type_node == 0 && name_count == 1 && proc_made != 0 {
			name_node, name_ok := check_at(active, name_kids[0])
			name, text_ok := check_node_text(state, name_node)
			if name_ok && text_ok {
				if symbol, reused := body_reuse_symbol(walker, name, name_node.span, true); reused {
					if semantic.artifact_assign_symbol_kind(state.artifact, symbol, .Procedure) != .None {state.error = .Artifact_Failure; return}
				}
			}
		}
		complete = true
		return
	}
	// Optional-result calls in single-name positions take their
	// first result; multi-name positions fan out normally below.
	// Type assertions behave the same: `x := v.(T)` takes the
	// asserted value while `x, ok := v.(T)` fans out below.
	if name_count == 1 && value_count == 1 {
		if check_optional_call(state, evaluated[0]) {
			if first, first_ok := check_optional_first(state, evaluated[0]); first_ok {
				evaluated[0].operand = first
				evaluated[0].call_proc = 0
			}
		}
		evaluated[0].assert_second = 0
	}
	total := 0
	for i := 0; i < value_count; i += 1 {
		total += check_expansion_width(state, evaluated[i])
	}
	entries := make([]Expanded_Entry, total, state.allocator)
	entry_spans := make([]source.Span, total, state.allocator)
	entry_undeclared := make([]bool, total, state.allocator)
	if total > 0 && (entries == nil || entry_spans == nil || entry_undeclared == nil) {
		state.error = .Capacity
		if entries != nil {
			delete(entries, state.allocator)
		}
		if entry_spans != nil {
			delete(entry_spans, state.allocator)
		}
		if entry_undeclared != nil {
			delete(entry_undeclared, state.allocator)
		}
		return
	}
	defer if entries != nil {
		delete(entries, state.allocator)
	}
	defer if entry_spans != nil {
		delete(entry_spans, state.allocator)
	}
	defer if entry_undeclared != nil {
		delete(entry_undeclared, state.allocator)
	}
	at := 0
	for i := 0; i < value_count; i += 1 {
		width := check_expansion_width(state, evaluated[i])
		filled, fill_ok := check_expand_value(state, evaluated[i], evaluated_spans[i], false, walker.scratch, entries[at:at + width])
		if !fill_ok || filled != width {
			return
		}
		if filled == 1 {
			entries[at].addressable = check_declare_addressable(state, active, value_kids[i], evaluated[i])
		}
		for j := 0; j < filled; j += 1 {
			entry_spans[at] = evaluated_spans[i]
			entry_undeclared[at] = evaluated_undeclared[i]
			at += 1
		}
	}
	// A malformed lone procedure literal still declares its type
	// row: the poisoned value reports nothing further, but callers
	// check against the recorded type.
	if declared == 0 && malformed && proc_made != 0 {
		declared = proc_made
	}
	declare_names := make([]semantic.Declare_Name, name_count, state.allocator)
	declare_values := make([]semantic.Declare_Value, total, state.allocator)
	declare_types := make([]semantic.Type_ID, name_count, state.allocator)
	if (name_count > 0 && declare_names == nil) || (total > 0 && declare_values == nil) || (name_count > 0 && declare_types == nil) {
		state.error = .Capacity
		if declare_names != nil {
			delete(declare_names, state.allocator)
		}
		if declare_values != nil {
			delete(declare_values, state.allocator)
		}
		if declare_types != nil {
			delete(declare_types, state.allocator)
		}
		return
	}
	defer if declare_names != nil {
		delete(declare_names, state.allocator)
	}
	defer if declare_values != nil {
		delete(declare_values, state.allocator)
	}
	defer if declare_types != nil {
		delete(declare_types, state.allocator)
	}
	for i := 0; i < name_count; i += 1 {
		name_node, _ := check_at(active, name_kids[i])
		name_text, _ := check_node_text(state, name_node)
		if name_node.kind != .Name {name_text = "_"}
		declare_names[i] = semantic.Declare_Name{name = name_text, span = name_node.span}
	}
	for i := 0; i < total; i += 1 {
		declare_values[i] = semantic.Declare_Value{span = entry_spans[i], value = entries[i].operand, spelling = entries[i].spelling, folded = entries[i].folded, name = entries[i].name, poisoned = entries[i].poisoned, is_nil = entries[i].is_nil, invalid_text = declare_invalid_text(is_const, entries[i]), only_undeclared = entry_undeclared[i], structural_failure = entries[i].structural_failure, addressable = entries[i].addressable}
	}
	// Count mismatches locate a point at the first name, not
	// the whole declaration: the statement span only feeds the
	// mismatch shapes inside the declaration checker.
	mismatch_span := node.span
	if name_count > 0 {
		if first_name, first_ok := check_at(active, name_kids[0]); first_ok {
			mismatch_span = source.Span{first_name.span.file, first_name.span.start, first_name.span.start}
		}
	}
	found, declare_error := semantic.check_declare(state.artifact, declare_names, declared, declared_spelling, declare_values, total > 1, is_const, mismatch_span, state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], declare_types)
	if declare_error == .Exhausted {
	} else if declare_error != .None {
		if declare_error == .Invalid_Type {
		} else if declare_error == .Invalid_Value {
		} else if declare_error == .Dangling_Reference {
		} else if declare_error == .Unresolved {
		} else if declare_error == .Invalid_Artifact {
		} else if declare_error == .Too_Small {
		} else if declare_error == .Invalid_Kind {
		}
	}
	if declare_error == .Exhausted {
		state.error = .Capacity
		return
	}
	if declare_error != .None {
		state.error = .Artifact_Failure
		return
	}
	if !check_drain(state, found) {
		return
	}
	if found > 0 && check_error_reported(state, found) {
		walker.reported = true
	}
	record_value := is_const && found == 0 && total == 1 && !entries[0].poisoned && !entries[0].is_nil && entries[0].operand.constant != 0
	for i := 0; i < name_count; i += 1 {
		name_node, _ := check_at(active, name_kids[i])
		if name_node.kind != .Name {continue}
		name_text, _ := check_node_text(state, name_node)
		if body_result_shadowed(walker, name_text, name_node.span, true) {
			if state.error != .None {
				return
			}
			continue
		}
		if !body_note_name(walker, name_text) {
			return
		}
		symbol: semantic.Symbol_ID
		if reused, reuse_ok := body_reuse_symbol(walker, name_text, name_node.span); is_const && reuse_ok {
			symbol = reused
			// A concluded `::` name is a constant even when its
			// symbol started as a hoisted untyped variable, so
			// later constant values keep seeing it past the
			// same-scope variable hiding.
			if kind_error := semantic.artifact_assign_symbol_kind(state.artifact, symbol, .Constant); kind_error != .None {
				state.error = .Artifact_Failure
				return
			}
		} else {
			made, symbol_error := semantic.artifact_symbol(state.artifact, name_text, walker.scope, .Variable if !is_const else .Constant, 0, false, name_node.span)
			if symbol_error != .None || made == 0 {
				state.error = .Artifact_Failure
				return
			}
			symbol = made
		}
		if record_value {
			check_record_const(state, symbol, declared, entries[0].operand.constant)
			if state.error != .None {
				return
			}
		}
		if i < len(declare_types) && declare_types[i] != 0 {
			if assign_error := semantic.artifact_assign_symbol_type(state.artifact, symbol, declare_types[i]); assign_error != .None {
				state.error = .Artifact_Failure
				return
			}
		}
	}
	complete = true
}

// Records names without types so later uses defer instead of
// misreporting a name the source did declare.
// Declares names without value types, recording constant bindings
// as constants so nested bodies keep seeing them past the
// procedure boundary, matching file-level declarations.
body_declare_untyped :: proc(walker: ^Body_Walker, active: []syntax.Node, name_kids: []syntax.Node_ID, declared: semantic.Type_ID, is_const: bool, allow_typed := false) {
	state := walker.state
	for i := 0; i < len(name_kids); i += 1 {
		name_node, name_ok := check_at(active, name_kids[i])
		if !name_ok {
			return
		}
		if name_node.kind != .Name {continue}
		name_text, text_ok := check_node_text(state, name_node)
		if !text_ok {
			return
		}
		if body_result_shadowed(walker, name_text, name_node.span, true) {
			if state.error != .None {
				return
			}
			continue
		}
		if !body_note_name(walker, name_text) {
			return
		}
		symbol: semantic.Symbol_ID
		if reused, reuse_ok := body_reuse_symbol(walker, name_text, name_node.span, allow_typed); is_const && reuse_ok {
			symbol = reused
		} else {
			made, symbol_error := semantic.artifact_symbol(state.artifact, name_text, walker.scope, .Constant if is_const else .Variable, 0, false, name_node.span)
			if symbol_error != .None || made == 0 {
				state.error = .Artifact_Failure
				return
			}
			symbol = made
		}
		if declared != 0 {
			if assign_error := semantic.artifact_assign_symbol_type(state.artifact, symbol, declared); assign_error != .None {
				state.error = .Artifact_Failure
				return
			}
		}
	}
}

// Resolves one local annotation. Success answers the type; a name
// declared but still untyped defers the procedure; truly absent
// names report; anything else answers zero silently. Polymorphic
// annotations (only reachable in generic body walks) answer zero
// too, so instantiation-dependent uses stay silent.
body_local_type :: proc(walker: ^Body_Walker, active: []syntax.Node, type_node: syntax.Node_ID, self: syntax.Node_ID, count: int) -> (semantic.Type_ID, string) {
	state := walker.state
	self_name := ""
	if count > 0 {
		if self_node, self_ok := check_at(active, self); self_ok {
			if text, text_ok := check_node_text(state, self_node); text_ok {
				self_name = text
			}
		}
	}
	if resolve_has_poly(active, type_node, 0) {
		return 0, ""
	}
	if check_pending_map_key(state, walker.scope, active, type_node, self_name, walker.scratch, 0) {
		walker.deferred = true
		return 0, ""
	}
	_ = check_pointer_annotation_zero(state, active, type_node, walker.scratch)
	check_type_conventions(state, active, type_node)
	resolved, resolve_error := resolve_type(state.artifact, walker.scope, state.snapshot, active, type_node, walker.state.description, walker.scratch, &walker.state.matrix_dims)
	if resolve_error == .None && resolved.spec == 0 && resolved.pattern != 0 {
		if semantic.pattern_has_poly_var(state.artifact, resolved.pattern, 0) {
			return 0, ""
		}
		return resolved.pattern, check_alias_goal(state, walker.scope, active, type_node, resolved.pattern, resolved.spelling, walker.scratch)
	}
	if resolve_error == .Undeclared_Name && check_defer_name(state, self_name, resolved.missing_name) {
		walker.deferred = true
		return 0, ""
	}
	if resolve_error == .Undeclared_Name && check_select_pending(state, resolved.missing_name) {
		walker.deferred = true
		return 0, ""
	}
	if resolve_error == .Undeclared_Name {
		// The implicit `context` name never resolves as a type:
		// report its own shape instead of the undeclared one.
		if resolved.missing_name == "context" {
			check_report_context(state, resolved.missing_span, true)
		} else {
			if check_proc_report_undeclared(state, walker.scope, resolved.missing_name, resolved.missing_span) {
				walker.reported = true
			}
		}
	}
	return 0, ""
}

// Declares local type aliases: each name rekindles to a type name
// Attempts one constant value as a type alias, answering whether
// it declared. Types resolve through the shared resolver while
// values, calls, undeclared names, and polymorphic shapes answer
// false without findings, so the caller keeps the value path.
@(private="package")
body_try_type_alias :: proc(walker: ^Body_Walker, active: []syntax.Node, name_kids: []syntax.Node_ID, value: syntax.Node_ID) -> bool {
	state := walker.state
	if resolve_has_poly(active, value, 0) {
		return false
	}
	if check_pending_map_key(state, walker.scope, active, value, "", walker.scratch, 0) {
		walker.deferred = true
		return false
	}
	check_type_conventions(state, active, value)
	resolved, resolve_error := resolve_type(state.artifact, walker.scope, state.snapshot, active, value, walker.state.description, walker.scratch, &walker.state.matrix_dims)
	if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
		return false
	}
	body_declare_alias(walker, active, name_kids, resolved.pattern, value)
	return state.error == .None
}

// with the resolved type, mirroring file-level aliases.
body_declare_alias :: proc(walker: ^Body_Walker, active: []syntax.Node, name_kids: []syntax.Node_ID, declared: semantic.Type_ID, value: syntax.Node_ID) {
	state := walker.state
	for i := 0; i < len(name_kids); i += 1 {
		name_node, name_ok := check_at(active, name_kids[i])
		if !name_ok {
			return
		}
		name_text, text_ok := check_node_text(state, name_node)
		if !text_ok {
			return
		}
		if body_result_shadowed(walker, name_text, name_node.span, true) {
			if state.error != .None {
				return
			}
			continue
		}
		if !body_note_name(walker, name_text) {
			return
		}
		symbol: semantic.Symbol_ID
		if reused, reuse_ok := body_reuse_symbol(walker, name_text, name_node.span); reuse_ok {
			symbol = reused
		} else {
			made, symbol_error := semantic.artifact_symbol(state.artifact, name_text, walker.scope, .Constant, 0, false, name_node.span)
			if symbol_error != .None || made == 0 {
				state.error = .Artifact_Failure
				return
			}
			symbol = made
		}
		if kind_error := semantic.artifact_assign_symbol_kind(state.artifact, symbol, .Type_Name); kind_error != .None {
			state.error = .Artifact_Failure
			return
		}
		if assign_error := semantic.artifact_assign_symbol_type(state.artifact, symbol, declared); assign_error != .None {
			state.error = .Artifact_Failure
			return
		}
		if value != 0 && check_alias_root(active, value) {
			if mark_error := semantic.artifact_mark_symbol_alias(state.artifact, symbol); mark_error != .None {
				state.error = .Artifact_Failure
				return
			}
		}
	}
}

// Reports one undeclared name at its site, concluding the walk
// without retry.
body_report_use :: proc(walker: ^Body_Walker, name: string, span: source.Span) {
	state := walker.state
	_, use_diagnostics, use_error := semantic.check_use(state.artifact, walker.scope, name, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if use_error == .Exhausted {
		state.error = .Capacity
		return
	}
	if use_error != .None {
		state.error = .Artifact_Failure
		return
	}
	if !check_drain(state, use_diagnostics) {
		return
	}
	if use_diagnostics > 0 {
		walker.reported = true
	}
}

// Gates one compound-assignment value: fresh voids take the
// value-use shape and fresh multi-result calls the N-valued shape.
// Answers whether the assignment runs; gated values never do.
@(private="package")
body_gate_compound :: proc(walker: ^Body_Walker, value: Check_Value, span: source.Span) -> bool {
	state := walker.state
	if value.call_proc == 0 || len(value.spelling) == 0 {
		return true
	}
	if value.gated {
		return false
	}
	count, count_ok := check_call_result_count(state, value.call_proc)
	if !count_ok {
		return true
	}
	if count == 0 {
		check_report_compound_use(state, span, value.spelling)
		return false
	}
	if count > 1 {
		check_report_multi_use(state, span, value.spelling, count)
		return false
	}
	return true
}

// Checks one assignment: evaluates values, resolves targets, and
// converts. Blank targets keep positional pairing through the
// paired value type; anything unresolvable skips the statement.
body_check_assign :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	node, node_ok := check_at(active, id)
	if !node_ok {
		return
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return
	}
	left: syntax.Node_ID
	op: syntax.Node_ID
	right: syntax.Node_ID
	sides := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		#partial switch child.kind {
		case .Operator:
			if op != 0 {
				return
			}
			op = kids[i]
		case:
			if sides == 0 {
				left = kids[i]
			} else if sides == 1 {
				right = kids[i]
			} else {
				return
			}
			sides += 1
		}
	}
	if left == 0 || op == 0 || right == 0 || sides != 2 {
		return
	}
	op_node, op_ok := check_at(active, op)
	if !op_ok {
		return
	}
	op_text, text_ok := check_node_text(state, op_node)
	if !text_ok {
		return
	}
	assign_op: semantic.Assign_Op
	switch op_text {
	case "=":
		assign_op = .None
	case "+=":
		assign_op = .Add
	case "-=":
		assign_op = .Sub
	case "*=":
		assign_op = .Mul
	case "/=":
		assign_op = .Quo
	case "%=":
		assign_op = .Rem
	case "<<=":
		assign_op = .Shl
	case ">>=":
		assign_op = .Shr
	case "&=":
		assign_op = .Bit_And
	case "|=":
		assign_op = .Bit_Or
	case:
		return
	}
	target_kids: [BODY_KIDS]syntax.Node_ID
	target_count := body_expr_ids(active, left, target_kids[:])
	value_kids: [BODY_KIDS]syntax.Node_ID
	value_count := body_expr_ids(active, right, value_kids[:])
	if target_count <= 0 || value_count <= 0 {
		return
	}
	evaluated: [BODY_KIDS]Check_Value
	evaluated_spans: [BODY_KIDS]source.Span
	for i := 0; i < value_count; i += 1 {
		assign_goal: semantic.Type_ID
		if value_count == target_count {
			if target_node, target_ok := check_at(active, target_kids[i]); target_ok && target_node.kind == .Identifier_Expression {
				if target_text, target_text_ok := check_node_text(state, target_node); target_text_ok && len(target_text) > 0 && target_text != "_" {
					if found, lookup_error := semantic.lookup_name(state.artifact, walker.scope, target_text); lookup_error == .None && found != 0 {
						if symbol_type, type_error := semantic.symbol_type(state.artifact, found); type_error == .None {
							assign_goal = symbol_type
						}
					}
				}
			}
		}
		value := check_array_element_goal(state, active, value_kids[i], assign_goal, walker.scratch)
		if state.error != .None {
			return
		}
		// Single-target assignments take the asserted value;
		// multi-target positions fan out below.
		if value_count == 1 && target_count == 1 {
			value.assert_second = 0
		}
		if !value.ok {
			walker.incomplete = true
			evaluated[i] = Check_Value{poisoned = true}
			target, target_ok := check_at(active, value_kids[i])
			if target_ok {
				evaluated_spans[i] = target.span
				if value_text, value_text_ok := check_node_text(state, target); value_text_ok {
					evaluated[i].spelling = value_text
				}
			}
			continue
		}
		if value.deferred {
			walker.deferred = true
			return
		}
		if value.poisoned {
			walker.reported = true
		}
		if value_count > 1 && !body_hold_folded(walker, &value) {return}
		evaluated[i] = value
		target, target_ok := check_at(active, value_kids[i])
		if target_ok {
			evaluated_spans[i] = target.span
		}
	}
	if assign_op != .None && value_count == 1 {
		if !body_gate_compound(walker, evaluated[0], evaluated_spans[0]) {
			return
		}
	}
	total := 0
	for i := 0; i < value_count; i += 1 {
		total += check_expansion_width(state, evaluated[i])
	}
	entries := make([]Expanded_Entry, total, state.allocator)
	entry_spans := make([]source.Span, total, state.allocator)
	entry_sources := make([]int, total, state.allocator)
	if total > 0 && (entries == nil || entry_spans == nil || entry_sources == nil) {
		state.error = .Capacity
		if entries != nil {
			delete(entries, state.allocator)
		}
		if entry_spans != nil {
			delete(entry_spans, state.allocator)
		}
		if entry_sources != nil {
			delete(entry_sources, state.allocator)
		}
		return
	}
	defer if entries != nil {
		delete(entries, state.allocator)
	}
	defer if entry_spans != nil {
		delete(entry_spans, state.allocator)
	}
	defer if entry_sources != nil {
		delete(entry_sources, state.allocator)
	}
	at := 0
	for i := 0; i < value_count; i += 1 {
		width := check_expansion_width(state, evaluated[i])
		filled, fill_ok := check_expand_value(state, evaluated[i], evaluated_spans[i], false, walker.scratch, entries[at:at + width])
		if !fill_ok || filled != width {
			return
		}
		if filled == 1 {
			entries[at].addressable = check_declare_addressable(state, active, value_kids[i], evaluated[i])
		}
		for j := 0; j < filled; j += 1 {
			entry_spans[at] = evaluated_spans[i]
			entry_sources[at] = i
			at += 1
		}
	}
	targets := make([]semantic.Assign_Target, target_count, state.allocator)
	declare_values := make([]semantic.Declare_Value, total, state.allocator)
	if targets == nil || declare_values == nil {
		state.error = .Capacity
		if targets != nil {
			delete(targets, state.allocator)
		}
		if declare_values != nil {
			delete(declare_values, state.allocator)
		}
		return
	}
	defer if targets != nil {
		delete(targets, state.allocator)
	}
	defer if declare_values != nil {
		delete(declare_values, state.allocator)
	}
	suppress_count := false
	for i := 0; i < target_count; i += 1 {
		target, target_ok := check_at(active, target_kids[i])
		if !target_ok {
			return
		}
		if target.kind == .Identifier_Expression {
			name, name_ok := check_node_text(state, target)
			if !name_ok || len(name) == 0 {
				return
			}
			if name == "_" {
				pair := semantic.Type_ID(0)
				if i < total {
					pair = entries[i].operand.type
				}
				targets[i] = semantic.Assign_Target{name = name, span = target.span, type = pair, mutable = true}
				continue
			}
			found, lookup_error := semantic.lookup_name(state.artifact, walker.scope, name)
			if lookup_error == .Unresolved || (lookup_error == .None && found == 0) {
				if check_select_pending(state, name) {
					walker.deferred = true
					return
				}
				// The implicit `context` value never declares: outside
				// procedures and in procedures without one it reports
				// its own shape, while procedures with one assign
				// through the hidden `Context` type.
				if name == "context" {
					if state.proc_depth == 0 || !state.context_available {
						if !check_report_context(state, target.span, false) {
							state.error = .Capacity
							return
						}
						walker.reported = true
						return
					}
					made, made_ok := check_mint_context(state)
					if !made_ok {
						return
					}
					targets[i] = semantic.Assign_Target{name = name, span = target.span, type = made, mutable = true}
					continue
				}
				body_report_use(walker, name, target.span)
				return
			}
			if lookup_error != .None {
				state.error = .Artifact_Failure
				return
			}
			symbol_type, type_error := semantic.symbol_type(state.artifact, found)
			if type_error != .None || symbol_type == 0 {
				walker.deferred = true
				return
			}
			if assign_op == .None && i < total && !entries[i].poisoned && !evaluated[entry_sources[i]].gated {
				if mark, marked := state.unaddressable[found]; marked && mark == .Parameter {
					emitted, report_ok := body_report_parameter_assignment(walker, symbol_type, name, name, target.span)
					if !report_ok { return }
					if i == 0 && total != target_count && emitted { suppress_count = true }
				}
			}
			kind, kind_error := semantic.symbol_kind(state.artifact, found)
			if kind_error != .None {
				state.error = .Artifact_Failure
				return
			}
			targets[i] = semantic.Assign_Target{name = name, span = target.span, type = symbol_type, mutable = kind == .Variable}
			continue
		}
		place := check_eval(state, target_kids[i], walker.scratch)
		index_spelling: string
		if place.ok && !place.deferred && place.poisoned {
			index_type: semantic.Type_ID
			index_spelling, index_type = body_direct_parameter_array_index(walker, active, target_kids[i])
			if state.error != .None { return }
			if len(index_spelling) > 0 && place.operand.type == 0 { place.operand.type = index_type }
		}
		if len(index_spelling) > 0 {
			walker.reported = true
		} else if !body_fold_value(walker, place) {
			return
		}
		spelling, spelling_ok := check_node_text(state, target)
		if !spelling_ok {
			return
		}
		if assign_op == .None && i < total && !entries[i].poisoned && !evaluated[entry_sources[i]].gated {
			parameter_type, parameter_name, parameter_target, parameter_ok := body_parameter_field_chain(walker, active, target_kids[i])
			if state.error != .None { return }
			if parameter_ok {
				emitted, report_ok := body_report_parameter_assignment(walker, parameter_type, parameter_name, parameter_target, target.span)
				if !report_ok { return }
				if i == 0 && total != target_count && emitted { suppress_count = true }
			}
		}
		mutable := place.operand.constant == 0
		if mutable {
			if len(index_spelling) == 0 { index_spelling, _ = body_direct_parameter_array_index(walker, active, target_kids[i]) }
			if len(index_spelling) > 0 {
				mutable = false
				spelling = index_spelling
				if assign_op == .None && i == 0 && total != target_count && total > 0 && !entries[0].poisoned && !evaluated[entry_sources[0]].gated {
					suppress_count = true
				}
			}
		}
		if state.error != .None { return }
		targets[i] = semantic.Assign_Target{name = spelling, span = target.span, type = place.operand.type, mutable = mutable}
	}
	for i := 0; i < total; i += 1 {
		invalid_text := entries[i].invalid_text
		if len(invalid_text) == 0 && entries[i].is_type { invalid_text = entries[i].spelling }
		declare_values[i] = semantic.Declare_Value{span = entry_spans[i], value = entries[i].operand, spelling = entries[i].spelling, folded = entries[i].folded, name = entries[i].name, poisoned = entries[i].poisoned, is_nil = entries[i].is_nil, invalid_text = invalid_text, addressable = entries[i].addressable}
	}
	checked_values := declare_values[:]
	checked_targets := targets[:]
	if suppress_count {
		bound := min(total, target_count)
		checked_values = declare_values[:bound]
		checked_targets = targets[:bound]
	}
	found, assign_error := semantic.check_assign(state.artifact, checked_targets, checked_values, false, assign_op, op_node.span, node.span, state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, assign_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
	if assign_op != .None && target_count == 1 && value_count == 1 && total == 1 && found == 0 && assign_error == .None && !entries[0].poisoned && !evaluated[0].gated {
		if target, target_ok := check_at(active, target_kids[0]); target_ok {
			if target.kind == .Identifier_Expression {
				if name, name_ok := check_node_text(state, target); name_ok {
					if symbol, lookup_error := semantic.lookup_name(state.artifact, walker.scope, name); lookup_error == .None && symbol != 0 {
						if mark, marked := state.unaddressable[symbol]; marked && mark == .Parameter {
							_, _ = body_report_parameter_assignment(walker, targets[0].type, name, name, target.span)
						}
					}
				}
			} else if target.kind == .Selector_Expression {
				parameter_type, parameter_name, parameter_target, parameter_ok := body_parameter_field_chain(walker, active, target_kids[0])
				if state.error != .None { return }
				if parameter_ok {
					_, _ = body_report_parameter_assignment(walker, parameter_type, parameter_name, parameter_target, target.span)
				}
			}
		}
	}
	complete = true
}

// Finds an array-parameter literal or name index, preserving groups and signs without trivia.
@(private="package", require_results)
body_direct_parameter_array_index :: proc(walker: ^Body_Walker, nodes: []syntax.Node, id: syntax.Node_ID) -> (string, semantic.Type_ID) {
	state := walker.state
	node, node_ok := check_at(nodes, id)
	if !node_ok || node.kind != .Index_Expression { return "", 0 }
	kids: [2]syntax.Node_ID
	if check_children(nodes, id, kids[:]) != 2 { return "", 0 }
	base, base_ok := check_at(nodes, kids[0])
	if !base_ok || base.kind != .Identifier_Expression { return "", 0 }
	indexes: [1]syntax.Node_ID
	if check_children(nodes, kids[1], indexes[:]) != 1 { return "", 0 }
	index_id := indexes[0]
	groups := 0
	prefixes: [32]u8
	prefix_count := 0
	index, index_ok := check_at(nodes, index_id)
	for index_ok && (index.kind == .Parenthesized_Expression || index.kind == .Unary_Expression) && prefix_count < len(prefixes) {
		if index.kind == .Parenthesized_Expression {
			child: [1]syntax.Node_ID
			if check_children(nodes, index_id, child[:]) != 1 { return "", 0 }
			index_id = child[0]
			prefixes[prefix_count] = '('
			groups += 1
		} else {
			children: [2]syntax.Node_ID
			if check_children(nodes, index_id, children[:]) != 2 { return "", 0 }
			op, op_ok := check_at(nodes, children[0])
			if !op_ok { return "", 0 }
			op_text, op_text_ok := check_node_text(state, op)
			if !op_text_ok || (op_text != "+" && op_text != "-" && op_text != "~") { return "", 0 }
			prefixes[prefix_count] = op_text[0]
			index_id = children[1]
		}
		index, index_ok = check_at(nodes, index_id)
		prefix_count += 1
	}
	if !index_ok || (index.kind != .Literal_Expression && index.kind != .Identifier_Expression) { return "", 0 }
	name, name_ok := check_node_text(state, base)
	index_text, index_text_ok := check_node_text(state, index)
	if !name_ok || !index_text_ok || len(name) == 0 || len(index_text) == 0 { return "", 0 }
	symbol, lookup_error := semantic.lookup_name(state.artifact, walker.scope, name)
	if lookup_error == .Unresolved || (lookup_error == .None && symbol == 0) { return "", 0 }
	if lookup_error != .None { state.error = .Artifact_Failure; return "", 0 }
	mark, marked := state.unaddressable[symbol]
	if !marked || mark != .Parameter { return "", 0 }
	current, type_error := semantic.symbol_type(state.artifact, symbol)
	if type_error != .None { state.error = .Artifact_Failure; return "", 0 }
	if current == 0 { return "", 0 }
	for {
		canonical, canonical_error := semantic.type_identity(state.artifact, current)
		if canonical_error != .None { state.error = .Artifact_Failure; return "", 0 }
		info, info_error := semantic.type_info(state.artifact, canonical)
		if info_error != .None { state.error = .Artifact_Failure; return "", 0 }
		if info.kind == .Array {
			rendered := make([]u8, len(name) + len(index_text) + 2 + prefix_count + groups, walker.scratch)
			if rendered == nil { state.error = .Capacity; return "", 0 }
			copy(rendered, name)
			rendered[len(name)] = '['
			at := len(name) + 1
			copy(rendered[at:], prefixes[:prefix_count])
			at += prefix_count
			copy(rendered[at:], index_text)
			at += len(index_text)
			for _ in 0..<groups { rendered[at] = ')'; at += 1 }
			rendered[len(rendered)-1] = ']'
			return string(rendered), info.elem_a
		}
		if info.kind != .Distinct { return "", 0 }
		current = info.elem_a
	}
}

// Finds a struct-parameter selector chain without pointer crossings and renders it without trivia.
@(private="package", require_results)
body_parameter_field_chain :: proc(walker: ^Body_Walker, nodes: []syntax.Node, id: syntax.Node_ID) -> (semantic.Type_ID, string, string, bool) {
	state := walker.state
	fields: [32]string
	field_count := 0
	current_node := id
	name: string
	for {
		node, node_ok := check_at(nodes, current_node)
		if !node_ok || node.kind != .Selector_Expression || field_count >= len(fields) { return 0, "", "", false }
		kids: [3]syntax.Node_ID
		if check_children(nodes, current_node, kids[:]) != 3 { return 0, "", "", false }
		base, base_ok := check_at(nodes, kids[0])
		field, field_ok := check_at(nodes, kids[2])
		if !base_ok || !field_ok { return 0, "", "", false }
		field_name, field_name_ok := check_node_text(state, field)
		if !field_name_ok || len(field_name) == 0 { return 0, "", "", false }
		fields[field_count] = field_name
		field_count += 1
		if base.kind == .Identifier_Expression {
			name, base_ok = check_node_text(state, base)
			if !base_ok || len(name) == 0 { return 0, "", "", false }
			break
		}
		if base.kind != .Selector_Expression { return 0, "", "", false }
		current_node = kids[0]
	}
	symbol, lookup_error := semantic.lookup_name(state.artifact, walker.scope, name)
	if lookup_error == .Unresolved || (lookup_error == .None && symbol == 0) { return 0, "", "", false }
	if lookup_error != .None { state.error = .Artifact_Failure; return 0, "", "", false }
	mark, marked := state.unaddressable[symbol]
	if !marked || mark != .Parameter { return 0, "", "", false }
	type, type_error := semantic.symbol_type(state.artifact, symbol)
	if type_error != .None { state.error = .Artifact_Failure; return 0, "", "", false }
	if type == 0 { return 0, "", "", false }
	current_type := type
	for i := field_count - 1; i >= 0; i -= 1 {
		canonical, canonical_error := semantic.type_identity(state.artifact, current_type)
		if canonical_error != .None { state.error = .Artifact_Failure; return 0, "", "", false }
		info, info_error := semantic.type_info(state.artifact, canonical)
		if info_error != .None { state.error = .Artifact_Failure; return 0, "", "", false }
		for info.kind == .Distinct {
			canonical, canonical_error = semantic.type_identity(state.artifact, info.elem_a)
			if canonical_error != .None { state.error = .Artifact_Failure; return 0, "", "", false }
			info, info_error = semantic.type_info(state.artifact, canonical)
			if info_error != .None { state.error = .Artifact_Failure; return 0, "", "", false }
		}
		if info.kind != .Struct { return 0, "", "", false }
		if i == 0 { break }
		field_symbol, field_error := semantic.lookup_name(state.artifact, info.members, fields[i])
		if field_error == .Unresolved || (field_error == .None && field_symbol == 0) { return 0, "", "", false }
		if field_error != .None { state.error = .Artifact_Failure; return 0, "", "", false }
		field_scope, scope_error := semantic.symbol_scope(state.artifact, field_symbol)
		if scope_error != .None { state.error = .Artifact_Failure; return 0, "", "", false }
		if field_scope != info.members { return 0, "", "", false }
		current_type, type_error = semantic.symbol_type(state.artifact, field_symbol)
		if type_error != .None { state.error = .Artifact_Failure; return 0, "", "", false }
		if current_type == 0 { return 0, "", "", false }
	}
	size := len(name)
	for field in fields[:field_count] { size += 1 + len(field) }
	rendered := make([]u8, size, walker.scratch)
	if rendered == nil { state.error = .Capacity; return 0, "", "", false }
	copy(rendered, name)
	at := len(name)
	for i := field_count - 1; i >= 0; i -= 1 {
		rendered[at] = '.'
		at += 1
		copy(rendered[at:], fields[i])
		at += len(fields[i])
	}
	return type, name, string(rendered), true
}

@(private="package", require_results)
body_report_parameter_assignment :: proc(walker: ^Body_Walker, symbol_type: semantic.Type_ID, name, target: string, span: source.Span) -> (emitted, ok: bool) {
	state := walker.state
	canonical, canonical_error := semantic.type_identity(state.artifact, symbol_type)
	if canonical_error != .None { state.error = .Artifact_Failure; return false, false }
	info, info_error := semantic.type_info(state.artifact, canonical)
	if info_error != .None { state.error = .Artifact_Failure; return false, false }
	for info.kind == .Distinct {
		canonical, canonical_error = semantic.type_identity(state.artifact, info.elem_a)
		if canonical_error != .None { state.error = .Artifact_Failure; return false, false }
		info, info_error = semantic.type_info(state.artifact, canonical)
		if info_error != .None { state.error = .Artifact_Failure; return false, false }
	}
	#partial switch info.kind {
	case .Integer, .Boolean, .Float, .String, .Slice, .Array, .Map,
	     .Struct, .Union, .Enum, .Any, .CString, .Typeid, .Multi_Pointer, .Proc,
	     .Pointer, .Raw_Pointer:
		shadow := info.kind == .Pointer || info.kind == .Raw_Pointer
		reported, report_error := semantic.check_assign_parameter(name, target, span, shadow, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		return reported > 0, body_fold_report(walker, reported, report_error) && check_drain(state, reported)
	}
	return false, true
}

// Checks one expression statement for findings, discarding the
// value. Answers whether a clean diverging builtin call (`panic`
// or `unreachable`) evaluated at the top level: only the
// statement-position caller acts on it, while conditions,
// initializers, and every other value position ignore it and
// take the ordinary void-use path instead.
body_check_expr :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) -> bool {
	state := walker.state
	completion_start := state.msg_used
	complete := false
	defer {body_record_completion(walker, completion_start, complete)}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return false
	}
	values: [BODY_KIDS]syntax.Node_ID
	value_count := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return false
		}
		if child.kind == .Operator {
			return false
		}
		items: [BODY_KIDS]syntax.Node_ID
		item_count := body_expr_ids(active, kids[i], items[:])
		if item_count <= 0 {
			return false
		}
		for j := 0; j < item_count; j += 1 {
			if value_count >= BODY_KIDS {
				return false
			}
			values[value_count] = items[j]
			value_count += 1
		}
	}
	diverged := false
	for i := 0; i < value_count; i += 1 {
		value := body_eval_statement_value(walker, active, values[i])
		if state.error != .None {
			return false
		}
		// Bare type-layout queries report result-use at the value
		// span before their arguments check, even when those
		// arguments fail: the query name rides the value so only
		// builtins that set it report here. Handled positions
		// never pass through this bare-expression entry.
		if len(value.query_builtin) > 0 {
			target_node, target_ok := check_at(active, values[i])
			if !target_ok {
				return false
			}
			if required, required_ok := check_pool_compose(state, "'", value.query_builtin, "' requires that its results must be handled"); required_ok {
				check_report(state, target_node.span, ATTR_SEM, required)
			}
			walker.reported = true
		}
		grouped_or_failure := value.poisoned && body_is_or_else(active, values[i]) && body_unwrap_value(active, values[i]) != values[i]
		invalid_or := body_is_or_else(active, values[i]) && (value.invalid_nil_operand || value.invalid_cast_type)
		if (value.invalid_or_fallback || value.or_statement_failed || grouped_or_failure || invalid_or) && !body_report_or_else_unused(walker, active, values[i], invalid_or) {return false}
		if !body_fold_value(walker, value) {
			return false
		}
		if state.retain_semantics && value_count == 1 && walker.results.count == 0 {
			walker.return_callee = body_direct_call_target(walker, active, values[i], value, true)
			if walker.return_callee != 0 {
				if call_node, call_ok := check_at(active, values[i]); call_ok {walker.return_span = call_node.span}
			}
		}
		if value.diverging && !body_is_or_else(active, values[i]) {
			diverged = true
		}
		// Result-use policy: bare calls to @(require_results)
		// procedures report at the call; deprecated calls warn.
		// Handled positions (assignments, conditions, arguments,
		// returns) never pass through this bare-expression entry.
		call := values[i]
		for {
			call_node, call_ok := check_at(active, call)
			if !call_ok || call_node.kind != .Parenthesized_Expression {
				break
			}
			par_kids: [BODY_KIDS]syntax.Node_ID
			n := body_child_ids(active, call, par_kids[:])
			inner: syntax.Node_ID
			for j in 0..<n {
				part, part_ok := check_at(active, par_kids[j])
				if part_ok && part.kind != .Operator {
					if inner != 0 {
						inner = 0
						break
					}
					inner = par_kids[j]
				}
			}
			if inner == 0 {
				break
			}
			call = inner
		}
		if call_node, call_ok := check_at(active, call); call_ok && call_node.kind == .Call_Expression {
			before := state.msg_used
			check_attr_call_site(state, active, call, call_node.span)
			if state.error != .None {
				return false
			}
			if state.msg_used > before {
				walker.reported = true
			}
		}
		// Statement-position `or_else` must use its value, even
		// when the fallback diverges: pair-operand forms always
		// report unused, while lone boolean/pointer operands took
		// single-value failures are reported before folding above.
		if body_is_or_else(active, values[i]) && value.operand.type != 0 {
			target, target_ok := check_at(active, values[i])
			if !target_ok {
				return false
			}
			spelling, spelling_ok := check_node_text(state, target)
			if !spelling_ok {
				return false
			}
			found, unused_error := semantic.check_or_else_unused(target.span, spelling, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !body_fold_report(walker, found, unused_error) {
				return false
			}
			if !check_drain(state, found) {
				return false
			}
		}
	}
	complete = true
	return diverged
}

// Checks one defer statement: declarations never defer; calls and
// assignments check through the ordinary entries and conclude
// cleanly; bare values evaluate for findings, then report. Blocks,
// control statements, and anything else stay silent.
body_check_defer :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	node, node_ok := check_at(active, id)
	if !node_ok {
		return
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return
	}
	child: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		kind_node, kind_ok := check_at(active, kids[i])
		if !kind_ok {
			return
		}
		if kind_node.kind == .Operator {
			continue
		}
		if child != 0 {
			return
		}
		child = kids[i]
	}
	if child == 0 {
		return
	}
	child_node, child_ok := check_at(active, child)
	if !child_ok {
		return
	}
	if child_node.kind == .Attributed_Declaration {
		unwrapped, _ := body_unwrap_attr(active, child)
		child = unwrapped
		child_node, child_ok = check_at(active, child)
		if !child_ok {
			return
		}
	}
	// Deferred singles carry defer depth for `or_return` and
	// `or_branch` containment; blocks mirror it around their own
	// walk instead.
	state.or_defers += 1
	defer state.or_defers -= 1
	#partial switch child_node.kind {
	case .Local_Declaration, .Attributed_Declaration:
		found, defer_error := semantic.check_defer_declaration(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, defer_error) {
			return
		}
		if !check_drain(state, found) {
			return
		}
	case .Assignment_Statement:
		body_check_assign(walker, active, child)
		if walker.reported || walker.deferred || state.error != .None {
			complete = !walker.incomplete && !walker.deferred && state.error == .None
			return
		}
		body_defer_clean(walker, node.span)
	case .Expression_Statement:
		body_check_deferred_value(walker, active, node.span, child)
	case .Block_Statement:
		body_check_defer_block(walker, active, child)
	case:
		return
	}
	complete = true
}

// Reports one `return` inside a deferred block. The walk never
// diverges: returns cannot run inside defers.
body_check_defer_return :: proc(walker: ^Body_Walker, span: source.Span) {
	state := walker.state
	found, defer_error := semantic.check_defer_return(span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, defer_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
}

// Walks one deferred block: statements check in a child scope
// with loop and switch depth reset, so unlabeled branches answer
// misplaced, labeled branches report, and returns report. The
// block never completes or diverges the outer walk.
body_check_defer_block :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) {
	state := walker.state
	saved_loops := walker.loops
	saved_switches := walker.switches
	saved_or_loops := state.or_loops
	saved_or_switches := state.or_switches
	walker.loops = 0
	walker.switches = 0
	state.or_loops = 0
	state.or_switches = 0
	walker.defers += 1
	state.or_defers += 1
	_, ok := body_walk_branch(walker, active, id, false)
	walker.defers -= 1
	state.or_defers -= 1
	walker.loops = saved_loops
	walker.switches = saved_switches
	state.or_loops = saved_or_loops
	state.or_switches = saved_or_switches
	if state.error != .None {
		return
	}
	if !ok {
		walker.incomplete = true
		return
	}
}

// Concludes one defer statement with no findings.
body_defer_clean :: proc(walker: ^Body_Walker, span: source.Span) {
	state := walker.state
	found, defer_error := semantic.check_defer(false, "", span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, defer_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
}

// Checks one deferred value expression. Calls, unwrapped through
// parentheses, check through the ordinary entry and conclude
// cleanly; anything else evaluates for findings, then reports the
// unused expression. Evaluation failures skip the report.
body_check_deferred_value :: proc(walker: ^Body_Walker, active: []syntax.Node, defer_span: source.Span, id: syntax.Node_ID) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return
	}
	values: [BODY_KIDS]syntax.Node_ID
	value_count := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		if child.kind == .Operator {
			continue
		}
		items: [BODY_KIDS]syntax.Node_ID
		item_count := body_expr_ids(active, kids[i], items[:])
		if item_count <= 0 {
			return
		}
		for j := 0; j < item_count; j += 1 {
			if value_count >= BODY_KIDS {
				return
			}
			values[value_count] = items[j]
			value_count += 1
		}
	}
	if value_count == 0 {
		return
	}
	if value_count == 1 {
		call, call_ok := check_at(active, body_unwrap_value(active, values[0]))
		if call_ok && call.kind == .Call_Expression {
			body_check_expr(walker, active, id)
			if walker.reported || walker.deferred || state.error != .None {
				complete = !walker.incomplete && !walker.deferred && state.error == .None
				return
			}
			body_defer_clean(walker, defer_span)
			complete = true
			return
		}
	}
	spelling := ""
	span := source.Span{}
	for i := 0; i < value_count; i += 1 {
		value := body_eval_statement_value(walker, active, values[i])
		grouped_or_failure := value.poisoned && body_is_or_else(active, values[i]) && body_unwrap_value(active, values[i]) != values[i]
		invalid_or := body_is_or_else(active, values[i]) && (value.invalid_nil_operand || value.invalid_cast_type)
		if (value.invalid_or_fallback || value.or_statement_failed || grouped_or_failure || invalid_or) && !body_report_or_else_unused(walker, active, values[i], invalid_or) {return}
		if !body_fold_value(walker, value) {
			return
		}
		if value.single_or_statement {complete = true; return}
		target, target_ok := check_at(active, values[i])
		if !target_ok {
			return
		}
		text, text_ok := check_node_text(state, target)
		if !text_ok {
			return
		}
		if i == 0 {
			spelling = text
			span = target.span
		}
	}
	// Other deferred values report unused, even when the fallback diverges.
	found, defer_error := semantic.check_defer(true, spelling, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, defer_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
	complete = true
}

// Answers one value's innermost span start through parentheses,
// mirroring the evaluator's transparency. Malformed shapes keep
// the caller's start.
body_unwrap_value_start :: proc(active: []syntax.Node, id: syntax.Node_ID, start: u64) -> u64 {
	inner := body_unwrap_value(active, id)
	node, node_ok := check_at(active, inner)
	if !node_ok || (inner == id && node.kind == .Parenthesized_Expression) {return start}
	return node.span.start
}

// Answers one value's innermost node through parentheses,
// mirroring the evaluator's transparency. Malformed shapes keep
// the caller's node.
body_unwrap_value :: proc(active: []syntax.Node, id: syntax.Node_ID) -> syntax.Node_ID {
	current := id
	for {
		node, node_ok := check_at(active, current)
		if !node_ok {
			return id
		}
		if node.kind != .Parenthesized_Expression {
			return current
		}
		kids: [BODY_KIDS]syntax.Node_ID
		count := body_child_ids(active, current, kids[:])
		if count < 0 {
			return id
		}
		inner: syntax.Node_ID
		for i := 0; i < count; i += 1 {
			inner_node, inner_ok := check_at(active, kids[i])
			if !inner_ok {
				return id
			}
			if inner_node.kind == .Operator {
				continue
			}
			if inner != 0 {
				return id
			}
			inner = kids[i]
		}
		if inner == 0 {
			return id
		}
		current = inner
	}
}

// Opens one child block scope for branch checking. Scope failures
// are internal and abort the walk.
body_open_scope :: proc(walker: ^Body_Walker) -> bool {
	state := walker.state
	scope, scope_error := semantic.artifact_scope(state.artifact, walker.scope, .Block)
	if scope_error != .None || scope == 0 {
		state.error = .Artifact_Failure
		return false
	}
	walker.scope = scope
	return true
}

// Walks one branch body into a completion tree borrowing the
// walker's block storage. Blocks open a child scope unless leak
// keeps the enclosing one; do-bodies walk their single statement
// in one. Anything else fails so the caller keeps the unchecked
// path.
body_walk_branch :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, leak: bool) -> (stmts: []semantic.Body_Stmt, ok: bool) {
	state := walker.state
	node, node_ok := check_at(active, id)
	if !node_ok {
		return nil, false
	}
	if node.kind != .Block_Statement && node.kind != .Do_Body {
		return nil, false
	}
	saved_scope := walker.scope
	saved_declared := len(walker.declared)
	saved_diverged := walker.diverged
	saved_diverger := walker.diverger
	saved_branch := walker.diverge_branch
	saved_call := walker.diverge_call
	saved_dead := walker.dead
	walker.diverged = false
	walker.diverge_call = false
	walker.dead = false
	defer {
		if !leak {
			walker.scope = saved_scope
			state.scope = saved_scope
			if len(walker.declared) > saved_declared {
				resize(&walker.declared, saved_declared)
			}
		}
		walker.diverged = saved_diverged
		walker.diverger = saved_diverger
		walker.diverge_branch = saved_branch
		walker.diverge_call = saved_call
		walker.dead = saved_dead
	}
	if !leak {
		if !body_open_scope(walker) {
			return nil, false
		}
		state.scope = walker.scope
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return nil, false
	}
	values: [BODY_KIDS]syntax.Node_ID
	value_count := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return nil, false
		}
		if child.kind == .Operator || (node.kind == .Block_Statement && child.kind == .Empty_Statement) {
			continue
		}
		if value_count >= BODY_KIDS {
			return nil, false
		}
		values[value_count] = kids[i]
		value_count += 1
	}
	if node.kind == .Do_Body && value_count != 1 {
		return nil, false
	}
	if node.kind == .Block_Statement && walker.defers == 0 {
		body_hoist_consts(walker, active, id)
		if state.error != .None {return nil, false}
	}
	tree := make([]semantic.Body_Stmt, value_count, state.allocator)
	if value_count > 0 && tree == nil {
		state.error = .Capacity
		return nil, false
	}
	if append(&walker.blocks, tree) != 1 {
		if tree != nil {
			delete(tree, state.allocator)
		}
		state.error = .Capacity
		return nil, false
	}
	for i := 0; i < value_count; i += 1 {
		if !body_walk_single(walker, active, values[i], &tree[i], true, false) {
			return nil, false
		}
	}
	return tree, true
}

// Checks one `if` statement: the initializer declares in the
// statement scope, the condition answers check_if, and both
// branches walk for findings and completion. Anything outside
// plain initializers, value conditions, and block, do, or
// chained-conditional branches keeps the unchecked path.
body_check_if :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	stmt^ = semantic.Body_Stmt{kind = .Plain}
	node, node_ok := check_at(active, id)
	if !node_ok {
		return
	}
	if node.kind != .If_Statement {
		return
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return
	}
	initializer: syntax.Node_ID
	condition: syntax.Node_ID
	then_branch: syntax.Node_ID
	alternative: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		#partial switch child.kind {
		case .Operator:
		case .Condition:
			if condition != 0 {
				return
			}
			condition = kids[i]
		case .Block_Statement, .Do_Body, .If_Statement, .When_Statement:
			if child.kind == .Block_Statement || child.kind == .Do_Body {
				if then_branch == 0 {
					then_branch = kids[i]
				} else if alternative == 0 {
					alternative = kids[i]
				} else {
					return
				}
			} else if alternative == 0 {
				alternative = kids[i]
			} else {
				return
			}
		case:
			if initializer != 0 {
				return
			}
			initializer = kids[i]
		}
	}
	if condition == 0 || then_branch == 0 {
		return
	}
	saved_scope := walker.scope
	saved_declared := len(walker.declared)
	if !body_open_scope(walker) {
		return
	}
	state.scope = walker.scope
	done := false
	defer if !done {
		walker.scope = saved_scope
		state.scope = saved_scope
		if len(walker.declared) > saved_declared {
			resize(&walker.declared, saved_declared)
		}
	}
	if initializer != 0 {
		init_node, init_ok := check_at(active, initializer)
		if !init_ok {
			return
		}
		#partial switch init_node.kind {
		case .Local_Declaration, .Attributed_Declaration:
			body_check_local(walker, active, initializer)
		case .Assignment_Statement:
			body_check_assign(walker, active, initializer)
		case .Expression_Statement:
			body_check_expr(walker, active, initializer)
		case:
			return
		}
		if state.error != .None {
			return
		}
	}
	value := body_condition_value(walker, active, condition)
	if value == 0 {
		return
	}
	if !body_check_if_condition(walker, active, value) {
		return
	}
	then_body, then_ok := body_walk_branch(walker, active, then_branch, false)
	if state.error != .None {
		return
	}
	if !then_ok {
		return
	}
	else_body: []semantic.Body_Stmt
	if alternative != 0 {
		alt_node, alt_ok := check_at(active, alternative)
		if !alt_ok {
			return
		}
		if alt_node.kind == .If_Statement || alt_node.kind == .When_Statement {
			branch := make([]semantic.Body_Stmt, 1, state.allocator)
			if branch == nil {
				state.error = .Capacity
				return
			}
			if append(&walker.blocks, branch) != 1 {
				delete(branch, state.allocator)
				state.error = .Capacity
				return
			}
			if !body_walk_single(walker, active, alternative, &branch[0], true, false) {
				return
			}
			else_body = branch
		} else {
			branch, branch_ok := body_walk_branch(walker, active, alternative, false)
			if state.error != .None {
				return
			}
			if !branch_ok {
				return
			}
			else_body = branch
		}
	}
	stmt^ = semantic.Body_Stmt{kind = .If, then_body = then_body, else_body = else_body}
	walker.scope = saved_scope
	state.scope = saved_scope
	if len(walker.declared) > saved_declared {
		resize(&walker.declared, saved_declared)
	}
	done = true
	complete = true
}

// Checks one `when` statement: the condition answers check_when
// and folds to its branch. Only the taken branch walks, in the
// enclosing scope so its declarations stay visible; anything
// untaken stays unchecked. Anything outside a value condition
// and block, do, or chained-conditional branches keeps the
// unchecked path.
body_check_when :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	stmt^ = semantic.Body_Stmt{kind = .Plain}
	node, node_ok := check_at(active, id)
	if !node_ok {
		return
	}
	if node.kind != .When_Statement {
		return
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return
	}
	condition: syntax.Node_ID
	then_branch: syntax.Node_ID
	alternative: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		#partial switch child.kind {
		case .Operator:
		case .Condition:
			if condition != 0 {
				return
			}
			condition = kids[i]
		case .Block_Statement, .Do_Body:
			if then_branch == 0 {
				then_branch = kids[i]
			} else if alternative == 0 {
				alternative = kids[i]
			} else {
				return
			}
		case .If_Statement, .When_Statement:
			if alternative == 0 {
				alternative = kids[i]
			} else {
				return
			}
		case:
			return
		}
	}
	if condition == 0 || then_branch == 0 {
		return
	}
	value := body_condition_value(walker, active, condition)
	if value == 0 {
		return
	}
	evaluated := check_eval(state, value, walker.scratch)
	if !body_fold_value(walker, evaluated) {
		return
	}
	value_node, value_ok := check_at(active, value)
	if !value_ok {
		return
	}
	found, when_error := semantic.check_when(state.artifact, evaluated.operand, value_node.span, state.description, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, when_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
	taken, taken_error := semantic.check_when_taken(state.artifact, evaluated.operand, state.description)
	if taken_error != .None {
		return
	}
	if taken == .Unknown {
		return
	}
	take_then := taken == .True
	branch_id := then_branch
	if !take_then {
		if alternative == 0 {
			stmt^ = semantic.Body_Stmt{kind = .When, taken = taken}
			complete = true
			return
		}
		branch_id = alternative
	}
	branch_node, branch_ok := check_at(active, branch_id)
	if !branch_ok {
		return
	}
	taken_body: []semantic.Body_Stmt
	if branch_node.kind == .If_Statement || branch_node.kind == .When_Statement {
		chain := make([]semantic.Body_Stmt, 1, state.allocator)
		if chain == nil {
			state.error = .Capacity
			return
		}
		if append(&walker.blocks, chain) != 1 {
			delete(chain, state.allocator)
			state.error = .Capacity
			return
		}
		if !body_walk_single(walker, active, branch_id, &chain[0], true, false) {
			return
		}
		taken_body = chain
	} else {
		walked, walked_ok := body_walk_branch(walker, active, branch_id, true)
		if state.error != .None {
			return
		}
		if !walked_ok {
			return
		}
		taken_body = walked
	}
	if take_then {
		stmt^ = semantic.Body_Stmt{kind = .When, taken = taken, then_body = taken_body}
	} else {
		stmt^ = semantic.Body_Stmt{kind = .When, taken = taken, else_body = taken_body}
	}
	complete = true
}

// Checks one labeled statement: declares the label, then walks
// the attached loop, switch, conditional, or block with the label
// pushed. A labeled block walks in a child scope and never
// diverges the outer walk. Blank labels report without declaring
// or walking. Repeated labels report at the second declaration.
// Anything outside label declarations on plain shapes keeps the
// unchecked path.
body_check_labeled :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	stmt^ = semantic.Body_Stmt{kind = .Plain}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count != 2 {
		return
	}
	declaration, declaration_ok := check_at(active, kids[0])
	if !declaration_ok || declaration.kind != .Label_Declaration {
		return
	}
	inner, inner_ok := check_at(active, kids[1])
	if !inner_ok {
		return
	}
	target: semantic.Label_Target = .None
	inner_is_block := inner.kind == .Block_Statement
	#partial switch inner.kind {
	case .For_Statement, .Range_For_Statement:
		target = .Loop
	case .Switch_Statement, .Type_Switch_Statement:
		target = .Switch
	case .If_Statement, .When_Statement, .Block_Statement:
		target = .Other
	case:
		return
	}
	name_kids: [BODY_KIDS]syntax.Node_ID
	name_count := body_child_ids(active, kids[0], name_kids[:])
	if name_count < 0 {
		return
	}
	name: syntax.Node_ID
	for i := 0; i < name_count; i += 1 {
		child, child_ok := check_at(active, name_kids[i])
		if !child_ok {
			return
		}
		if child.kind == .Name {
			if name != 0 {
				return
			}
			name = name_kids[i]
		}
	}
	if name == 0 {
		return
	}
	name_node, name_ok := check_at(active, name)
	if !name_ok {
		return
	}
	label, text_ok := check_node_text(state, name_node)
	if !text_ok || len(label) == 0 {
		return
	}
	// A blank label declaration reports without declaring or
	// walking: only the first blank label reports, so a second
	// declaration stays silent. The blank name is remembered in
	// the procedure label names, which the duplicate scan below
	// never reaches for blank labels.
	if label == "_" {
		for seen in walker.label_names[:] {
			if seen == "_" {
				complete = true
				return
			}
		}
		found, blank_error := semantic.check_blank_label(name_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, blank_error) {
			return
		}
		if !check_drain(state, found) {
			return
		}
		if append(&walker.label_names, label) != 1 {
			state.error = .Capacity
			return
		}
		return
	}
	for seen in walker.label_names[:] {
		if seen == label {
			found, label_error := semantic.check_duplicate_label(label, name_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !body_fold_report(walker, found, label_error) {
				return
			}
			if !check_drain(state, found) {
				return
			}
			break
		}
	}
	if append(&walker.label_names, label) != 1 {
		state.error = .Capacity
		return
	}
	pushed := Body_Label{name = label, target = target}
	if append(&walker.labels, pushed) != 1 {
		state.error = .Capacity
		return
	}
	// A labeled block walks in a child scope, so its declarations
	// stay inside. The branch walk restores the diverged and dead
	// flags on return, so no branch, return, or call inside the
	// block ever diverges the outer walk: statements after the
	// block always run again.
	if inner_is_block {
		_, block_ok := body_walk_branch(walker, active, kids[1], false)
		pop(&walker.labels)
		if state.error != .None {
			return
		}
		if !block_ok {
			return
		}
		complete = true
		return
	}
	inner_ok = body_walk_single(walker, active, kids[1], stmt, true, false)
	pop(&walker.labels)
	if state.error != .None {
		return
	}
	if !inner_ok {
		return
	}
	complete = true
}

// Checks one branch statement: unlabeled breaks and continues
// answer placement from the loop and case depth and diverge on
// success; labeled breaks and continues resolve against the
// enclosing labels, then scope names, and diverge on success;
// anything else stays silent after reporting.
body_check_branch :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, is_last: bool) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	node, node_ok := check_at(active, id)
	if !node_ok {
		return
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return
	}
	operator: syntax.Node_ID
	label: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		if child.kind == .Operator {
			if operator != 0 {
				return
			}
			operator = kids[i]
		} else if child.kind == .Name {
			if label != 0 {
				return
			}
			label = kids[i]
		} else {
			return
		}
	}
	if operator == 0 {
		return
	}
	op_node, op_ok := check_at(active, operator)
	if !op_ok {
		return
	}
	op_text, text_ok := check_node_text(state, op_node)
	if !text_ok {
		return
	}
	kind: semantic.Branch_Kind = .Invalid
	switch op_text {
	case "break":
		kind = .Break
	case "continue":
		kind = .Continue
	case "fallthrough":
		kind = .Fallthrough
	case:
		return
	}
	if kind == .Invalid {
		return
	}
	if label != 0 {
		body_check_labeled_branch(walker, active, label, kind, node.span)
		complete = true
		return
	}
	// Unlabeled `break` and `continue` directly inside `#unroll`
	// cannot exit the inline loop: they report the inline
	// restriction without diverging, while labeled branches
	// resolve normally above.
	if (kind == .Break || kind == .Continue) && walker.inline_loops > 0 {
		point := source.Span{node.span.file, node.span.start, node.span.start}
		found, inline_error := semantic.check_inline_branch(kind, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, inline_error) {
			return
		}
		if !check_drain(state, found) {
			return
		}
		complete = true
		return
	}
	// `fallthrough` never runs inside a type switch: it reports
	// zero-width at the start of the branch, matching the
	// reference span.
	if kind == .Fallthrough && walker.type_switches > 0 {
		point := source.Span{node.span.file, node.span.start, node.span.start}
		if point.end < point.start {
			return
		}
		found, fall_error := semantic.check_type_switch_fallthrough(point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, fall_error) {
			return
		}
		if !check_drain(state, found) {
			return
		}
		complete = true
		return
	}
	found, branch_error := semantic.check_branch(kind, walker.loops > 0, walker.switches > 0, is_last, node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, branch_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
	if found == 0 {
		body_note_diverged(walker, node.span, kind)
	}
	complete = true
}

// Checks one labeled branch: the name resolves against the
// enclosing labels first, then scope names. A resolved label
// answers the semantic labeled-branch entry; an unresolved name
// reports through the ordinary use entry when undeclared, or the
// not-a-label entry when declared. Clean branches diverge.
body_check_labeled_branch :: proc(walker: ^Body_Walker, active: []syntax.Node, label: syntax.Node_ID, kind: semantic.Branch_Kind, span: source.Span) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	name_node, name_ok := check_at(active, label)
	if !name_ok {
		return
	}
	name, text_ok := check_node_text(state, name_node)
	if !text_ok || len(name) == 0 {
		return
	}
	if kind != .Break && kind != .Continue {
		return
	}
	if name == "_" {
		found, blank_error := semantic.check_blank_branch(name_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, blank_error) {
			return
		}
		if !check_drain(state, found) {
			return
		}
		complete = true
		return
	}
	target: semantic.Label_Target = .None
	for i := len(walker.labels) - 1; i >= 0; i -= 1 {
		if walker.labels[i].name == name {
			target = walker.labels[i].target
			break
		}
	}
	if target == .None {
		symbol, lookup_error := semantic.lookup_name(state.artifact, walker.scope, name)
		if lookup_error == .Unresolved || (lookup_error == .None && symbol == 0) {
			if check_select_pending(state, name) {
				walker.deferred = true
				return
			}
			body_report_use(walker, name, name_node.span)
			if state.error != .None {
				return
			}
			// Unresolved branches still diverge: later statements
			// report unreachable exactly like resolved ones.
			body_note_diverged(walker, span, kind)
			complete = true
			return
		}
		if lookup_error != .None {
			state.error = .Artifact_Failure
			return
		}
	}
	found, branch_error := semantic.check_labeled_branch(kind, name, target, target == .None, walker.defers > 0, name_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, branch_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
	if found == 0 {
		body_note_diverged(walker, span, kind)
	}
	complete = true
}

// Checks one `for` statement: the header declares in the loop
// scope in source order, the body walks one deeper, and only
// unconditional loops inherit completion. Anything outside plain
// headers and block or do bodies keeps the unchecked path.
// Checks one `#unroll` loop: the optional single amount must be a
// constant integer of at least one then the header checks like a
// `for` header. The body walks without holding loop depth under an
// inline marker, so unlabeled `break` and `continue` report the
// inline restriction while labeled branches resolve to enclosing
// labels. Argument, header, and body findings all report; only
// tool failures abort the walk.
@(private="package")
body_check_unroll :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt) {
	state := walker.state
	stmt^ = semantic.Body_Stmt{kind = .Plain}
	node, node_ok := check_at(active, id)
	if !node_ok || node.kind != .Unroll_For_Statement {
		return
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return
	}
	arguments: syntax.Node_ID
	bindings: syntax.Node_ID
	input: syntax.Node_ID
	body: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		if child.kind == .Operator {
			continue
		}
		if child.kind == .Name {
			if text, text_ok := check_node_text(state, child); !text_ok || text != "unroll" {
				return
			}
			continue
		}
		#partial switch child.kind {
		case .Argument_List:
			if arguments != 0 {
				return
			}
			arguments = kids[i]
		case .Name_List:
			if bindings != 0 {
				return
			}
			bindings = kids[i]
		case .Block_Statement, .Do_Body:
			if body != 0 {
				return
			}
			body = kids[i]
		case:
			if input != 0 {
				return
			}
			input = kids[i]
		}
	}
	if body == 0 || input == 0 {
		return
	}
	if arguments != 0 && !body_check_unroll_arguments(walker, active, arguments) {
		return
	}
	if state.error != .None {
		return
	}
	saved_scope := walker.scope
	saved_declared := len(walker.declared)
	if !body_open_scope(walker) {
		return
	}
	state.scope = walker.scope
	done := false
	defer if !done {
		walker.scope = saved_scope
		state.scope = saved_scope
		if len(walker.declared) > saved_declared {
			resize(&walker.declared, saved_declared)
		}
	}
	if bindings != 0 {
		list_kids: [BODY_KIDS]syntax.Node_ID
		list_count := body_child_ids(active, bindings, list_kids[:])
		if list_count <= 0 {
			return
		}
		if !body_check_iteration_names(walker, active, input, list_kids[:], list_count, true) {
			return
		}
	} else if !body_check_unroll_input(walker, active, input) {
		return
	}
	walker.inline_loops += 1
	state.or_inline += 1
	tree, tree_ok := body_walk_branch(walker, active, body, false)
	walker.inline_loops -= 1
	state.or_inline -= 1
	if state.error != .None {
		return
	}
	if !tree_ok {
		return
	}
	stmt^ = semantic.Body_Stmt{kind = .Loop, loop_body = tree, infinite = false}
	walker.scope = saved_scope
	state.scope = saved_scope
	if len(walker.declared) > saved_declared {
		resize(&walker.declared, saved_declared)
	}
	done = true
}

// Validates one `#unroll` argument list: at most one positional
// amount, which must be a constant integer of at least one. Named
// arguments report as unsupported. Every finding reports and the
// loop still walks; only tool failures abort.
@(private="package")
body_check_unroll_arguments :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) -> bool {
	state := walker.state
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return false
	}
	args: [BODY_KIDS]syntax.Node_ID
	arg_count := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return false
		}
		if child.kind == .Operator {
			continue
		}
		if arg_count >= BODY_KIDS {
			return false
		}
		args[arg_count] = kids[i]
		arg_count += 1
	}
	if arg_count == 0 {
		return true
	}
	if arg_count > 1 {
		second, second_ok := check_at(active, args[1])
		if !second_ok {
			return false
		}
		found, arity_error := semantic.check_unroll_arity(second.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, arity_error) {
			return false
		}
		if !check_drain(state, found) {
			return false
		}
		return true
	}
	first, first_ok := check_at(active, args[0])
	if !first_ok {
		return false
	}
	if first.kind == .Named_Argument {
		found, named_error := semantic.check_unroll_named(first.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, named_error) {
			return false
		}
		if !check_drain(state, found) {
			return false
		}
		return true
	}
	value_kids: [BODY_KIDS]syntax.Node_ID
	if body_expr_ids(active, args[0], value_kids[:]) != 1 {
		return false
	}
	evaluated := check_eval(state, value_kids[0], walker.scratch)
	if !evaluated.ok {
		return false
	}
	if evaluated.deferred {
		walker.deferred = true
		return false
	}
	if evaluated.poisoned {
		walker.reported = true
		return true
	}
	arg_node, arg_ok := check_at(active, value_kids[0])
	if !arg_ok {
		return false
	}
	found, amount_error := semantic.check_unroll_amount_value(state.artifact, evaluated.operand, evaluated.spelling, arg_node.span, state.description, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, amount_error) {
		return false
	}
	if !check_drain(state, found) {
		return false
	}
	return true
}

// Evaluates one binding-less `#unroll` input for findings without
// declaring names. Deferred and poisoned inputs follow the shared
// header rules; only tool failures abort.
@(private="package")
body_check_unroll_input :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) -> bool {
	state := walker.state
	value_kids: [BODY_KIDS]syntax.Node_ID
	if body_expr_ids(active, id, value_kids[:]) != 1 {
		return false
	}
	evaluated := check_eval(state, value_kids[0], walker.scratch)
	if !evaluated.ok {
		return false
	}
	if evaluated.deferred {
		walker.deferred = true
		return false
	}
	if evaluated.poisoned {
		walker.reported = true
	}
	return true
}

body_check_for :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	stmt^ = semantic.Body_Stmt{kind = .Plain}
	node, node_ok := check_at(active, id)
	if !node_ok {
		return
	}
	if node.kind != .For_Statement && node.kind != .Range_For_Statement {
		return
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return
	}
	initializer: syntax.Node_ID
	condition: syntax.Node_ID
	post: syntax.Node_ID
	iteration: syntax.Node_ID
	body: syntax.Node_ID
	seps := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		if child.kind == .Operator {
			if text, text_ok := check_node_text(state, child); text_ok && text == ";" {
				seps += 1
			}
			continue
		}
		#partial switch child.kind {
		case .Condition:
			if condition != 0 {
				return
			}
			condition = kids[i]
		case .Iteration_Clause:
			if iteration != 0 {
				return
			}
			iteration = kids[i]
		case .Block_Statement, .Do_Body:
			if body != 0 {
				return
			}
			body = kids[i]
		case:
			// Post clauses arrive with two separators behind them;
			// only a fourth section stays malformed.
			if iteration != 0 || seps > 2 {
				return
			}
			if seps == 0 {
				if initializer != 0 {
					return
				}
				initializer = kids[i]
			} else {
				if post != 0 {
					return
				}
				post = kids[i]
			}
		}
	}
	if body == 0 {
		return
	}
	saved_scope := walker.scope
	saved_declared := len(walker.declared)
	if !body_open_scope(walker) {
		return
	}
	state.scope = walker.scope
	done := false
	defer if !done {
		walker.scope = saved_scope
		state.scope = saved_scope
		if len(walker.declared) > saved_declared {
			resize(&walker.declared, saved_declared)
		}
	}
	if iteration != 0 {
		if condition != 0 || post != 0 {
			return
		}
		if initializer != 0 {
			init_node, init_ok := check_at(active, initializer)
			if !init_ok {
				return
			}
			#partial switch init_node.kind {
			case .Local_Declaration, .Attributed_Declaration:
				body_check_local(walker, active, initializer)
			case .Assignment_Statement:
				body_check_assign(walker, active, initializer)
			case .Expression_Statement:
				body_check_expr(walker, active, initializer)
			case:
				return
			}
			if state.error != .None {
				return
			}
		}
		if !body_check_iteration(walker, active, iteration) {
			return
		}
	} else {
		if initializer != 0 {
			init_node, init_ok := check_at(active, initializer)
			if !init_ok {
				return
			}
			#partial switch init_node.kind {
			case .Local_Declaration, .Attributed_Declaration:
				body_check_local(walker, active, initializer)
			case .Assignment_Statement:
				body_check_assign(walker, active, initializer)
			case .Expression_Statement:
				body_check_expr(walker, active, initializer)
			case:
				return
			}
			if state.error != .None {
				return
			}
		}
		if condition != 0 {
			value := body_condition_value(walker, active, condition)
			if value == 0 {
				return
			}
			if !body_check_for_condition(walker, active, value) {
				return
			}
		}
		if post != 0 {
			post_node, post_ok := check_at(active, post)
			if !post_ok {
				return
			}
			// Post statements must be simple: declarations report
			// here while anything else keeps its own path.
			if post_node.kind == .Local_Declaration || post_node.kind == .Attributed_Declaration {
				found, post_error := semantic.check_for_post(post_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !body_fold_report(walker, found, post_error) {
					return
				}
				if !check_drain(state, found) {
					return
				}
				return
			}
			#partial switch post_node.kind {
			case .Assignment_Statement:
				body_check_assign(walker, active, post)
			case .Expression_Statement:
				body_check_expr(walker, active, post)
			case:
				return
			}
			if state.error != .None {
				return
			}
		}
	}
	walker.loops += 1
	state.or_loops += 1
	tree, tree_ok := body_walk_branch(walker, active, body, false)
	walker.loops -= 1
	state.or_loops -= 1
	if state.error != .None {
		return
	}
	if !tree_ok {
		return
	}
	stmt^ = semantic.Body_Stmt{kind = .Loop, loop_body = tree, infinite = condition == 0 && iteration == 0}
	walker.scope = saved_scope
	state.scope = saved_scope
	if len(walker.declared) > saved_declared {
		resize(&walker.declared, saved_declared)
	}
	done = true
	complete = true
}

// Checks one `for` condition value through check_for_cond at the
// value span. Evaluation failures skip the statement; deferred
// and poisoned values conclude it.
body_check_for_condition :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) -> bool {
	state := walker.state
	evaluated := check_eval(state, id, walker.scratch)
	if !body_fold_value(walker, evaluated) {
		return false
	}
	value_node, value_ok := check_at(active, id)
	if !value_ok {
		return false
	}
	if !check_gate_call_value(state, &evaluated, value_node.span) {
		return false
	}
	if evaluated.gated {
		return true
	}
	found, cond_error := semantic.check_for_cond(state.artifact, evaluated.operand, value_node.span, state.description, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, cond_error) {
		return false
	}
	if !check_drain(state, found) {
		return false
	}
	return true
}

// Checks one range header: evaluates the iterable, answers the
// loop variables through check_for_in, and declares the bound
// ones. Unbound names stay undeclared so their uses report.
body_check_iteration :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) -> bool {
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return false
	}
	bindings: syntax.Node_ID
	iterable: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return false
		}
		if child.kind == .Operator {
			continue
		}
		if bindings == 0 {
			bindings = kids[i]
		} else if iterable == 0 {
			iterable = kids[i]
		} else {
			return false
		}
	}
	if bindings == 0 || iterable == 0 {
		return false
	}
	return body_check_iteration_operands(walker, active, bindings, iterable)
}

// Checks iteration bindings against one iterable expression: names
// resolve through the shared header entry while ranges take the
// constant-bound path. Shared by `for` and `#unroll` headers so
// both classify identically.
@(private="package")
body_check_iteration_operands :: proc(walker: ^Body_Walker, active: []syntax.Node, bindings, iterable: syntax.Node_ID) -> bool {
	name_kids: [BODY_KIDS]syntax.Node_ID
	name_count := body_expr_ids(active, bindings, name_kids[:])
	if name_count <= 0 {
		return false
	}
	return body_check_iteration_names(walker, active, iterable, name_kids[:], name_count, false)
}

// Checks resolved iteration names against one iterable expression.
// Binding lists arrive pre-flattened: `for` headers contribute
// clause names while `#unroll` headers contribute `Name_List`
// children, so both classify identically below. The unroll flag
// restricts inputs to unrollable kinds; bit-set binding arity
// stays a `for`-only rule.
@(private="package")
body_check_iteration_names :: proc(walker: ^Body_Walker, active: []syntax.Node, iterable: syntax.Node_ID, name_kids: []syntax.Node_ID, name_count: int, unroll: bool) -> bool {
	state := walker.state
	names: [BODY_KIDS]string
	spans: [BODY_KIDS]source.Span
	for i := 0; i < name_count; i += 1 {
		name_node, name_ok := check_at(active, name_kids[i])
		if !name_ok || (name_node.kind != .Identifier_Expression && name_node.kind != .Name) {
			return false
		}
		name_text, text_ok := check_node_text(state, name_node)
		if !text_ok || len(name_text) == 0 {
			return false
		}
		names[i] = name_text
		spans[i] = name_node.span
	}
	range_node, range_node_ok := check_at(active, iterable)
	if !range_node_ok {
		return false
	}
	if range_node.kind == .Range_Expression {
		// Ranges iterate forward only, but the restriction
		// reports only over a clean header: header findings
		// suppress it while bindings and the body still walk.
		if !walker.reverse {
			return body_check_range_header(walker, active, iterable, names[:name_count], spans[:name_count])
		}
		was_reported := walker.reported
		was_deferred := walker.deferred
		header_ok := body_check_range_header(walker, active, iterable, names[:name_count], spans[:name_count])
		if state.error != .None {
			return false
		}
		if walker.reported != was_reported || walker.deferred != was_deferred {
			return header_ok
		}
		range_found, range_error := semantic.check_reverse_range(walker.reverse_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, range_found, range_error) {
			return false
		}
		if !check_drain(state, range_found) {
			return false
		}
		return header_ok
	}
	value_kids: [BODY_KIDS]syntax.Node_ID
	if body_expr_ids(active, iterable, value_kids[:]) != 1 {
		return false
	}
	evaluated := check_eval(state, value_kids[0], walker.scratch)
	if !evaluated.ok {
		return false
	}
	if evaluated.deferred {
		walker.deferred = true
		return false
	}
	if evaluated.poisoned {
		walker.reported = true
		return true
	}
	iterable_node, iterable_ok := check_at(active, value_kids[0])
	if !iterable_ok {
		return false
	}
	// Header diagnostics strip parentheses: the reference quotes
	// the unwrapped input for spans and spellings while evaluation
	// keeps its own paren-transparent semantics.
	unwrapped := body_unwrap_value(active, value_kids[0])
	if unwrapped != value_kids[0] {
		stripped, stripped_ok := check_at(active, unwrapped)
		if !stripped_ok {
			return false
		}
		iterable_node = stripped
	}
	iter_spelling, iter_spelling_ok := check_node_text(state, iterable_node)
	if !iter_spelling_ok || len(iter_spelling) == 0 {
		return false
	}
	// The stripped spelling answers every header diagnostic below;
	// the evaluated operand keeps its own semantics.
	evaluated.spelling = iter_spelling
	// Types never iterate as values: only enum types iterate
	// their values through the normal entry below. Anything else
	// reports at the input and aborts, so the finding leads and
	// the body is skipped.
	if evaluated.is_type && !body_type_iterates(state, evaluated.operand.type) {
		found, type_error := semantic.check_for_type_lit(state.artifact, evaluated.operand.type, iterable_node.span, state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if type_error == .Exhausted {
			state.error = .Capacity
			return false
		}
		if type_error != .None {
			state.error = .Artifact_Failure
			return false
		}
		if found == 0 {
			return false
		}
		if !check_drain(state, found) {
			return false
		}
		walker.reported = true
		return false
	}
	if evaluated.call_proc != 0 && !evaluated.gated && len(evaluated.spelling) > 0 {
		made, made_ok := check_call_result_count(state, evaluated.call_proc)
		if !made_ok {
			return false
		}
		if made == 0 {
			if !evaluated.call_binding_failed {
				if !check_report_void_use(state, iterable_node.span, evaluated.spelling) {
					return false
				}
			}
			evaluated.gated = true
		}
	}
	if evaluated.gated {
		// Unroll headers with gated inputs skip the body: the
		// gate already reported.
		if unroll {
			walker.reported = true
			return false
		}
		if evaluated.operand.type != 0 {
			if name_count > 1 {
				found, max_error := semantic.check_loop_max_names(1, name_count, spans[1], state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !body_fold_report(walker, found, max_error) {
					return false
				}
				if !check_drain(state, found) {
					return false
				}
			}
			for i := 0; i < name_count; i += 1 {
				if names[i] == "_" {
					continue
				}
				if !body_declare_name(walker, names[i], spans[i], evaluated.operand.type) {
					return false
				}
				if !check_mark_unaddressable(state, walker.scope, names[i], body_loop_mark(state, evaluated)) {
					return false
				}
			}
		}
		return true
	}
	if check_is_multi_call(state, evaluated) {
		if unroll {
			// Unroll headers never splat: multi-result calls
			// take the single-value shape and skip the body.
			made, made_ok := check_call_result_count(state, evaluated.call_proc)
			if !made_ok {
				return false
			}
			if !check_report_multi_use(state, iterable_node.span, evaluated.spelling, made) {
				return false
			}
			walker.reported = true
			return false
		}
		return body_check_splat_header(walker, names[:name_count], spans[:name_count], evaluated, iterable_node.span)
	}
	// `#unroll` inputs restrict to arrays, strings, and enums: other
	// kinds report at the input, then header checking continues so
	// names still declare and bodies still walk.
	unroll_reported := false
	if unroll {
		unroll_found, unroll_error := semantic.check_unroll_iterable(state.artifact, evaluated.operand, iterable_node.span, evaluated.spelling, state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, unroll_found, unroll_error) {
			return false
		}
		if !check_drain(state, unroll_found) {
			return false
		}
		unroll_reported = unroll_found > 0
	}
	// Bit-set headers take at most one binding: further names report
	// at the second name and stay undeclared, so later uses report
	// through the ordinary entry. `#unroll` headers skip this: the
	// unroll restriction above already reported.
	header_count := name_count
	header_extra := source.Span{}
	if name_count > 2 {
		header_extra = spans[2]
	}
	if !unroll && name_count > 1 && check_bit_set_iter(state, evaluated.operand.type) {
		max_found, max_error := semantic.check_loop_max_names(1, name_count, spans[1], state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, max_found, max_error) {
			return false
		}
		if !check_drain(state, max_found) {
			return false
		}
		header_count = 1
		header_extra = {}
	}
	types: [2]semantic.Type_ID
	found, iter_error := semantic.check_for_in(state.artifact, evaluated.operand, iterable_node.span, evaluated.spelling, header_count, header_extra, state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], types[:])
	if !body_fold_report(walker, found, iter_error) {
		return false
	}
	if unroll && unroll_reported {
		// A `for`-invalid input stops the unroll header: the
		// normal findings drop unreported, names stay
		// undeclared, and the body is skipped. `for`-valid
		// inputs continue below so names declare and bodies
		// walk.
		if found > 0 || iter_error != .None {
			return false
		}
	} else if !check_drain(state, found) {
		return false
	}
	// A lone binding that names a visible variable whose type
	// matches the membership-test operand is ambiguous with a
	// membership test: the reference rejects it while mismatched
	// types, constants, and all other iterables shadow silently.
	// Inline and unroll loops never report it.
	if found == 0 && name_count == 1 && names[0] != "_" && state.or_inline == 0 && !unroll {
		body_check_shadow_binding(walker, names[0], spans[0], evaluated)
		if state.error != .None {
			return false
		}
	}
	// A reversed loop refuses map iterables at the `for` keyword;
	// every other iterable walks exactly as without `#reverse`.
	if walker.reverse {
		map_found, map_error := semantic.check_reverse_iterable(state.artifact, evaluated.operand.type, walker.reverse_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, map_found, map_error) {
			return false
		}
		if !check_drain(state, map_found) {
			return false
		}
	}
	bound := header_count if header_count < 2 else 2
	for i := 0; i < bound; i += 1 {
		if names[i] == "_" || types[i] == 0 {
			continue
		}
		if !body_declare_name(walker, names[i], spans[i], types[i]) {
			return false
		}
		if !check_mark_unaddressable(state, walker.scope, names[i], body_loop_mark(state, evaluated)) {
			return false
		}
	}
	return true
}

// Checks one numeric-range header: both bounds evaluate with the
// compound gate, and clean bounds declare integer names. Gated or
// poisoned bounds leave names undeclared while the body still
// walks. Anything else fails so the caller keeps the unchecked
// path.
body_check_range_header :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, names: []string, spans: []source.Span) -> bool {
	state := walker.state
	bounds: [2]syntax.Node_ID
	if check_operands(state, id, bounds[:]) != 2 {
		return false
	}
	for b := 0; b < 2; b += 1 {
		bound := check_eval(state, bounds[b], walker.scratch)
		if !bound.ok {
			return false
		}
		if bound.deferred {
			walker.deferred = true
			return false
		}
		if bound.poisoned {
			walker.reported = true
			return true
		}
		bound_node, bound_ok := check_at(active, bounds[b])
		if !bound_ok {
			return false
		}
		if !check_gate_compound_value(state, &bound, bound_node.span) {
			return false
		}
		if bound.gated {
			return true
		}
	}
	index, index_error := semantic.artifact_integer(state.artifact, true, 0)
	if index_error != .None || index == 0 {
		return true
	}
	if len(names) > 2 {
		found, max_error := semantic.check_loop_max_names(2, len(names), spans[2], state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, max_error) {
			return false
		}
		if !check_drain(state, found) {
			return false
		}
	}
	bound_count := len(names) if len(names) < 2 else 2
	for i := 0; i < bound_count; i += 1 {
		if names[i] == "_" {
			continue
		}
		if !body_declare_name(walker, names[i], spans[i], index) {
			return false
		}
		if !check_mark_unaddressable(state, walker.scope, names[i], .Loop_Plain) {
			return false
		}
	}
	return true
}

// Answers the loop-variable mark for one evaluated iterable
// value: strings get rune notes, maps get key notes, arrays,
// slices, and pointers get value notes, and anything else stays
// plain. An untyped string constant still iterates runes, so it
// marks like a string. Unknown shapes fail closed to plain
// rejection notes.
@(private="package", require_results)
body_loop_mark :: proc(state: ^Check_State, value: Check_Value) -> Address_Mark {
	id := value.operand.type
	if id == 0 {
		if value.operand.constant != 0 {
			if info, info_error := semantic.constant_info(state.artifact, value.operand.constant); info_error == .None && info.kind == .String {
				return .Loop_String
			}
		}
		return .Loop_Plain
	}
	current, identity_error := semantic.type_identity(state.artifact, id)
	if identity_error != .None || current == 0 {
		return .Loop_Plain
	}
	for _ in 0..=64 {
		info, info_error := semantic.type_info(state.artifact, current)
		if info_error != .None {
			return .Loop_Plain
		}
		#partial switch info.kind {
		case .String:
			return .Loop_String
		case .Map:
			return .Loop_Map
		case .Array, .Slice, .Pointer:
			return .Loop_Iterable
		case .Distinct:
			if info.elem_a == 0 {
				return .Loop_Plain
			}
			current = info.elem_a
		case:
			return .Loop_Plain
		}
	}
	return .Loop_Plain
}

// Answers whether one splat iterable's final result is boolean,
// failing closed on tool failure so callers stay silent.
body_splat_final_bool :: proc(walker: ^Body_Walker, last: semantic.Type_ID) -> (is_bool, ok: bool) {
	state := walker.state
	boolean, boolean_error := semantic.artifact_type(state.artifact, .Boolean)
	if boolean_error != .None || boolean == 0 {
		return false, false
	}
	equal, equal_error := semantic.types_equal(state.artifact, last, boolean)
	if equal_error != .None {
		return false, false
	}
	return equal, true
}

// Checks one for-in header over a multi-result call: one name
// takes the first result behind a boolean final, several names
// take leading results behind matching counts, and count
// mismatches still bind what fits. Final-type failures leave
// names undeclared while the body still walks.
body_check_splat_header :: proc(walker: ^Body_Walker, names: []string, spans: []source.Span, value: Check_Value, span: source.Span) -> bool {
	state := walker.state
	made, made_ok := check_call_result_count(state, value.call_proc)
	if !made_ok || made <= 1 {
		return true
	}
	results := make([]semantic.Type_ID, made, walker.scratch)
	if results == nil {
		state.error = .Capacity
		return false
	}
	filled, fill_error := semantic.proc_result_types(state.artifact, value.call_proc, results)
	if fill_error != .None || filled != made {
		return true
	}
	if len(names) == 1 {
		final_bool, final_ok := body_splat_final_bool(walker, results[made-1])
		if !final_ok {
			return true
		}
		if !final_bool {
			found, final_error := semantic.check_loop_final_bool(state.artifact, span, made, results[made-1], state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !body_fold_report(walker, found, final_error) {
				return false
			}
			if !check_drain(state, found) {
				return false
			}
			return true
		}
		if names[0] != "_" {
			if !body_declare_name(walker, names[0], spans[0], results[0]) {
				return false
			}
		}
		return true
	}
	if made != len(names) + 1 {
		found, max_error := semantic.check_loop_max_names(len(names) - 1, len(names), spans[len(names)-1], state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, max_error) {
			return false
		}
		if !check_drain(state, found) {
			return false
		}
		rhs_found, rhs_error := semantic.check_loop_splat_rhs(state.artifact, span, len(names) + 1, results, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, rhs_found, rhs_error) {
			return false
		}
		if !check_drain(state, rhs_found) {
			return false
		}
		kept := len(names) if len(names) < made else made
		for i := 0; i < kept; i += 1 {
			if names[i] == "_" {
				continue
			}
			if !body_declare_name(walker, names[i], spans[i], results[i]) {
				return false
			}
		}
		return true
	}
	final_bool, final_ok := body_splat_final_bool(walker, results[made-1])
	if !final_ok {
		return true
	}
	if !final_bool {
		found, final_error := semantic.check_loop_final_bool(state.artifact, span, made, results[made-1], state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, final_error) {
			return false
		}
		if !check_drain(state, found) {
			return false
		}
		return true
	}
	for i := 0; i < len(names); i += 1 {
		if names[i] == "_" {
			continue
		}
		if !body_declare_name(walker, names[i], spans[i], results[i]) {
			return false
		}
	}
	return true
}

// Walks one switch case body into a completion tree borrowing
// the walker's block storage. Case bodies open a child scope and
// run at one deeper case depth; only the final statement
// directly in the body counts for fallthrough placement.
// Anything else fails so the caller keeps the unchecked path.
// Walks one case body in a child scope for findings: statements
// check in order with the switch depth held, so unlabeled breaks
// validate and diverge without leaking outward. A type-switch
// binding declares in the case scope with its clause type before
// the statements walk; value switches pass no binding.
body_walk_case :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, bind_name: string, bind_span: source.Span, bind_type: semantic.Type_ID) -> (tree: []semantic.Body_Stmt, ok: bool) {
	state := walker.state
	node, node_ok := check_at(active, id)
	if !node_ok {
		return nil, false
	}
	if node.kind != .Case_Body {
		return nil, false
	}
	saved_scope := walker.scope
	saved_declared := len(walker.declared)
	saved_diverged := walker.diverged
	saved_diverger := walker.diverger
	saved_branch := walker.diverge_branch
	saved_call := walker.diverge_call
	saved_dead := walker.dead
	saved_switches := walker.switches
	saved_or_switches := state.or_switches
	walker.diverged = false
	walker.diverge_call = false
	walker.dead = false
	walker.switches += 1
	state.or_switches += 1
	defer {
		walker.scope = saved_scope
		state.scope = saved_scope
		if len(walker.declared) > saved_declared {
			resize(&walker.declared, saved_declared)
		}
		walker.diverged = saved_diverged
		walker.diverger = saved_diverger
		walker.diverge_branch = saved_branch
		walker.diverge_call = saved_call
		walker.dead = saved_dead
		walker.switches = saved_switches
		state.or_switches = saved_or_switches
	}
	if !body_open_scope(walker) {
		return nil, false
	}
	state.scope = walker.scope
	if bind_type != 0 && len(bind_name) > 0 && bind_name != "_" {
		if !body_note_name(walker, bind_name) {
			return nil, false
		}
		symbol, symbol_error := semantic.artifact_symbol(state.artifact, bind_name, walker.scope, .Variable, 0, false, bind_span)
		if symbol_error != .None || symbol == 0 {
			state.error = .Artifact_Failure
			return nil, false
		}
		if assign_error := semantic.artifact_assign_symbol_type(state.artifact, symbol, bind_type); assign_error != .None {
			state.error = .Artifact_Failure
			return nil, false
		}
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return nil, false
	}
	values: [BODY_KIDS]syntax.Node_ID
	value_count := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return nil, false
		}
		if child.kind == .Operator {
			continue
		}
		if value_count >= BODY_KIDS {
			return nil, false
		}
		values[value_count] = kids[i]
		value_count += 1
	}
	if walker.defers == 0 {
		body_hoist_consts(walker, active, id)
		if state.error != .None {return nil, false}
	}
	grown := make([]semantic.Body_Stmt, value_count, state.allocator)
	if value_count > 0 && grown == nil {
		state.error = .Capacity
		return nil, false
	}
	if append(&walker.blocks, grown) != 1 {
		if grown != nil {
			delete(grown, state.allocator)
		}
		state.error = .Capacity
		return nil, false
	}
	for i := 0; i < value_count; i += 1 {
		if !body_walk_single(walker, active, values[i], &grown[i], true, i == value_count - 1) {
			return nil, false
		}
	}
	return grown, true
}

// Checks one `#partial` control directive: only `#partial` over a
// type switch walks, with exhaustiveness suppressed; anything
// else keeps the unchecked path.
// Checks one `#bounds_check`, `#no_bounds_check`, `#type_assert`,
// or `#no_type_assert` wrapper by walking its attached statement
// under the wrapper's effective policy. Bounds wrappers set the
// check state's bound policy around the walk and restore it after,
// so nesting resolves innermost-first while siblings and outer
// scopes keep their own; type-assertion wrappers walk transparently
// because assertion checking has no check-time policy observable
// yet. Blocks walk in a child scope like bare blocks, so their
// declarations stay inside; single statements walk in place and
// carry their completion.
@(private="package")
body_check_checking :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt, params_ok: bool) -> bool {
	state := walker.state
	node, node_ok := check_at(active, id)
	if !node_ok || node.kind != .Checking_Statement {
		return false
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return false
	}
	name: syntax.Node_ID
	inner: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return false
		}
		#partial switch child.kind {
		case .Operator:
		case .Name:
			if name != 0 {
				return false
			}
			name = kids[i]
		case:
			if inner != 0 {
				return false
			}
			inner = kids[i]
		}
	}
	if name == 0 || inner == 0 {
		return false
	}
	name_node, name_ok := check_at(active, name)
	if !name_ok {
		return false
	}
	policy, text_ok := check_node_text(state, name_node)
	if !text_ok {
		return false
	}
	saved_bounds := state.bounds_checks
	switch policy {
	case "bounds_check":
		state.bounds_checks = true
	case "no_bounds_check":
		state.bounds_checks = false
	case "type_assert", "no_type_assert":
	case:
		return false
	}
	defer state.bounds_checks = saved_bounds
	inner_node, inner_ok := check_at(active, inner)
	if !inner_ok {
		return false
	}
	if inner_node.kind == .Block_Statement {
		_, block_ok := body_walk_branch(walker, active, inner, false)
		if !block_ok || state.error != .None {
			return false
		}
		return true
	}
	inner_stmt := semantic.Body_Stmt{}
	if !body_walk_single(walker, active, inner, &inner_stmt, params_ok, false) {
		return false
	}
	if state.error != .None {
		return false
	}
	stmt^ = inner_stmt
	return true
}

body_check_directive :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt) -> bool {
	state := walker.state
	node, node_ok := check_at(active, id)
	if !node_ok {
		return false
	}
	if node.kind != .Control_Directive_Statement {
		return false
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return false
	}
	name: syntax.Node_ID
	inner: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return false
		}
		#partial switch child.kind {
		case .Operator:
		case .Name:
			if name != 0 {
				return false
			}
			name = kids[i]
		case:
			if inner != 0 {
				return false
			}
			inner = kids[i]
		}
	}
	if name == 0 || inner == 0 {
		return false
	}
	name_node, name_ok := check_at(active, name)
	if !name_ok {
		return false
	}
	directive, text_ok := check_node_text(state, name_node)
	if !text_ok {
		return false
	}
	inner_node, inner_ok := check_at(active, inner)
	if !inner_ok {
		return false
	}
	if directive == "partial" {
		if inner_node.kind == .Type_Switch_Statement {
			body_check_type_switch(walker, active, inner, stmt, true)
			if state.error != .None {
				return false
			}
			return true
		}
		// A partial value switch checks like a plain one; only
		// the enum-tag restriction is new. Anything else keeps
		// the unchecked path.
		if inner_node.kind == .Switch_Statement {
			body_check_switch(walker, active, inner, stmt, true)
			if state.error != .None {
				return false
			}
			return true
		}
		return false
	}
	if directive == "reverse" {
		// Both loop forms walk under the reverse marker: range
		// headers refuse it once clean, and collection headers
		// refuse map iterables. The marker restores around the
		// walk for siblings.
		if inner_node.kind == .Range_For_Statement || inner_node.kind == .For_Statement {
			saved_reverse := walker.reverse
			saved_span := walker.reverse_span
			walker.reverse = true
			walker.reverse_span = source.Span{file = inner_node.span.file, start = inner_node.span.start, end = inner_node.span.start}
			defer {
				walker.reverse = saved_reverse
				walker.reverse_span = saved_span
			}
			body_check_for(walker, active, inner, stmt)
			if state.error != .None {
				return false
			}
			return true
		}
		return false
	}
	return false
}

// Checks one type switch: the initializer declares in the switch
// scope, the tag resolves to a union type, each case item resolves
// to a variant type or `nil`, and each case body walks with the
// binding declared at its clause type. Single-type clauses bind
// that type; anything else binds the union. The statement never
// completes, and anything outside plain headers and case clauses
// keeps the unchecked path.
body_check_type_switch :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt, partial: bool) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	stmt^ = semantic.Body_Stmt{kind = .Plain}
	node, node_ok := check_at(active, id)
	if !node_ok {
		return
	}
	if node.kind != .Type_Switch_Statement {
		return
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return
	}
	initializer: syntax.Node_ID
	clause: syntax.Node_ID
	body: syntax.Node_ID
	seps := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		if child.kind == .Operator {
			if text, text_ok := check_node_text(state, child); text_ok && text == ";" {
				seps += 1
			}
			continue
		}
		#partial switch child.kind {
		case .Block_Statement, .Switch_Body:
			if body != 0 {
				return
			}
			body = kids[i]
		case .Type_Switch_Clause:
			if clause != 0 {
				return
			}
			clause = kids[i]
		case:
			if seps == 0 {
				if initializer != 0 {
					return
				}
				initializer = kids[i]
			} else {
				return
			}
		}
	}
	if clause == 0 || body == 0 {
		return
	}
	clause_kids: [BODY_KIDS]syntax.Node_ID
	clause_count := body_child_ids(active, clause, clause_kids[:])
	if clause_count < 0 {
		return
	}
	binding: syntax.Node_ID
	tagged: syntax.Node_ID
	in_op: syntax.Node_ID
	binding_items: [BODY_KIDS]syntax.Node_ID
	binding_count := 0
	for i := 0; i < clause_count; i += 1 {
		child, child_ok := check_at(active, clause_kids[i])
		if !child_ok {
			return
		}
		if child.kind == .Operator {
			if in_op == 0 {
				if text, text_ok := check_node_text(state, child); text_ok && text == "in" {
					in_op = clause_kids[i]
				}
			}
			continue
		}
		if in_op != 0 {
			if tagged != 0 {
				return
			}
			tagged = clause_kids[i]
			continue
		}
		if binding_count >= BODY_KIDS {
			return
		}
		binding_items[binding_count] = clause_kids[i]
		binding_count += 1
	}
	if in_op == 0 || tagged == 0 {
		return
	}
	// Exactly one binding name precedes `in`: blanks count, and
	// the point reports at the operator.
	names := 0
	for i := 0; i < binding_count; i += 1 {
		item, item_ok := check_at(active, binding_items[i])
		if !item_ok {
			return
		}
		if item.kind == .Expression_List {
			flat: [BODY_KIDS]syntax.Node_ID
			flat_count := body_expr_ids(active, binding_items[i], flat[:])
			if flat_count < 0 {
				return
			}
			names += flat_count
		} else {
			names += 1
		}
	}
	if names > 1 {
		in_node, in_ok := check_at(active, in_op)
		if !in_ok {
			return
		}
		point := source.Span{in_node.span.file, in_node.span.start, in_node.span.start}
		found, bindings_error := semantic.check_type_switch_bindings(point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, bindings_error) {
			return
		}
		if !check_drain(state, found) {
			return
		}
		return
	}
	if binding_count != 1 {
		return
	}
	binding = binding_items[0]
	binding_node, binding_ok := check_at(active, binding)
	if !binding_ok {
		return
	}
	if binding_node.kind == .Expression_List {
		names: [BODY_KIDS]syntax.Node_ID
		if body_expr_ids(active, binding, names[:]) != 1 {
			return
		}
		binding = names[0]
		binding_node, binding_ok = check_at(active, binding)
		if !binding_ok {
			return
		}
	}
	if binding_node.kind != .Name && binding_node.kind != .Identifier_Expression {
		return
	}
	bind_name, bind_ok := check_node_text(state, binding_node)
	if !bind_ok || len(bind_name) == 0 {
		return
	}
	saved_scope := walker.scope
	saved_declared := len(walker.declared)
	if !body_open_scope(walker) {
		return
	}
	state.scope = walker.scope
	done := false
	defer if !done {
		walker.scope = saved_scope
		state.scope = saved_scope
		if len(walker.declared) > saved_declared {
			resize(&walker.declared, saved_declared)
		}
	}
	if initializer != 0 {
		init_node, init_ok := check_at(active, initializer)
		if !init_ok {
			return
		}
		#partial switch init_node.kind {
		case .Local_Declaration, .Attributed_Declaration:
			body_check_local(walker, active, initializer)
		case .Assignment_Statement:
			body_check_assign(walker, active, initializer)
		case .Expression_Statement:
			body_check_expr(walker, active, initializer)
		case:
			return
		}
		if state.error != .None {
			return
		}
	}
	tag_values: [BODY_KIDS]syntax.Node_ID
	if body_expr_ids(active, tagged, tag_values[:]) != 1 {
		return
	}
	evaluated := check_eval(state, tag_values[0], walker.scratch)
	if !body_fold_value(walker, evaluated) {
		return
	}
	tag_node, tag_ok := check_at(active, tag_values[0])
	if !tag_ok {
		return
	}
	tag_type := evaluated.operand.type
	if tag_type == 0 {
		return
	}
	clauses: [BODY_KIDS]syntax.Node_ID
	clause_total := 0
	body_node, body_ok := check_at(active, body)
	if !body_ok {
		return
	}
	if body_node.kind != .Switch_Body && body_node.kind != .Block_Statement {
		return
	}
	raw_kids: [BODY_KIDS]syntax.Node_ID
	raw_count := body_child_ids(active, body, raw_kids[:])
	if raw_count < 0 {
		return
	}
	for i := 0; i < raw_count; i += 1 {
		clause_node, clause_node_ok := check_at(active, raw_kids[i])
		if !clause_node_ok {
			return
		}
		if clause_node.kind == .Operator {
			continue
		}
		if clause_node.kind != .Case_Clause {
			return
		}
		if clause_total >= BODY_KIDS {
			return
		}
		clauses[clause_total] = raw_kids[i]
		clause_total += 1
	}
	switch_cases: [BODY_KIDS]semantic.Type_Switch_Case
	case_count := 0
	clause_bodies: [BODY_KIDS]syntax.Node_ID
	clause_types: [BODY_KIDS]semantic.Type_ID
	has_default := false
	first_default := source.Span{}
	for i := 0; i < clause_total; i += 1 {
		values_id, values_ok := body_clause_values(active, clauses[i])
		if !values_ok {
			return
		}
		case_body, body_found := body_clause_body(active, clauses[i])
		if !body_found {
			// Empty cases omit the body and stay legal: only a
			// present-but-malformed body keeps the silent path.
			if body_clause_has_body(active, clauses[i]) {
				return
			}
			clause_bodies[i] = 0
		} else {
			clause_bodies[i] = case_body
		}
		clause_types[i] = tag_type
		if values_id == 0 {
			clause_span_node, clause_span_ok := check_at(active, clauses[i])
			if !clause_span_ok {
				return
			}
			if has_default {
				found, default_error := semantic.check_type_switch_default(clause_span_node.span, first_default, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !body_fold_report(walker, found, default_error) {
					return
				}
				if !check_drain(state, found) {
					return
				}
			} else {
				first_default = clause_span_node.span
			}
			has_default = true
			continue
		}
		items: [BODY_KIDS]syntax.Node_ID
		item_count := body_expr_ids(active, values_id, items[:])
		if item_count <= 0 {
			return
		}
		for j := 0; j < item_count; j += 1 {
			if case_count >= BODY_KIDS {
				return
			}
			item, clause, include := body_case_item_type(walker, active, items[j], bind_name, tag_type)
			if state.error != .None || walker.deferred {
				return
			}
			if item_count == 1 {
				clause_types[i] = clause
			}
			if !include {
				continue
			}
			switch_cases[case_count] = item
			case_count += 1
		}
	}
	found, switch_error := semantic.check_type_switch(state.artifact, tag_type, tag_node.span, node.span, switch_cases[:case_count], partial, state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, switch_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
	saved_switches := walker.type_switches
	walker.type_switches += 1
	defer walker.type_switches = saved_switches
	for i := 0; i < clause_total; i += 1 {
		if clause_bodies[i] == 0 {
			// Absent bodies walk as empty: nothing binds or
			// completes, and completion folds them as plain.
			continue
		}
		_, tree_ok := body_walk_case(walker, active, clause_bodies[i], bind_name, binding_node.span, clause_types[i])
		if state.error != .None {
			return
		}
		if !tree_ok {
			return
		}
	}
	walker.scope = saved_scope
	state.scope = saved_scope
	if len(walker.declared) > saved_declared {
		resize(&walker.declared, saved_declared)
	}
	done = true
	complete = true
}

// Resolves one type-switch case item: `nil` answers the union
// type for the clause, resolved types answer themselves, and
// unresolvable shapes answer an expected-type item with their
// source spelling. Undeclared names defer forward references or
// report through the use entry and stay excluded.
body_case_item_type :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, bind_name: string, tag_type: semantic.Type_ID) -> (item: semantic.Type_Switch_Case, clause: semantic.Type_ID, include: bool) {
	state := walker.state
	node, node_ok := check_at(active, id)
	if !node_ok {
		return {}, tag_type, false
	}
	spelling, text_ok := check_node_text(state, node)
	if !text_ok {
		return {}, tag_type, false
	}
	if spelling == "nil" {
		return semantic.Type_Switch_Case{spelling = "nil", span = node.span, kind = .Nil}, tag_type, true
	}
	check_type_conventions(state, active, id)
	resolved, resolve_error := resolve_type(state.artifact, walker.scope, state.snapshot, active, id, walker.state.description, walker.scratch, &walker.state.matrix_dims)
	if resolve_error == .None && resolved.spec == 0 && resolved.pattern != 0 {
		return semantic.Type_Switch_Case{type = resolved.pattern, span = node.span, spelling = resolved.spelling, kind = .Type}, resolved.pattern, true
	}
	if resolve_error == .Undeclared_Name {
		if check_defer_name(state, bind_name, resolved.missing_name) || check_select_pending(state, resolved.missing_name) {
			walker.deferred = true
			return {}, tag_type, false
		}
		body_report_use(walker, resolved.missing_name, resolved.missing_span)
		return {}, tag_type, false
	}
	if resolve_error == .Artifact_Failure {
		state.error = .Artifact_Failure
		return {}, tag_type, false
	}
	return semantic.Type_Switch_Case{span = node.span, spelling = spelling, kind = .Other}, tag_type, true
}

// Checks one `switch` statement: the initializer declares in the
// switch scope, the tag answers check_switch with every case
// value, and each case body walks for findings and completion.
// Only valued switches check; anything outside plain headers and
// case clauses keeps the unchecked path.
body_check_switch :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt, partial: bool) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	stmt^ = semantic.Body_Stmt{kind = .Plain}
	node, node_ok := check_at(active, id)
	if !node_ok {
		return
	}
	if node.kind != .Switch_Statement {
		return
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return
	}
	initializer: syntax.Node_ID
	tag: syntax.Node_ID
	body: syntax.Node_ID
	seps := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		if child.kind == .Operator {
			if text, text_ok := check_node_text(state, child); text_ok && text == ";" {
				seps += 1
			}
			continue
		}
		#partial switch child.kind {
		case .Block_Statement, .Switch_Body:
			if body != 0 {
				return
			}
			body = kids[i]
		case .Switch_Value:
			if tag != 0 {
				return
			}
			tag = kids[i]
		case:
			if seps == 0 {
				if initializer != 0 {
					return
				}
				initializer = kids[i]
			} else {
				return
			}
		}
	}
	if body == 0 {
		return
	}
	saved_scope := walker.scope
	saved_declared := len(walker.declared)
	if !body_open_scope(walker) {
		return
	}
	state.scope = walker.scope
	done := false
	defer if !done {
		walker.scope = saved_scope
		state.scope = saved_scope
		if len(walker.declared) > saved_declared {
			resize(&walker.declared, saved_declared)
		}
	}
	if initializer != 0 {
		init_node, init_ok := check_at(active, initializer)
		if !init_ok {
			return
		}
		#partial switch init_node.kind {
		case .Local_Declaration, .Attributed_Declaration:
			body_check_local(walker, active, initializer)
		case .Assignment_Statement:
			body_check_assign(walker, active, initializer)
		case .Expression_Statement:
			body_check_expr(walker, active, initializer)
		case:
			return
		}
		if state.error != .None {
			return
		}
	}
	operand := semantic.Operand{}
	tag_gated := false
	tag_span := source.Span{}
	if tag != 0 {
		wrapper_kids: [BODY_KIDS]syntax.Node_ID
		wrapper_count := body_child_ids(active, tag, wrapper_kids[:])
		if wrapper_count < 0 {
			return
		}
		inner: syntax.Node_ID
		for i := 0; i < wrapper_count; i += 1 {
			inner_child, inner_ok := check_at(active, wrapper_kids[i])
			if !inner_ok {
				return
			}
			if inner_child.kind == .Operator {
				continue
			}
			if inner != 0 {
				return
			}
			inner = wrapper_kids[i]
		}
		if inner == 0 {
			return
		}
		tag_values: [BODY_KIDS]syntax.Node_ID
		if body_expr_ids(active, inner, tag_values[:]) != 1 {
			return
		}
		tagged := check_eval(state, tag_values[0], walker.scratch)
		if !body_fold_value(walker, tagged) {
			return
		}
		tag_node, tag_ok := check_at(active, tag_values[0])
		if !tag_ok {
			return
		}
		tag_span = tag_node.span
		if !check_gate_call_value(state, &tagged, tag_node.span) {
			return
		}
		if tagged.gated {
			tag_gated = true
		}
		operand = tagged.operand
	}
	// A partial value switch needs an enum tag: other tags report
	// at the tag expression while the walk continues through the
	// cases, and tagless switches report at the body open.
	if partial {
		if tag != 0 && !tag_gated {
			part_found, part_error := semantic.check_partial_tag(state.artifact, operand.type, tag_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !body_fold_report(walker, part_found, part_error) {
				return
			}
			if !check_drain(state, part_found) {
				return
			}
		}
	}
	clauses: [BODY_KIDS]syntax.Node_ID
	clause_count := 0
	body_node, body_ok := check_at(active, body)
	if !body_ok {
		return
	}
	if partial && tag == 0 {
		// A tagless switch has no tag to classify: the
		// restriction points at the switch body open.
		open := source.Span{file = body_node.span.file, start = body_node.span.start, end = body_node.span.start}
		part_found, part_error := semantic.check_partial_tagless(open, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, part_found, part_error) {
			return
		}
		if !check_drain(state, part_found) {
			return
		}
	}
	if body_node.kind != .Switch_Body && body_node.kind != .Block_Statement {
		return
	}
	clause_kids: [BODY_KIDS]syntax.Node_ID
	raw_count := body_child_ids(active, body, clause_kids[:])
	if raw_count < 0 {
		return
	}
	for i := 0; i < raw_count; i += 1 {
		clause, clause_ok := check_at(active, clause_kids[i])
		if !clause_ok {
			return
		}
		if clause.kind == .Operator {
			continue
		}
		if clause.kind != .Case_Clause {
			return
		}
		if clause_count >= BODY_KIDS {
			return
		}
		clauses[clause_count] = clause_kids[i]
		clause_count += 1
	}
	switch_cases: [BODY_KIDS]semantic.Switch_Case
	case_count := 0
	clause_bodies: [BODY_KIDS]syntax.Node_ID
	has_default := false
	first_default := source.Span{}
	for i := 0; i < clause_count; i += 1 {
		values_id, values_ok := body_clause_values(active, clauses[i])
		if !values_ok {
			return
		}
		case_body, body_found := body_clause_body(active, clauses[i])
		if !body_found {
			// Empty cases omit the body and stay legal: only a
			// present-but-malformed body keeps the silent path.
			if body_clause_has_body(active, clauses[i]) {
				return
			}
			clause_bodies[i] = 0
		} else {
			clause_bodies[i] = case_body
		}
		if values_id == 0 {
			clause_node, clause_ok := check_at(active, clauses[i])
			if !clause_ok {
				return
			}
			if has_default {
				found, default_error := semantic.check_switch_default(clause_node.span, first_default, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !body_fold_report(walker, found, default_error) {
					return
				}
				if !check_drain(state, found) {
					return
				}
			} else {
				first_default = clause_node.span
			}
			has_default = true
			continue
		}
		items: [BODY_KIDS]syntax.Node_ID
		item_count := body_expr_ids(active, values_id, items[:])
		if item_count <= 0 {
			return
		}
		for j := 0; j < item_count; j += 1 {
			if case_count >= BODY_KIDS {
				return
			}
			evaluated := check_eval(state, items[j], walker.scratch)
			if !body_fold_value(walker, evaluated) {
				return
			}
			item_node, item_ok := check_at(active, items[j])
			if !item_ok {
				return
			}
			if !check_gate_compound_value(state, &evaluated, item_node.span) {
				return
			}
			if evaluated.gated {
				continue
			}
			spelling, spelling_ok := check_node_text(state, item_node)
			if !spelling_ok {
				return
			}
			kept := body_keep_folded(walker, evaluated.folded)
			if state.error != .None {
				return
			}
			switch_cases[case_count] = semantic.Switch_Case{value = evaluated.operand, spelling = spelling, folded = kept, span = item_node.span}
			case_count += 1
		}
	}
	// Gated tags still check cases when the operand type survived:
	// invalid tags carry no type and stay silent to avoid cascading
	// the tag finding, while runtime tags check like constants.
	if !tag_gated || operand.type != 0 {
		found, switch_error := semantic.check_switch(state.artifact, operand, tag != 0, switch_cases[:case_count], "", state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !body_fold_report(walker, found, switch_error) {
			return
		}
		if !check_drain(state, found) {
			return
		}
	}
	completed := make([]semantic.Body_Case, clause_count, state.allocator)
	if clause_count > 0 && completed == nil {
		state.error = .Capacity
		return
	}
	if append(&walker.cases, completed) != 1 {
		if completed != nil {
			delete(completed, state.allocator)
		}
		state.error = .Capacity
		return
	}
	for i := 0; i < clause_count; i += 1 {
		if clause_bodies[i] == 0 {
			// Absent bodies walk as empty: nothing binds, and the
			// empty case folds as non-completing like plain code.
			completed[i] = semantic.Body_Case{body = nil}
			continue
		}
		tree, tree_ok := body_walk_case(walker, active, clause_bodies[i], "", {}, 0)
		if state.error != .None {
			return
		}
		if !tree_ok {
			return
		}
		completed[i] = semantic.Body_Case{body = tree}
	}
	stmt^ = semantic.Body_Stmt{kind = .Switch, cases = completed, has_default = has_default}
	walker.scope = saved_scope
	state.scope = saved_scope
	if len(walker.declared) > saved_declared {
		resize(&walker.declared, saved_declared)
	}
	done = true
	complete = true
}

// Copies one folded spelling out of the shared digit buffer so
// later literal decoding cannot clobber it before check_switch
// consumes it. The copy lives in walk scratch for the call.
body_keep_folded :: proc(walker: ^Body_Walker, folded: string) -> string {
	state := walker.state
	if len(folded) == 0 {
		return ""
	}
	kept := make([]u8, len(folded), walker.scratch)
	if kept == nil {
		state.error = .Capacity
		return ""
	}
	copy(kept, folded)
	return string(kept)
}

// Answers one case clause's values node, or zero for the default
// clause. Anything outside one values list fails.
body_clause_values :: proc(active: []syntax.Node, id: syntax.Node_ID) -> (values: syntax.Node_ID, ok: bool) {
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return 0, false
	}
	found: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return 0, false
		}
		if child.kind == .Operator {
			continue
		}
		if child.kind == .Case_Body {
			continue
		}
		if found != 0 {
			return 0, false
		}
		found = kids[i]
	}
	return found, true
}

// Answers one case clause's body node. Anything outside one case
// body fails.
body_clause_body :: proc(active: []syntax.Node, id: syntax.Node_ID) -> (body: syntax.Node_ID, ok: bool) {
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return 0, false
	}
	found: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return 0, false
		}
		if child.kind != .Case_Body {
			continue
		}
		if found != 0 {
			return 0, false
		}
		found = kids[i]
	}
	if found == 0 {
		return 0, false
	}
	return found, true
}

// Answers whether one case clause carries any Case_Body child.
// Empty cases omit the body; multiple bodies stay malformed.
@(private="package", require_results)
body_clause_has_body :: proc(active: []syntax.Node, id: syntax.Node_ID) -> bool {
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return true
	}
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return true
		}
		if child.kind == .Case_Body {
			return true
		}
	}
	return false
}

// Answers one condition's value node. Anything outside a single
// value expression fails.
body_condition_value :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) -> syntax.Node_ID {
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return 0
	}
	value: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return 0
		}
		if child.kind == .Operator {
			continue
		}
		items: [BODY_KIDS]syntax.Node_ID
		item_count := body_expr_ids(active, kids[i], items[:])
		if item_count != 1 {
			return 0
		}
		if value != 0 {
			return 0
		}
		value = items[0]
	}
	return value
}

// Checks one `if` condition value through check_if at the value
// span. Evaluation failures skip the statement; deferred and
// poisoned values conclude it.
body_check_if_condition :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) -> bool {
	state := walker.state
	evaluated := check_eval(state, id, walker.scratch)
	if !body_fold_value(walker, evaluated) {
		return false
	}
	value_node, value_ok := check_at(active, id)
	if !value_ok {
		return false
	}
	if !check_gate_call_value(state, &evaluated, value_node.span) {
		return false
	}
	if evaluated.gated {
		return true
	}
	found, if_error := semantic.check_if(state.artifact, evaluated.operand, value_node.span, state.description, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, if_error) {
		return false
	}
	if !check_drain(state, found) {
		return false
	}
	return true
}

// Keeps a folded spelling in body-walk scratch before evaluating another
// value, which can reuse the literal buffers backing the original string.
@(private="package", require_results)
body_hold_folded :: proc(walker: ^Body_Walker, value: ^Check_Value) -> bool {
	if len(value.folded) == 0 {return true}
	held := make([]u8, len(value.folded), walker.scratch)
	if held == nil {
		walker.state.error = .Capacity
		return false
	}
	copy(held, value.folded)
	value.folded = string(held)
	return true
}

@(private="package", require_results)
body_pure_integer_expression :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, depth: int) -> bool {
	if depth > 64 {return false}
	node, ok := check_at(nodes, id)
	if !ok {return false}
	#partial switch node.kind {
	case .Literal_Expression:
		if int(node.tokens.start) >= len(state.tokens) {return false}
		kind := state.tokens[int(node.tokens.start)].kind
		return kind == .Integer || kind == .Rune
	case .Parenthesized_Expression:
		inner := body_unwrap_value(nodes, id)
		return inner != id && body_pure_integer_expression(state, nodes, inner, depth + 1)
	case .Unary_Expression:
		kids: [2]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 2 {return false}
		op, op_ok := check_at(nodes, kids[0])
		if !op_ok || op.kind != .Operator {return false}
		text, text_ok := check_node_text(state, op)
		return text_ok && (text == "+" || text == "-" || text == "~") && body_pure_integer_expression(state, nodes, kids[1], depth + 1)
	case .Binary_Expression:
		kids: [3]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 3 {return false}
		op, op_ok := check_at(nodes, kids[1])
		if !op_ok || op.kind != .Operator {return false}
		text, text_ok := check_node_text(state, op)
		if !text_ok {return false}
		_, mapped := check_binary_op(text)
		return (mapped || text == "%%") && body_pure_integer_expression(state, nodes, kids[0], depth + 1) && body_pure_integer_expression(state, nodes, kids[2], depth + 1)
	}
	return false
}

@(private="package", require_results)
body_direct_call_target :: proc(walker: ^Body_Walker, nodes: []syntax.Node, id: syntax.Node_ID, value: Check_Value, void_result := false) -> semantic.Symbol_ID {
	if !value.ok || value.poisoned || value.deferred || value.gated || value.call_binding_failed || value.call_proc == 0 {return 0}
	if !void_result && walker.results.type_count != 1 {return 0}
	state := walker.state
	call := body_unwrap_value(nodes, id)
	node, ok := check_at(nodes, call)
	if !ok || node.kind != .Call_Expression {return 0}
	kids: [2]syntax.Node_ID
	if check_children(nodes, call, kids[:]) != 2 {return 0}
	callee, callee_ok := check_at(nodes, kids[0])
	args, args_ok := check_at(nodes, kids[1])
	if !callee_ok || callee.kind != .Identifier_Expression || !args_ok || args.kind != .Argument_List {return 0}
	items: [1]syntax.Node_ID
	if check_children(nodes, kids[1], items[:]) != 0 {return 0}
	name, name_ok := check_node_text(state, callee)
	if !name_ok {return 0}
	symbol, lookup_error := semantic.lookup_name(state.artifact, walker.scope, name)
	if lookup_error != .None || symbol == 0 {return 0}
	kind, kind_error := semantic.symbol_kind(state.artifact, symbol)
	proc_type, type_error := semantic.symbol_type(state.artifact, symbol)
	if kind_error != .None || type_error != .None || kind != .Procedure || proc_type == 0 {return 0}
	direct_declaration := false
	for declared, i in state.symbols {
		if declared != symbol || i >= len(state.decls) {continue}
		decl := state.decls[i]
		if decl.foreign_kind == .Proc_Sig {
			direct_declaration = true
		} else if decl.foreign_kind == .None && decl.form == .Constant && decl.has_value && int(decl.value_range.start) < len(state.tokens) && state.tokens[int(decl.value_range.start)].kind == .Kw_Proc {
			direct_declaration = true
		}
		break
	}
	if !direct_declaration {return 0}
	equal_proc, proc_error := semantic.types_equal(state.artifact, proc_type, value.call_proc)
	if proc_error != .None || !equal_proc {return 0}
	count, param_error := semantic.proc_param_types(state.artifact, proc_type, nil)
	if param_error != .None || count != 0 {return 0}
	results: [1]semantic.Type_ID
	result_count, result_error := semantic.proc_result_types(state.artifact, proc_type, results[:])
	if result_error != .None {return 0}
	if void_result {return symbol if result_count == 0 else 0}
	if result_count != 1 {return 0}
	equal_result, equal_error := semantic.types_equal(state.artifact, results[0], walker.results.types[0])
	if equal_error != .None || !equal_result {return 0}
	base, base_error := semantic.type_identity(state.artifact, results[0])
	if base_error != .None || base == 0 {return 0}
	info, info_error := semantic.type_info(state.artifact, base)
	if info_error != .None || info.kind != .Integer {return 0}
	return symbol
}

// Checks one return statement's values for findings. Arity against
// the signature stays outside; completion owns the paths.
// Checks one return statement: values evaluate and convert
// against the single result type, while bare returns fill named
// results only. Unresolvable result types keep values unchecked;
// anything else evaluates for findings only.
body_check_return :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) {
	state := walker.state
	before := state.msg_used
	complete := false
	defer {body_record_completion(walker, before, complete)}
	node, node_ok := check_at(active, id)
	if !node_ok {
		return
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return
	}
	values: [BODY_KIDS]syntax.Node_ID
	value_count := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		if child.kind == .Operator {
			continue
		}
		items: [BODY_KIDS]syntax.Node_ID
		item_count := body_expr_ids(active, kids[i], items[:])
		if item_count <= 0 {
			return
		}
		for j := 0; j < item_count; j += 1 {
			if value_count >= BODY_KIDS {
				return
			}
			values[value_count] = items[j]
			value_count += 1
		}
	}
	if value_count == 0 {
		if walker.results.count == 1 && !walker.results.all_named {
			body_check_bare_arity(walker, node.span)
		}
		complete = true
		return
	}
	evaluated: [BODY_KIDS]Check_Value
	evaluated_spans: [BODY_KIDS]source.Span
	evaluated_undeclared: [BODY_KIDS]bool
	for i := 0; i < value_count; i += 1 {
		return_goal: semantic.Type_ID
		if value_count == walker.results.count && i < walker.results.count {
			return_goal = walker.results.types[i]
		}
		msgs_before := state.msg_used
		value := check_array_element_goal(state, active, values[i], return_goal, walker.scratch)
		if state.error != .None {
			return
		}
		// Single-result returns take the asserted value; matching
		// multi-result positions fan out below.
		if walker.results.count == 1 {
			value.assert_second = 0
		}
		if !value.ok {
			walker.incomplete = true
			evaluated[i] = Check_Value{poisoned = true}
			target, target_ok := check_at(active, values[i])
			if target_ok {
				evaluated_spans[i] = target.span
				if text, text_ok := check_node_text(state, target); text_ok {
					evaluated[i].spelling = text
				}
			}
			continue
		}
		if value.deferred {
			walker.deferred = true
			return
		}
		if value.poisoned {
			walker.reported = true
		}
		if value_count > 1 && !body_hold_folded(walker, &value) {return}
		evaluated[i] = value
		target, target_ok := check_at(active, values[i])
		if target_ok {
			evaluated_spans[i] = target.span
			if value.poisoned {
				window := state.messages[msgs_before:state.msg_used]
				evaluated_undeclared[i] = semantic.reported_only_undeclared(window, body_unwrap_value_start(active, values[i], target.span.start))
			}
		}
	}
	if walker.results.count == 0 {
		body_check_void_values(walker, node.span, evaluated[:value_count], evaluated_spans[:value_count])
		complete = true
		return
	}
	total := 0
	for i := 0; i < value_count; i += 1 {
		total += check_expansion_width(state, evaluated[i])
	}
	entries := make([]Expanded_Entry, total, state.allocator)
	entry_spans := make([]source.Span, total, state.allocator)
	if total > 0 && (entries == nil || entry_spans == nil) {
		state.error = .Capacity
		if entries != nil {
			delete(entries, state.allocator)
		}
		if entry_spans != nil {
			delete(entry_spans, state.allocator)
		}
		return
	}
	defer if entries != nil {
		delete(entries, state.allocator)
	}
	defer if entry_spans != nil {
		delete(entry_spans, state.allocator)
	}
	at := 0
	for i := 0; i < value_count; i += 1 {
		width := check_expansion_width(state, evaluated[i])
		filled, fill_ok := check_expand_value(state, evaluated[i], evaluated_spans[i], true, walker.scratch, entries[at:at + width])
		if !fill_ok || filled != width {
			return
		}
		for j := 0; j < filled; j += 1 {
			entry_spans[at] = evaluated_spans[i]
			at += 1
		}
	}
	for i := 0; i < total; i += 1 {
		// Already-reported undeclared operands can coexist with
		// independent conversions only in a one-to-one value list.
		// Unreported failures and mismatched or expanded lists keep
		// the original guard.
		if entries[i].poisoned && len(entries[i].invalid_text) == 0 && entries[i].operand.type == 0 && !entries[i].is_nil {
			if total != value_count || total != walker.results.count || !evaluated_undeclared[i] {return}
		}
	}
	if walker.results.type_count != walker.results.count || walker.results.count < 1 {
		return
	}
	return_values := make([]semantic.Declare_Value, total, state.allocator)
	if total > 0 && return_values == nil {
		state.error = .Capacity
		return
	}
	defer if return_values != nil {
		delete(return_values, state.allocator)
	}
	for i := 0; i < total; i += 1 {
		return_values[i] = semantic.Declare_Value{span = entry_spans[i], value = entries[i].operand, spelling = entries[i].spelling, folded = entries[i].folded, name = entries[i].name, poisoned = entries[i].poisoned, is_nil = entries[i].is_nil, invalid_text = entries[i].invalid_text}
	}
	found, return_error := semantic.check_return(state.artifact, walker.results.types[:walker.results.count], walker.results.spellings[:walker.results.count], walker.results.all_named, return_values, node.span, state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, return_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
	if state.retain_semantics && found == 0 && value_count == 1 && total == 1 && walker.results.count == 1 && evaluated[0].ok && !evaluated[0].poisoned && evaluated[0].operand.constant != 0 && body_pure_integer_expression(state, active, values[0], 0) {
		constant, constant_error := semantic.constant_info(state.artifact, evaluated[0].operand.constant)
		type_id, type_error := semantic.type_identity(state.artifact, walker.results.types[0])
		result_type, result_error := semantic.type_info(state.artifact, type_id)
		if constant_error == .None && constant.kind == .Integer && type_error == .None && result_error == .None && result_type.kind == .Integer {
			walker.return_constant = evaluated[0].operand.constant
			walker.return_span = evaluated_spans[0]
		}
	}
	if state.retain_semantics && found == 0 && value_count == 1 && total == 1 && walker.results.count == 1 {
		walker.return_callee = body_direct_call_target(walker, active, values[0], evaluated[0])
		if walker.return_callee != 0 {walker.return_span = evaluated_spans[0]}
	}
	complete = true
}

// Reports values returned from a void procedure. Void calls
// report the void use and leave the count; anything else reports
// the missing-results shape. Unevaluated values skip the check.
body_check_void_values :: proc(walker: ^Body_Walker, span: source.Span, values: []Check_Value, spans: []source.Span) {
	state := walker.state
	kept: [BODY_KIDS]semantic.Declare_Value
	kept_count := 0
	for i := 0; i < len(values); i += 1 {
		value := values[i]
		if value.call_proc != 0 && value.ok && !value.gated {
			count, count_ok := check_call_result_count(state, value.call_proc)
			if !count_ok {
				return
			}
			if count == 0 {
				if len(value.spelling) == 0 {
					return
				}
				if !value.call_binding_failed {
					if !check_report_void_use(state, spans[i], value.spelling) {
						return
					}
				}
				continue
			}
			if count > 1 {
				width := check_expansion_width(state, value)
				for j := 0; j < width; j += 1 {
					if kept_count >= BODY_KIDS {
						return
					}
					kept[kept_count] = semantic.Declare_Value{span = spans[i], poisoned = true}
					kept_count += 1
				}
				continue
			}
		}
		if kept_count >= BODY_KIDS {
			return
		}
		kept[kept_count] = semantic.Declare_Value{span = spans[i], value = value.operand, spelling = value.spelling, folded = value.folded, name = value.name, poisoned = !value.ok || value.poisoned || value.gated, is_nil = value.is_nil, invalid_text = value.invalid_text}
		kept_count += 1
	}
	for i := 0; i < kept_count; i += 1 {
		if kept[i].poisoned && kept[i].value.type == 0 && !kept[i].is_nil {
			return
		}
	}
	if kept_count == 0 {
		return
	}
	found, return_error := semantic.check_return(state.artifact, nil, nil, false, kept[:kept_count], span, state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, return_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
}

// Reports a bare `return` against one unnamed result. Valued
// procedures with unnamed single results must return a value;
// void, named-result, and missing types stay silent here.
body_check_bare_arity :: proc(walker: ^Body_Walker, span: source.Span) {
	state := walker.state
	found, return_error := semantic.check_bare_arity(walker.results.count, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, return_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
}

// Answers whether one body name is already noted in this walk,
// ignoring blank names the way scope validation does so every
// `_` still declares.
body_already_noted :: proc(walker: ^Body_Walker, name: string) -> bool {
	if len(name) == 0 || name == "_" {
		return false
	}
	for declared in walker.declared {
		if declared == name {
			return true
		}
	}
	return false
}

// Notes one body name, refusing duplicates within the walk.
body_note_name :: proc(walker: ^Body_Walker, name: string) -> bool {
	if body_already_noted(walker, name) {
		return true
	}
	if append(&walker.declared, name) != 1 {
		walker.state.error = .Capacity
		return false
	}
	return true
}

// Declares one body name with its type. Shadowing outer names
// declares fresh in the inner scope; a same-scope duplicate declares
// a second symbol so validate_names reports SEM001, matching the
// untyped-name entry.
@(private="package")
body_declare_name :: proc(walker: ^Body_Walker, name: string, span: source.Span, type: semantic.Type_ID) -> bool {
	state := walker.state
	if body_result_shadowed(walker, name, span, true) {
		return false
	}
	symbol, symbol_error := semantic.artifact_symbol(state.artifact, name, walker.scope, .Variable, 0, false, span)
	if symbol_error != .None || symbol == 0 {
		state.error = .Artifact_Failure
		return false
	}
	if assign_error := semantic.artifact_assign_symbol_type(state.artifact, symbol, type); assign_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	if append(&walker.declared, name) != 1 {
		state.error = .Capacity
		return false
	}
	return true
}
