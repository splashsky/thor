package driver

import "core:mem"

import "../source"
import "../syntax"
import "../semantic"
import "../parser"
import "../diagnostic"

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
	dead:     bool,
	loops:    int,
	switches: int,
	// Type-switch case-body depth: `fallthrough` reports inside
	// type switches while value switches allow it.
	type_switches: int,
	reported: bool,
	deferred: bool,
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

// Records one parameter declaration's default when it evaluates to
// a compile-time constant in the parameter scope, so earlier
// parameters and file constants resolve while calls fill omitted
// arguments. Deferred, poisoned, unevaluated, and non-constant
// shapes record nothing and keep the type; genuine findings from
// the evaluation stay reported. The builder never defers for
// defaults.
@(private="package")
check_proc_param_default :: proc(state: ^Check_State, nodes: []syntax.Node, params_scope: semantic.Scope_ID, default: syntax.Node_ID, symbols: []semantic.Symbol_ID, scratch: mem.Allocator) {
	_ = nodes
	saved := state.scope
	state.scope = params_scope
	value := check_eval(state, default, scratch)
	state.scope = saved
	if state.error != .None {
		return
	}
	if !value.ok || value.deferred || value.poisoned || value.operand.constant == 0 {
		return
	}
	for symbol in symbols {
		if default_error := semantic.artifact_param_default(state.artifact, symbol, value.operand.constant); default_error == .Exhausted {
			state.error = .Capacity
			return
		} else if default_error != .None {
			return
		}
	}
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
// defaults record when constantly evaluable.
@(private="package")
check_proc_type :: proc(state: ^Check_State, scope: semantic.Scope_ID, nodes: []syntax.Node, proc_type: syntax.Node_ID, scratch: mem.Allocator) -> (type: semantic.Type_ID, ok: bool) {
	if resolve_has_poly(nodes, proc_type, 0) {
		return 0, false
	}
	info: Sig_Info
	if !generic_read_signature(state, nodes, proc_type, &info) {
		return 0, false
	}
	patterns: [32]semantic.Type_ID
	for i in 0..<info.param_count {
		if info.params[i].types == 0 {
			return 0, false
		}
		resolved, resolve_error := resolve_type(state.artifact, scope, state.snapshot, nodes, info.params[i].types)
		if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
			return 0, false
		}
		patterns[i] = resolved.pattern
	}
	params_scope, params_error := semantic.artifact_scope(state.artifact, scope, .Block)
	if params_error == .Exhausted {
		state.error = .Capacity
		return 0, false
	}
	if params_error != .None {
		return 0, false
	}
	results_scope, results_error := semantic.artifact_scope(state.artifact, scope, .Block)
	if results_error == .Exhausted {
		state.error = .Capacity
		return 0, false
	}
	if results_error != .None {
		return 0, false
	}
	param_symbols: [32][16]semantic.Symbol_ID
	param_counts: [32]int
	for i in 0..<info.param_count {
		for j in 0..<info.params[i].name_count {
			id, symbol_error := semantic.artifact_symbol(state.artifact, info.params[i].names[j].text, params_scope, .Variable, patterns[i], false, info.params[i].names[j].span)
			if symbol_error == .Exhausted {
				state.error = .Capacity
				return 0, false
			}
			if symbol_error != .None || id == 0 {
				return 0, false
			}
			param_symbols[i][param_counts[i]] = id
			param_counts[i] += 1
		}
	}
	for i in 0..<info.param_count {
		if info.params[i].default == 0 {
			continue
		}
		check_proc_param_default(state, nodes, params_scope, info.params[i].default, param_symbols[i][:param_counts[i]], scratch)
		if state.error != .None {
			return 0, false
		}
	}
	if info.result_count == 1 {
		if info.result.types == 0 {
			return 0, false
		}
		resolved, resolve_error := resolve_type(state.artifact, params_scope, state.snapshot, nodes, info.result.types)
		if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
			return 0, false
		}
		result_name := "result"
		if info.result.name_count > 0 {
			result_name = info.result.names[0].text
		}
		_, symbol_error := semantic.artifact_symbol(state.artifact, result_name, results_scope, .Variable, resolved.pattern, false, info.result.names[0].span if info.result.name_count > 0 else source.Span{})
		if symbol_error == .Exhausted {
			state.error = .Capacity
			return 0, false
		}
		if symbol_error != .None {
			return 0, false
		}
	} else if info.result_count > 1 {
		for i in 0..<info.result_count {
			if info.results[i].types == 0 {
				return 0, false
			}
			resolved, resolve_error := resolve_type(state.artifact, params_scope, state.snapshot, nodes, info.results[i].types)
			if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
				return 0, false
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
			_, symbol_error := semantic.artifact_symbol(state.artifact, result_name, results_scope, .Variable, resolved.pattern, false, result_span)
			if symbol_error == .Exhausted {
				state.error = .Capacity
				return 0, false
			}
			if symbol_error != .None {
				return 0, false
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
	return made, true
}

// Checks one non-generic procedure: records its procedure type,
// then checks straight-line body statements with return completion.
@(private="package")
check_proc_completion :: proc(state: ^Check_State, index: int, proc_type, body: syntax.Node_ID, nodes: []syntax.Node, scratch: mem.Allocator) -> (handled: bool, status: Check_Step) {
	if made, made_ok := check_proc_type(state, state.scope, nodes, proc_type, scratch); made_ok {
		if assign_error := semantic.artifact_assign_symbol_type(state.artifact, state.symbols[index], made); assign_error != .None {
			state.error = .Artifact_Failure
			return true, .Skipped
		}
	}
	return check_proc_body_walk(state, state.decls[index].name, state.scope, false, proc_type, body, nodes, scratch)
}

// Shared procedure body walk for file-level procedures and nested
// literals: the scope parent, nesting, and completion name are the
// only caller-owned inputs. Nested literals pass the enclosing body
// scope with fresh labels, loops, results, and declarations; the
// nested members scope kinds the lookup boundary, hiding outer
// variables while sibling and self procedures, other constants,
// and package names keep resolving.
@(private="package")
check_proc_body_walk :: proc(state: ^Check_State, name: string, scope_parent: semantic.Scope_ID, nested: bool, proc_type, body: syntax.Node_ID, nodes: []syntax.Node, scratch: mem.Allocator) -> (handled: bool, status: Check_Step) {
	results, results_ok := body_result_info(state, nodes, proc_type)
	if !results_ok {
		return true, .Skipped
	}
	region, region_ok := check_at(nodes, body)
	if !region_ok {
		return true, .Skipped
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
	defer if declared != nil {
		delete(declared[:], state.allocator)
	}
	blocks := make([dynamic][]semantic.Body_Stmt, 0, 8, state.allocator)
	if blocks == nil {
		state.error = .Capacity
		return true, .Skipped
	}
	defer if blocks != nil {
		for branch in blocks[:] {
			delete(branch, state.allocator)
		}
		delete(blocks[:], state.allocator)
	}
	case_blocks := make([dynamic][]semantic.Body_Case, 0, 4, state.allocator)
	if case_blocks == nil {
		state.error = .Capacity
		return true, .Skipped
	}
	defer if case_blocks != nil {
		for clauses in case_blocks[:] {
			delete(clauses, state.allocator)
		}
		delete(case_blocks[:], state.allocator)
	}
	label_stack := make([dynamic]Body_Label, 0, 4, state.allocator)
	if label_stack == nil {
		state.error = .Capacity
		return true, .Skipped
	}
	defer if label_stack != nil {
		delete(label_stack[:], state.allocator)
	}
	label_seen := make([dynamic]string, 0, 4, state.allocator)
	if label_seen == nil {
		state.error = .Capacity
		return true, .Skipped
	}
	defer if label_seen != nil {
		delete(label_seen[:], state.allocator)
	}
	walker := Body_Walker{state = state, scope = members, scratch = scratch, declared = declared, blocks = blocks, cases = case_blocks, labels = label_stack, label_names = label_seen, results = results}
	params_ok := body_declare_params(&walker, nodes, proc_type)
	if state.error != .None {
		return true, .Skipped
	}
	body_resolve_results(&walker, nodes, proc_type)
	if state.error != .None {
		return true, .Skipped
	}
	buffer := make([]syntax.Node, BODY_NODES, state.allocator)
	if buffer == nil {
		state.error = .Capacity
		return true, .Skipped
	}
	defer if buffer != nil {
		delete(buffer, state.allocator)
	}
	scratch_msgs: [8]diagnostic.Message
	parsed, parse_error := parser.parse_body(state.snapshot, state.tokens, region.tokens, state.workspace, false, buffer, scratch_msgs[:])
	if parse_error != .None || parsed.has_errors || parsed.diagnostic_count > 0 {
		return true, .Skipped
	}
	if parsed.node_count == 0 || parsed.node_count > len(buffer) || parsed.body == 0 {
		return true, .Skipped
	}
	active := buffer[:parsed.node_count]
	root, root_ok := check_at(active, parsed.body)
	if !root_ok || root.kind != .Block_Statement {
		return true, .Skipped
	}
	stmt_count := 0
	for node in active {
		if node.parent == parsed.body {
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
	state.scope = members
	defer {
		state.active = saved_active
		state.scope = saved_scope
	}
	walker.active = active
	completed := body_walk_statements(&walker, active, parsed.body, stmts, params_ok)
	if state.error != .None {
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
	if results.count == 0 || results.all_named {
		return true, .Checked
	}
	if region.span.end == 0 || region.span.end - 1 < region.span.start {
		return true, .Skipped
	}
	point := source.Span{region.span.file, region.span.end - 1, region.span.end}
	found, body_error := semantic.check_proc_body(name, stmts, results.count, results.all_named, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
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
	return true, .Checked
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
	node, node_ok := check_at(active, id)
	if !node_ok || node.kind != .Procedure_Expression {
		return false
	}
	kids: [4]syntax.Node_ID
	count := check_children(active, id, kids[:])
	if count < 0 {
		return false
	}
	proc_type: syntax.Node_ID
	body: syntax.Node_ID
	for i in 0..<count {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return false
		}
		if child.kind == .Procedure_Type {
			if proc_type != 0 {
				return false
			}
			proc_type = kids[i]
		} else if child.kind == .Region {
			if body != 0 {
				return false
			}
			body = kids[i]
		}
	}
	if proc_type == 0 || body == 0 {
		return false
	}
	if resolve_has_poly(active, proc_type, 0) {
		return false
	}
	name_id := name_kids[0]
	if value_index < name_count {
		name_id = name_kids[value_index]
	}
	name_node, name_ok := check_at(active, name_id)
	if !name_ok {
		return false
	}
	name_text, text_ok := check_node_text(state, name_node)
	if !text_ok {
		return false
	}
	before := state.msg_used
	_, status := check_proc_body_walk(state, name_text, walker.scope, true, proc_type, body, active, walker.scratch)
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
	named := 0
	for i := 0; i < item_count; i += 1 {
		item, item_ok := check_at(nodes, items[i])
		if !item_ok {
			return {}, false
		}
		if item.kind != .Parameter_Declaration {
			continue
		}
		var: Sig_Param
		if !generic_read_param(state, nodes, items[i], &var) {
			return {}, false
		}
		if var.name_count > 0 {
			named += 1
		}
	}
	return {count = item_count, all_named = named == item_count}, true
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
body_resolve_type :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, scope: semantic.Scope_ID) -> (type: semantic.Type_ID, ok: bool) {
	if resolve_has_poly(nodes, id, 0) {
		return 0, false
	}
	resolved, resolve_error := resolve_type(state.artifact, scope, state.snapshot, nodes, id)
	if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
		return 0, false
	}
	return resolved.pattern, true
}

// Declares procedure parameters and named result names in the
// body scope. Unresolvable types skip statement checking;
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
		if !body_declare_param(walker, nodes, items[i]) {
			return false
		}
	}
	return body_declare_results(walker, nodes, proc_type)
}

// Declares one parameter declaration's names in the body scope.
// Unresolvable types skip statement checking; anything else still
// runs.
body_declare_param :: proc(walker: ^Body_Walker, nodes: []syntax.Node, id: syntax.Node_ID) -> bool {
	state := walker.state
	var: Sig_Param
	if !generic_read_param(state, nodes, id, &var) {
		return false
	}
	if var.name_count == 0 || var.types == 0 {
		return true
	}
	type, type_ok := body_resolve_type(state, nodes, var.types, walker.scope)
	if !type_ok {
		return false
	}
	for j := 0; j < var.name_count; j += 1 {
		if !body_declare_name(walker, var.names[j].text, var.names[j].span, type) {
			return false
		}
	}
	return true
}

// Resolves the result types for return checking. Unresolvable
// result types keep return values unchecked.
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
	if item_count != walker.results.count {
		return
	}
	for i := 0; i < item_count; i += 1 {
		item, item_ok := check_at(nodes, items[i])
		if !item_ok {
			return
		}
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
		}
		resolved, resolve_ok := body_resolve_type(state, nodes, type_node, walker.scope)
		if !resolve_ok {
			return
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
		walker.results.types[i] = resolved
		walker.results.spellings[i] = type_spelling
	}
	walker.results.type_count = item_count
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
		if !body_declare_param(walker, nodes, items[i]) {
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
	if count < 0 || count != len(stmts) {
		return false
	}
	for i := 0; i < count; i += 1 {
		if !body_walk_single(walker, active, kids[i], &stmts[i], params_ok, false) {
			return false
		}
	}
	return true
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
		stmt^ = semantic.Body_Stmt{kind = .Plain}
		return true
	}
	kind: semantic.Body_Kind = .Plain
	#partial switch node.kind {
	case .Local_Declaration:
		if params_ok {
			body_check_local(walker, active, id)
		}
	case .Assignment_Statement:
		if params_ok {
			body_check_assign(walker, active, id)
		}
	case .Expression_Statement:
		if params_ok {
			body_check_expr(walker, active, id)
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
	case .Switch_Statement:
		if params_ok {
			body_check_switch(walker, active, id, stmt)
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
		} else if walker.results.count == 0 || walker.results.all_named {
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

// Reports statements after the diverged return or branch. Earlier
// findings never suppress it.
body_report_unreachable :: proc(walker: ^Body_Walker) {
	state := walker.state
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

// Checks one local declaration: resolves the type, evaluates the
// values, converts, and declares each name. Unresolvable shapes
// declare untyped names so later uses defer instead of misreporting.
body_check_local :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) {
	state := walker.state
	node, node_ok := check_at(active, id)
	if !node_ok {
		return
	}
	kids: [BODY_KIDS]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	if count < 0 {
		return
	}
	names: syntax.Node_ID
	type_node: syntax.Node_ID
	values: syntax.Node_ID
	value_op: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		#partial switch child.kind {
		case .Operator:
			text, text_ok := check_node_text(state, child)
			if !text_ok || (text != ":" && text != "=" && text != ":=" && text != "::") {
				return
			}
			if text != ":" {
				if value_op != 0 {
					return
				}
				value_op = kids[i]
			}
		case .Name_List:
			if names != 0 {
				return
			}
			names = kids[i]
		case .Expression_List:
			if values != 0 {
				return
			}
			values = kids[i]
		case:
			if type_node != 0 {
				return
			}
			type_node = kids[i]
		}
	}
	if names == 0 {
		return
	}
	if values == 0 && value_op != 0 {
		return
	}
	// `:=` lexes as separate `:` and `=` operators and `::` as two
	// colons, so a missing type with `=` still infers; a doubled
	// colon freezes constants.
	colon_count := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		if child.kind == .Operator {
			if text, text_ok := check_node_text(state, child); text_ok && text == ":" {
				colon_count += 1
			}
		}
	}
	is_const := false
	if value_op != 0 {
		op, op_ok := check_at(active, value_op)
		if !op_ok {
			return
		}
		op_text, text_ok := check_node_text(state, op)
		if !text_ok {
			return
		}
		is_const = op_text == "::" || colon_count >= 2
		if type_node != 0 && op_text != "=" && !is_const {
			return
		}
		if type_node != 0 && values != 0 && is_const {
			return
		}
	} else if colon_count >= 2 {
		is_const = true
	}
	name_kids: [BODY_KIDS]syntax.Node_ID
	name_count := body_child_ids(active, names, name_kids[:])
	if name_count <= 0 {
		return
	}
	for i := 0; i < name_count; i += 1 {
		name_node, name_ok := check_at(active, name_kids[i])
		if !name_ok || name_node.kind != .Name {
			return
		}
		name_text, text_ok := check_node_text(state, name_node)
		if !text_ok || len(name_text) == 0 || name_text == "_" {
			return
		}
	}
	declared: semantic.Type_ID
	declared_spelling := ""
	if type_node != 0 {
		declared, declared_spelling = body_local_type(walker, active, type_node, name_kids[0], name_count)
		if walker.deferred || walker.reported || state.error != .None {
			body_declare_untyped(walker, active, name_kids[:name_count], declared, is_const)
			return
		}
		if declared == 0 {
			body_declare_untyped(walker, active, name_kids[:name_count], declared, is_const)
			return
		}
		if values == 0 && is_const {
			body_declare_alias(walker, active, name_kids[:name_count], declared)
			return
		}
	}
	evaluated: [BODY_KIDS]Check_Value
	evaluated_spans: [BODY_KIDS]source.Span
	value_count := 0
	malformed := false
	if values != 0 {
		value_kids: [BODY_KIDS]syntax.Node_ID
		value_total := body_expr_ids(active, values, value_kids[:])
		if value_total <= 0 {
			body_declare_untyped(walker, active, name_kids[:name_count], declared, is_const)
			return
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
					body_declare_alias(walker, active, name_kids[:name_count], made)
					return
				case .Deferred:
					walker.deferred = true
					body_declare_untyped(walker, active, name_kids[:name_count], declared, is_const)
					return
				case .Unsupported:
				}
			}
		}
		for i := 0; i < value_total; i += 1 {
			if value_count >= BODY_KIDS {
				return
			}
			value := check_eval(state, value_kids[i], walker.scratch)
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
			if value.poisoned {
				walker.reported = true
			}
			target, target_ok := check_at(active, value_kids[i])
			if !target_ok {
				body_declare_untyped(walker, active, name_kids[:name_count], declared, is_const)
				return
			}
			evaluated[value_count] = value
			evaluated_spans[value_count] = target.span
			value_count += 1
		}
	}
	if is_const && malformed {
		body_declare_untyped(walker, active, name_kids[:name_count], declared, is_const)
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
		filled, fill_ok := check_expand_value(state, evaluated[i], evaluated_spans[i], false, walker.scratch, entries[at:at + width])
		if !fill_ok || filled != width {
			return
		}
		for j := 0; j < filled; j += 1 {
			entry_spans[at] = evaluated_spans[i]
			at += 1
		}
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
		declare_names[i] = semantic.Declare_Name{name = name_text, span = name_node.span}
	}
	for i := 0; i < total; i += 1 {
		declare_values[i] = semantic.Declare_Value{span = entry_spans[i], value = entries[i].operand, spelling = entries[i].spelling, folded = entries[i].folded, name = entries[i].name, poisoned = entries[i].poisoned, is_nil = entries[i].is_nil}
	}
	found, declare_error := semantic.check_declare(state.artifact, declare_names, declared, declared_spelling, declare_values, total > 1, is_const, node.span, state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], declare_types)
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
		name_text, _ := check_node_text(state, name_node)
		if !body_note_name(walker, name_text) {
			return
		}
		symbol, symbol_error := semantic.artifact_symbol(state.artifact, name_text, walker.scope, .Variable if !is_const else .Constant, 0, false, name_node.span)
		if symbol_error != .None || symbol == 0 {
			state.error = .Artifact_Failure
			return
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
}

