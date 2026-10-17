package driver

import "core:mem"

import "../source"
import "../syntax"
import "../semantic"
import "../parser"
import "../diagnostic"

// Maximum body nodes parsed for return completion. Larger bodies
// keep the unchecked path.
BODY_NODES :: 2048

// One procedure result: whether every result binds a name.
Body_Results :: struct {
	count:     int,
	all_named: bool,
}

// Checks return completion for one non-generic procedure literal:
// valued procedures with unnamed results must return on every
// straight-line path. Void, named-result, and multi-result
// signatures conclude without examining the body; bodies holding
// anything outside plain statements and returns keep the unchecked
// path.
@(private="package")
check_proc_completion :: proc(state: ^Check_State, index: int, proc_type, body: syntax.Node_ID, nodes: []syntax.Node, scratch: mem.Allocator) -> (handled: bool, status: Check_Step) {
	results, results_ok := body_result_info(state, nodes, proc_type)
	if !results_ok {
		return true, .Skipped
	}
	if results.count == 0 || results.all_named {
		return true, .Checked
	}
	region, region_ok := check_at(nodes, body)
	if !region_ok {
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
	filled := 0
	for node in active {
		if node.parent != parsed.body {
			continue
		}
		#partial switch node.kind {
		case .Return_Statement:
			stmts[filled] = semantic.Body_Stmt{kind = .Return}
		case .Local_Declaration, .Assignment_Statement, .Expression_Statement, .Empty_Statement:
			stmts[filled] = semantic.Body_Stmt{kind = .Plain}
		case:
			return true, .Skipped
		}
		filled += 1
	}
	if region.span.end == 0 || region.span.end - 1 < region.span.start {
		return true, .Skipped
	}
	point := source.Span{region.span.file, region.span.end - 1, region.span.end}
	found, body_error := semantic.check_proc_body(state.decls[index].name, stmts, results.count, results.all_named, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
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

// Answers one signature's result count and whether every result
// binds a name. Anything outside a bare result list of named
// parameter declarations and bare types fails the shape.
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
	if item_count != 1 {
		return {}, false
	}
	item, item_ok := check_at(nodes, items[0])
	if !item_ok {
		return {}, false
	}
	if item.kind != .Parameter_Declaration {
		return {count = 1}, true
	}
	var: Sig_Param
	if !generic_read_param(state, nodes, items[0], &var) {
		return {}, false
	}
	return {count = 1, all_named = var.name_count > 0}, true
}