// Records names without types so later uses defer instead of
// misreporting a name the source did declare.
// Declares names without value types, recording constant bindings
// as constants so nested bodies keep seeing them past the
// procedure boundary, matching file-level declarations.
body_declare_untyped :: proc(walker: ^Body_Walker, active: []syntax.Node, name_kids: []syntax.Node_ID, declared: semantic.Type_ID, is_const: bool) {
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
		if !body_note_name(walker, name_text) {
			return
		}
		symbol, symbol_error := semantic.artifact_symbol(state.artifact, name_text, walker.scope, .Constant if is_const else .Variable, 0, false, name_node.span)
		if symbol_error != .None || symbol == 0 {
			state.error = .Artifact_Failure
			return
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
// names report; anything else answers zero silently.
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
	resolved, resolve_error := resolve_type(state.artifact, walker.scope, state.snapshot, active, type_node)
	if resolve_error == .None && resolved.spec == 0 && resolved.pattern != 0 {
		return resolved.pattern, resolved.spelling
	}
	if resolve_error == .Undeclared_Name && check_defer_name(state, self_name, resolved.missing_name) {
		walker.deferred = true
		return 0, ""
	}
	if resolve_error == .Undeclared_Name {
		body_report_use(walker, resolved.missing_name, resolved.missing_span)
	}
	return 0, ""
}

// Declares local type aliases: each name rekindles to a type name
// with the resolved type, mirroring file-level aliases.
body_declare_alias :: proc(walker: ^Body_Walker, active: []syntax.Node, name_kids: []syntax.Node_ID, declared: semantic.Type_ID) {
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
		if !body_note_name(walker, name_text) {
			return
		}
		symbol, symbol_error := semantic.artifact_symbol(state.artifact, name_text, walker.scope, .Constant, 0, false, name_node.span)
		if symbol_error != .None || symbol == 0 {
			state.error = .Artifact_Failure
			return
		}
		if kind_error := semantic.artifact_assign_symbol_kind(state.artifact, symbol, .Type_Name); kind_error != .None {
			state.error = .Artifact_Failure
			return
		}
		if assign_error := semantic.artifact_assign_symbol_type(state.artifact, symbol, declared); assign_error != .None {
			state.error = .Artifact_Failure
			return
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
		value := check_eval(state, value_kids[i], walker.scratch)
		if state.error != .None {
			return
		}
		if !value.ok {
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
		filled, fill_ok := check_expand_value(state, evaluated[i], evaluated_spans[i], false, walker.scratch, entries[at:at + width])
		if !fill_ok || filled != width {
			return
		}
		for j := 0; j < filled; j += 1 {
			entry_spans[at] = evaluated_spans[i]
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
			kind, kind_error := semantic.symbol_kind(state.artifact, found)
			if kind_error != .None {
				state.error = .Artifact_Failure
				return
			}
			targets[i] = semantic.Assign_Target{name = name, span = target.span, type = symbol_type, mutable = kind == .Variable}
			continue
		}
		place := check_eval(state, target_kids[i], walker.scratch)
		if !body_fold_value(walker, place) {
			return
		}
		spelling, spelling_ok := check_node_text(state, target)
		if !spelling_ok {
			return
		}
		targets[i] = semantic.Assign_Target{name = spelling, span = target.span, type = place.operand.type, mutable = true}
	}
	for i := 0; i < total; i += 1 {
		declare_values[i] = semantic.Declare_Value{span = entry_spans[i], value = entries[i].operand, spelling = entries[i].spelling, folded = entries[i].folded, name = entries[i].name, poisoned = entries[i].poisoned, is_nil = entries[i].is_nil}
	}
	found, assign_error := semantic.check_assign(state.artifact, targets, declare_values, false, assign_op, op_node.span, node.span, state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, assign_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
}

// Checks one expression statement for findings, discarding the value.
body_check_expr :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) {
	state := walker.state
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
			return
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
	for i := 0; i < value_count; i += 1 {
		value := check_eval(state, values[i], walker.scratch)
		if !body_fold_value(walker, value) {
			return
		}
	}
}

// Checks one defer statement: declarations never defer; calls and
// assignments check through the ordinary entries and conclude
// cleanly; bare values evaluate for findings, then report. Blocks,
// control statements, and anything else stay silent.
body_check_defer :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) {
	state := walker.state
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
	#partial switch child_node.kind {
	case .Local_Declaration:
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
	walker.loops = 0
	walker.switches = 0
	walker.defers += 1
	_, ok := body_walk_branch(walker, active, id, false)
	walker.defers -= 1
	walker.loops = saved_loops
	walker.switches = saved_switches
	if state.error != .None {
		return
	}
	if !ok {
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
	if value_count == 1 && body_unwrap_call(active, values[0]) {
		body_check_expr(walker, active, id)
		if walker.reported || walker.deferred || state.error != .None {
			return
		}
		body_defer_clean(walker, defer_span)
		return
	}
	spelling := ""
	span := source.Span{}
	for i := 0; i < value_count; i += 1 {
		value := check_eval(state, values[i], walker.scratch)
		if !body_fold_value(walker, value) {
			return
		}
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
	found, defer_error := semantic.check_defer(true, spelling, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, defer_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
}

// Reports whether one deferred value unwraps through parentheses
// to a call expression.
body_unwrap_call :: proc(active: []syntax.Node, id: syntax.Node_ID) -> bool {
	current := id
	for {
		node, node_ok := check_at(active, current)
		if !node_ok {
			return false
		}
		if node.kind == .Call_Expression {
			return true
		}
		if node.kind != .Parenthesized_Expression {
			return false
		}
		kids: [BODY_KIDS]syntax.Node_ID
		count := body_child_ids(active, current, kids[:])
		if count < 0 {
			return false
		}
		inner: syntax.Node_ID
		for i := 0; i < count; i += 1 {
			inner_node, inner_ok := check_at(active, kids[i])
			if !inner_ok {
				return false
			}
			if inner_node.kind == .Operator {
				continue
			}
			if inner != 0 {
				return false
			}
			inner = kids[i]
		}
		if inner == 0 {
			return false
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
	saved_dead := walker.dead
	walker.diverged = false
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
		if child.kind == .Operator {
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
		case .Local_Declaration:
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
}

// Checks one `when` statement: the condition answers check_when
// and folds to its branch. Only the taken branch walks, in the
// enclosing scope so its declarations stay visible; anything
// untaken stays unchecked. Anything outside a value condition
// and block, do, or chained-conditional branches keeps the
// unchecked path.
body_check_when :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt) {
	state := walker.state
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
}

// Checks one branch statement: unlabeled breaks and continues
// answer placement from the loop and case depth and diverge on
// success; labeled breaks and continues resolve against the
// enclosing labels, then scope names, and diverge on success;
// anything else stays silent after reporting.
body_check_branch :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, is_last: bool) {
	state := walker.state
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
}

// Checks one labeled branch: the name resolves against the
// enclosing labels first, then scope names. A resolved label
// answers the semantic labeled-branch entry; an unresolved name
// reports through the ordinary use entry when undeclared, or the
// not-a-label entry when declared. Clean branches diverge.
body_check_labeled_branch :: proc(walker: ^Body_Walker, active: []syntax.Node, label: syntax.Node_ID, kind: semantic.Branch_Kind, span: source.Span) {
	state := walker.state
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
			body_report_use(walker, name, name_node.span)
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
}

// Checks one `for` statement: the header declares in the loop
// scope in source order, the body walks one deeper, and only
// unconditional loops inherit completion. Anything outside plain
// headers and block or do bodies keeps the unchecked path.
body_check_for :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt) {
	state := walker.state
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
			if iteration != 0 || seps >= 2 {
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
			case .Local_Declaration:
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
			case .Local_Declaration:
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
			#partial switch post_node.kind {
			case .Local_Declaration:
				body_check_local(walker, active, post)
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
	tree, tree_ok := body_walk_branch(walker, active, body, false)
	walker.loops -= 1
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
	state := walker.state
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
	name_kids: [BODY_KIDS]syntax.Node_ID
	name_count := body_expr_ids(active, bindings, name_kids[:])
	if name_count <= 0 {
		return false
	}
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
		return body_check_range_header(walker, active, iterable, names[:name_count], spans[:name_count])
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
	if evaluated.call_proc != 0 && !evaluated.gated && len(evaluated.spelling) > 0 {
		made, made_ok := check_call_result_count(state, evaluated.call_proc)
		if !made_ok {
			return false
		}
		if made == 0 {
			if !check_report_void_use(state, iterable_node.span, evaluated.spelling) {
				return false
			}
			evaluated.gated = true
		}
	}
	if evaluated.gated {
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
			}
		}
		return true
	}
	if check_is_multi_call(state, evaluated) {
		return body_check_splat_header(walker, names[:name_count], spans[:name_count], evaluated, iterable_node.span)
	}
	extra := source.Span{}
	if name_count > 2 {
		extra = spans[2]
	}
	types: [2]semantic.Type_ID
	found, iter_error := semantic.check_for_in(state.artifact, evaluated.operand, iterable_node.span, name_count, extra, state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], types[:])
	if !body_fold_report(walker, found, iter_error) {
		return false
	}
	if !check_drain(state, found) {
		return false
	}
	bound := name_count if name_count < 2 else 2
	for i := 0; i < bound; i += 1 {
		if names[i] == "_" || types[i] == 0 {
			continue
		}
		if !body_declare_name(walker, names[i], spans[i], types[i]) {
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
	poisoned := false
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
			poisoned = true
			continue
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
	if poisoned {
		return true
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
	}
	return true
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
	saved_dead := walker.dead
	saved_switches := walker.switches
	walker.diverged = false
	walker.dead = false
	walker.switches += 1
	defer {
		walker.scope = saved_scope
		state.scope = saved_scope
		if len(walker.declared) > saved_declared {
			resize(&walker.declared, saved_declared)
		}
		walker.diverged = saved_diverged
		walker.diverger = saved_diverger
		walker.diverge_branch = saved_branch
		walker.dead = saved_dead
		walker.switches = saved_switches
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
	if !text_ok || directive != "partial" {
		return false
	}
	inner_node, inner_ok := check_at(active, inner)
	if !inner_ok || inner_node.kind != .Type_Switch_Statement {
		return false
	}
	body_check_type_switch(walker, active, inner, stmt, true)
	if state.error != .None {
		return false
	}
	return true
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
	for i := 0; i < clause_count; i += 1 {
		child, child_ok := check_at(active, clause_kids[i])
		if !child_ok {
			return
		}
		if child.kind == .Operator {
			continue
		}
		if binding == 0 {
			binding = clause_kids[i]
		} else if tagged == 0 {
			tagged = clause_kids[i]
		} else {
			return
		}
	}
	if binding == 0 || tagged == 0 {
		return
	}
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
		case .Local_Declaration:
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
			return
		}
		clause_bodies[i] = case_body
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
	resolved, resolve_error := resolve_type(state.artifact, walker.scope, state.snapshot, active, id)
	if resolve_error == .None && resolved.spec == 0 && resolved.pattern != 0 {
		return semantic.Type_Switch_Case{type = resolved.pattern, span = node.span, spelling = resolved.spelling, kind = .Type}, resolved.pattern, true
	}
	if resolve_error == .Undeclared_Name {
		if check_defer_name(state, bind_name, resolved.missing_name) {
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
body_check_switch :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, stmt: ^semantic.Body_Stmt) {
	state := walker.state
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
		case .Local_Declaration:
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
		if !check_gate_call_value(state, &tagged, tag_node.span) {
			return
		}
		if tagged.gated {
			tag_gated = true
		} else {
			operand = tagged.operand
		}
	}
	clauses: [BODY_KIDS]syntax.Node_ID
	clause_count := 0
	body_node, body_ok := check_at(active, body)
	if !body_ok {
		return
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
			return
		}
		clause_bodies[i] = case_body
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
	if !tag_gated {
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

// Checks one return statement's values for findings. Arity against
// the signature stays outside; completion owns the paths.
// Checks one return statement: values evaluate and convert
// against the single result type, while bare returns fill named
// results only. Unresolvable result types keep values unchecked;
// anything else evaluates for findings only.
body_check_return :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) {
	state := walker.state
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
		return
	}
	evaluated: [BODY_KIDS]Check_Value
	evaluated_spans: [BODY_KIDS]source.Span
	for i := 0; i < value_count; i += 1 {
		value := check_eval(state, values[i], walker.scratch)
		if state.error != .None {
			return
		}
		if !value.ok {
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
		evaluated[i] = value
		target, target_ok := check_at(active, values[i])
		if target_ok {
			evaluated_spans[i] = target.span
		}
	}
	if walker.results.count == 0 {
		body_check_void_values(walker, node.span, evaluated[:value_count], evaluated_spans[:value_count])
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
		if entries[i].poisoned && entries[i].operand.type == 0 && !entries[i].is_nil {
			return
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
		return_values[i] = semantic.Declare_Value{span = entry_spans[i], value = entries[i].operand, spelling = entries[i].spelling, folded = entries[i].folded, name = entries[i].name, poisoned = entries[i].poisoned, is_nil = entries[i].is_nil}
	}
	found, return_error := semantic.check_return(state.artifact, walker.results.types[:walker.results.count], walker.results.spellings[:walker.results.count], walker.results.all_named, return_values, node.span, state.description, walker.scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, return_error) {
		return
	}
	if !check_drain(state, found) {
		return
	}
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
				if !check_report_void_use(state, spans[i], value.spelling) {
					return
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
		kept[kept_count] = semantic.Declare_Value{span = spans[i], value = value.operand, spelling = value.spelling, folded = value.folded, name = value.name, poisoned = !value.ok || value.poisoned || value.gated, is_nil = value.is_nil}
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

// Notes one body name, refusing duplicates within the walk.
body_note_name :: proc(walker: ^Body_Walker, name: string) -> bool {
	for declared in walker.declared {
		if declared == name {
			return true
		}
	}
	if append(&walker.declared, name) != 1 {
		walker.state.error = .Capacity
		return false
	}
	return true
}

// Declares one body name with its type, refusing duplicates within
// the body. Shadowing outer names is fine; only the walker's own
// set collides.
@(private="package")
body_declare_name :: proc(walker: ^Body_Walker, name: string, span: source.Span, type: semantic.Type_ID) -> bool {
	state := walker.state
	for declared in walker.declared {
		if declared == name {
			return false
		}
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



