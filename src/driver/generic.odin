package driver

import "core:mem"

import "../source"
import "../syntax"
import "../semantic"

// One recorded generic procedure: ordered call parameters with
// resolved patterns, declared variables in first-appearance order,
// the single result type, the procedure type on the symbol, and the
// raw convention text the procedure type was built with. Only set
// for declarations the signature builder fully resolved; anything
// else keeps the previous unchecked behavior with no findings.
Generic_Sig :: struct {
	set:        bool,
	params:     []semantic.Poly_Param,
	vars:       []semantic.Type_ID,
	result:     semantic.Type_ID,
	proc_type:  semantic.Type_ID,
	convention: string,
}

// Signature builder outcome: Record publishes a generic, Done ends
// the declaration without one, Deferred retries a later pass.
Generic_Outcome :: enum {
	Record,
	Done,
	Deferred,
}

// One `$` declaration site in signature order for duplicate
// detection. Repeats report with the first span as the previous
// label instead of resolving.
Poly_Site :: struct {
	name: string,
	span: source.Span,
}

// Maximum `$` sites scanned in one signature. More declarations
// fail the generic path without findings.
GENERIC_POLY_SITES :: 64

// Walks one type subtree collecting `$` declaration sites in source
// order and flagging nested procedure types, which stay outside
// generic signatures. Returns false when the walk overflows.
@(private="package")
generic_scan_poly :: proc(state: ^Check_State, nodes: []syntax.Node, root: syntax.Node_ID, sites: []Poly_Site, found: ^int, nested: ^bool, depth: int) -> bool {
	if depth > RESOLVE_DEPTH {
		return false
	}
	node, node_ok := check_at(nodes, root)
	if !node_ok {
		return false
	}
	if node.kind == .Polymorphic_Type {
		kids: [8]syntax.Node_ID
		count := check_children(nodes, root, kids[:])
		if count < 0 || count < 2 {
			return false
		}
		name_node, name_ok := check_at(nodes, kids[1])
		if !name_ok || name_node.kind != .Name {
			return false
		}
		text, text_ok := check_node_text(state, name_node)
		if !text_ok {
			return false
		}
		if found^ >= len(sites) {
			return false
		}
		sites[found^] = Poly_Site{text, name_node.span}
		found^ += 1
	}
	if node.kind == .Procedure_Type {
		nested^ = true
		return true
	}
	kids: [32]syntax.Node_ID
	count := check_children(nodes, root, kids[:])
	if count < 0 {
		return true
	}
	for i in 0..<count {
		if !generic_scan_poly(state, nodes, kids[i], sites, found, nested, depth + 1) {
			return false
		}
	}
	return true
}

// Reports a repeated `$` declaration with the plain variable name
// at the repeat span and the first declaration as a bare previous
// label, matching the direct-redeclaration shape.
@(private="package")
generic_report_redeclare :: proc(state: ^Check_State, name: string, span, prev_span: source.Span) -> bool {
	found, error := semantic.check_poly_redeclare(name, span, prev_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if error == .Exhausted {
		state.error = .Capacity
		return false
	}
	if error != .None {
		state.error = .Artifact_Failure
		return false
	}
	return check_drain(state, found)
}

// One parsed signature parameter before scope construction: binding
// names with spans in order, the type node, and the default value
// node when the declaration carries '='. Results reuse the same
// walk with defaults ignored.
Sig_Name :: struct {
	text: string,
	span: source.Span,
}

Sig_Param :: struct {
	names:      [16]Sig_Name,
	name_count: int,
	types:      syntax.Node_ID,
	default:    syntax.Node_ID,
}

// Maximum binding names expanded from one shared declaration.
// More names fail the generic path without findings.
GENERIC_PARAM_NAMES :: 16

// Reads one parameter or result declaration's names, type, and
// default nodes. Operators must read `:` or `: =` in order; bare
// `=` never declares. Anything else fails closed for generics.
@(private="package")
generic_read_param :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, out_param: ^Sig_Param) -> bool {
	node, node_ok := check_at(nodes, id)
	if !node_ok || node.kind != .Parameter_Declaration {
		return false
	}
	kids: [16]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 {
		return false
	}
	out_param^ = Sig_Param{}
	others: [4]syntax.Node_ID
	other_count := 0
	operators: [4]string
	operator_count := 0
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return false
		}
		#partial switch child.kind {
		case .Parameter_Prefix_List:
			prefix_kids: [8]syntax.Node_ID
			prefix_count := check_children(nodes, kids[i], prefix_kids[:])
			if prefix_count < 0 || prefix_count > 0 {
				return false
			}
		case .Name_List:
			name_kids: [34]syntax.Node_ID
			name_count := check_children(nodes, kids[i], name_kids[:])
			if name_count < 0 || name_count > GENERIC_PARAM_NAMES {
				return false
			}
			for j in 0..<name_count {
				name_node, name_ok := check_at(nodes, name_kids[j])
				if !name_ok || name_node.kind != .Name {
					return false
				}
				text, text_ok := check_node_text(state, name_node)
				if !text_ok {
					return false
				}
				out_param.names[out_param.name_count] = Sig_Name{text, name_node.span}
				out_param.name_count += 1
			}
		case .Operator:
			if operator_count >= len(operators) {
				return false
			}
			text, text_ok := check_node_text(state, child)
			if !text_ok || (text != ":" && text != "=") {
				return false
			}
			operators[operator_count] = text
			operator_count += 1
		case:
			if other_count >= len(others) {
				return false
			}
			others[other_count] = kids[i]
			other_count += 1
		}
	}
	if operator_count == 1 && operators[0] != ":" {
		return false
	}
	if operator_count == 2 && (operators[0] != ":" || operators[1] != "=") {
		return false
	}
	if operator_count > 2 {
		return false
	}
	if operator_count == 2 {
		if other_count > 2 || other_count == 0 {
			return false
		}
		if other_count == 2 {
			out_param.types = others[0]
		}
		out_param.default = others[other_count - 1]
		return true
	}
	if other_count != 1 {
		return false
	}
	if out_param.name_count == 0 {
		out_param.types = others[0]
		return true
	}
	if operator_count == 0 {
		return false
	}
	out_param.types = others[0]
	return true
}

// Signature parts for one generic declaration: ordered parameter
// declarations, the single result declaration when the list holds
// exactly one, the raw convention text, and the minted variables
// in first-appearance order.
Sig_Info :: struct {
	params:       [32]Sig_Param,
	param_count:  int,
	result:       Sig_Param,
	has_result:   bool,
	results:      [32]Sig_Param,
	result_count: int,
	convention:   string,
}

// Reads the procedure type's lists into signature parts: every
// parameter must be a plain named declaration, results read in
// order with bare types kept typeless, and where clauses, tags,
// and nested procedures stay outside. `result` mirrors the single
// result for the generic consumer; multi-result readers use
// `results`. Conventions record opaquely.
@(private="package")
generic_read_signature :: proc(state: ^Check_State, nodes: []syntax.Node, proc_type: syntax.Node_ID, info: ^Sig_Info) -> bool {
	info^ = Sig_Info{}
	type_kids: [10]syntax.Node_ID
	type_count := check_children(nodes, proc_type, type_kids[:])
	if type_count < 0 {
		return false
	}
	param_list, result_list: syntax.Node_ID
	for i in 0..<type_count {
		child, child_ok := check_at(nodes, type_kids[i])
		if !child_ok {
			return false
		}
		#partial switch child.kind {
		case .Calling_Convention:
			text, text_ok := check_node_text(state, child)
			if !text_ok {
				return false
			}
			info.convention = text
		case .Parameter_List:
			if param_list != 0 {
				return false
			}
			param_list = type_kids[i]
		case .Result_List:
			if result_list != 0 {
				return false
			}
			result_list = type_kids[i]
		case .Where_Clause, .Procedure_Tag_List:
			return false
		}
	}
	if param_list == 0 {
		return false
	}
	param_kids: [128]syntax.Node_ID
	param_count := check_children(nodes, param_list, param_kids[:])
	if param_count < 0 || param_count > len(info.params) {
		return false
	}
	for i in 0..<param_count {
		if !generic_read_param(state, nodes, param_kids[i], &info.params[i]) {
			return false
		}
		if info.params[i].name_count == 0 {
			return false
		}
	}
	info.param_count = param_count
	if result_list == 0 {
		return true
	}
	result_kids: [32]syntax.Node_ID
	result_count := check_children(nodes, result_list, result_kids[:])
	if result_count < 0 || result_count > len(info.results) {
		return false
	}
	for i in 0..<result_count {
		result_node, result_ok := check_at(nodes, result_kids[i])
		if !result_ok {
			return false
		}
		if result_node.kind == .Parameter_Declaration {
			if !generic_read_param(state, nodes, result_kids[i], &info.results[i]) {
				return false
			}
			if info.results[i].types == 0 {
				return false
			}
		} else {
			info.results[i] = Sig_Param{types = result_kids[i]}
		}
	}
	info.result_count = result_count
	if result_count == 1 {
		info.result = info.results[0]
		info.has_result = true
	}
	return true
}

// Reports an undeclared signature name through `check_use` at the
// name span, mirroring declared-type failures. The declaration ends
// without a generic record either way.
@(private="package")
generic_report_undeclared :: proc(state: ^Check_State, name: string, span: source.Span) -> bool {
	_, use_diagnostics, use_error := semantic.check_use(state.artifact, state.scope, name, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if use_error == .Exhausted {
		state.error = .Capacity
		return false
	}
	if use_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	return check_drain(state, use_diagnostics)
}

// One signature part's resolution: resolved patterns continue,
// reported names end the declaration after draining, and anything
// else ends it silently.
Resolve_Outcome :: enum {
	Resolved,
	Reported,
	Failed,
}

// Resolves one signature part in the shared `$` scope, collecting
// minted variables. Undeclared names report at their span;
// specializations and other failures end silently.
@(private="package")
generic_resolve_part :: proc(state: ^Check_State, scope: semantic.Scope_ID, nodes: []syntax.Node, root: syntax.Node_ID, minted: ^[dynamic]semantic.Type_ID) -> (resolved: Resolve_Result, outcome: Resolve_Outcome) {
	pattern, resolve_error := resolve_pattern(state.artifact, scope, state.snapshot, nodes, root, minted)
	if resolve_error == .Undeclared_Name {
		if !generic_report_undeclared(state, pattern.missing_name, pattern.missing_span) {
			return {}, .Failed
		}
		return {}, .Reported
	}
	if resolve_error != .None {
		return {}, .Failed
	}
	if pattern.spec != 0 {
		return {}, .Failed
	}
	return pattern, .Resolved
}

// Declares one procedure literal as a generic when its signature
// uses `$`: resolves patterns in a fresh scope, validates the
// result variables, and records parameters, variables, and the
// procedure type. Anything outside that shape ends the declaration
// without findings, preserving the unchecked path; handled tells
// the caller whether the value was a `$` procedure at all.
@(private="package")
generic_declare :: proc(state: ^Check_State, index: int, root: syntax.Node_ID, scratch: mem.Allocator) -> (handled: bool, status: Check_Step) {
	nodes := state.active
	root_node, root_ok := check_at(nodes, root)
	if !root_ok || root_node.kind != .Procedure_Expression {
		return false, .Checked
	}
	kids: [4]syntax.Node_ID
	count := check_children(nodes, root, kids[:])
	if count < 0 {
		return true, .Skipped
	}
	proc_type: syntax.Node_ID
	body: syntax.Node_ID
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return true, .Skipped
		}
		if child.kind == .Procedure_Type {
			if proc_type != 0 {
				return true, .Skipped
			}
			proc_type = kids[i]
		} else if child.kind == .Region {
			if body != 0 {
				return true, .Skipped
			}
			body = kids[i]
		}
	}
	if proc_type == 0 || body == 0 {
		return true, .Skipped
	}
	type_kids: [10]syntax.Node_ID
	type_count := check_children(nodes, proc_type, type_kids[:])
	if type_count < 0 {
		return true, .Skipped
	}
	site_buffer: [GENERIC_POLY_SITES]Poly_Site
	site_count := 0
	nested := false
	for i in 0..<type_count {
		child, child_ok := check_at(nodes, type_kids[i])
		if !child_ok {
			return true, .Skipped
		}
		if child.kind == .Where_Clause || child.kind == .Procedure_Tag_List {
			return true, .Skipped
		}
		if child.kind == .Parameter_List || child.kind == .Result_List {
			if !generic_scan_poly(state, nodes, type_kids[i], site_buffer[:], &site_count, &nested, 0) {
				return true, .Skipped
			}
		}
	}
	if site_count == 0 {
		return check_proc_completion(state, index, proc_type, body, nodes, scratch)
	}
	if nested {
		return true, .Skipped
	}
	for i in 1..<site_count {
		for j in 0..<i {
			if site_buffer[i].name != site_buffer[j].name {
				continue
			}
			if !generic_report_redeclare(state, site_buffer[i].name, site_buffer[i].span, site_buffer[j].span) {
				return true, .Skipped
			}
			return true, .Checked
		}
	}
	info: Sig_Info
	if !generic_read_signature(state, nodes, proc_type, &info) {
		return true, .Skipped
	}
	// Void, multi-result, and inferred-result shapes keep today's
	// unchecked path; only one resolved result records.
	if info.result_count != 1 {
		return true, .Skipped
	}
	sig_scope, scope_error := semantic.artifact_scope(state.artifact, state.scope, .Procedure)
	if scope_error != .None || sig_scope == 0 {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	minted := make([dynamic]semantic.Type_ID, 0, 8, state.allocator)
	if minted == nil {
		state.error = .Capacity
		return true, .Skipped
	}
	minted_done := false
	defer if !minted_done {
		delete(minted[:], state.allocator)
	}
	patterns: [32]Resolve_Result
	for i in 0..<info.param_count {
		if info.params[i].types == 0 && info.params[i].default == 0 {
			return true, .Skipped
		}
		if info.params[i].types != 0 {
			resolved, outcome := generic_resolve_part(state, sig_scope, nodes, info.params[i].types, &minted)
			if outcome == .Reported {
				return true, .Checked
			}
			if outcome == .Failed {
				return true, .Skipped
			}
			patterns[i] = resolved
		}
	}
	result_resolved, result_outcome := generic_resolve_part(state, sig_scope, nodes, info.result.types, &minted)
	if result_outcome == .Reported {
		return true, .Checked
	}
	if result_outcome == .Failed {
		return true, .Skipped
	}
	result_node, result_node_ok := check_at(nodes, info.result.types)
	if !result_node_ok {
		return true, .Skipped
	}
	found_diagnostics, poly_error := semantic.check_poly_result(state.artifact, minted[:], result_resolved.pattern, result_node.span, {}, false, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if poly_error == .Exhausted {
		state.error = .Capacity
		return true, .Skipped
	}
	if poly_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	if !check_drain(state, found_diagnostics) {
		return true, .Skipped
	}
	if found_diagnostics > 0 {
		return true, .Checked
	}
	defaults: [32]semantic.Operand
	for i in 0..<info.param_count {
		if info.params[i].default == 0 {
			continue
		}
		value := check_eval(state, info.params[i].default, scratch)
		if value.deferred {
			return true, .Deferred
		}
		if value.poisoned || !value.ok {
			return true, .Skipped
		}
		defaults[i] = value.operand
	}
	params_scope, params_error := semantic.artifact_scope(state.artifact, state.scope, .Block)
	if params_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	results_scope, results_error := semantic.artifact_scope(state.artifact, state.scope, .Block)
	if results_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	total := 0
	for i in 0..<info.param_count {
		total += info.params[i].name_count
	}
	call_params: []semantic.Poly_Param
	if total > 0 {
		call_params = make([]semantic.Poly_Param, total, state.allocator)
		if call_params == nil {
			state.error = .Capacity
			return true, .Skipped
		}
	}
	call_params_done := false
	defer if !call_params_done && call_params != nil {
		delete(call_params, state.allocator)
	}
	slot := 0
	for i in 0..<info.param_count {
		pattern := patterns[i].pattern
		if info.params[i].types == 0 {
			pattern = defaults[i].type
		}
		if pattern == 0 {
			return true, .Skipped
		}
		for j in 0..<info.params[i].name_count {
			_, symbol_error := semantic.artifact_symbol(state.artifact, info.params[i].names[j].text, params_scope, .Variable, pattern, false, info.params[i].names[j].span)
			if symbol_error != .None {
				state.error = .Artifact_Failure
				return true, .Skipped
			}
			default_span := source.Span{}
			default_spelling := ""
			if info.params[i].default != 0 {
				default_node, default_ok := check_at(nodes, info.params[i].default)
				if !default_ok {
					return true, .Skipped
				}
				default_span = default_node.span
			spelling_text, spelling_ok := check_node_text(state, default_node)
			if !spelling_ok {
				return true, .Skipped
			}
			default_spelling = spelling_text
			}
			call_params[slot] = semantic.Poly_Param{
				name = info.params[i].names[j].text,
				pattern = pattern,
				spec = patterns[i].spec,
				spelling = patterns[i].spelling,
				spec_spelling = "",
				has_default = info.params[i].default != 0,
				default = defaults[i],
				default_span = default_span,
				default_spelling = default_spelling,
			}
			slot += 1
		}
	}
	result_name := "result"
	if info.result.name_count > 0 {
		result_name = info.result.names[0].text
	}
	_, result_symbol_error := semantic.artifact_symbol(state.artifact, result_name, results_scope, .Variable, result_resolved.pattern, false, result_node.span)
	if result_symbol_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	proc_id, proc_error := semantic.artifact_proc(state.artifact, params_scope, results_scope, info.convention)
	if proc_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	if assign_error := semantic.artifact_assign_symbol_type(state.artifact, state.symbols[index], proc_id); assign_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	state.generics[index] = Generic_Sig{set = true, params = call_params, vars = minted[:], result = result_resolved.pattern, proc_type = proc_id, convention = info.convention}
	call_params_done = true
	minted_done = true
	return true, .Checked
}

// Maximum call arguments expanded in one generic call. More
// arguments fail the call path without findings.
GENERIC_CALL_ARGS :: 128

// Reads one call argument's name and value: named arguments carry
// their identifier, positional ones an empty name. Spreads and
// non-identifier names fail the call path.
@(private="package")
generic_read_argument :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, name: ^string, value: ^syntax.Node_ID) -> bool {
	node, node_ok := check_at(nodes, id)
	if !node_ok {
		return false
	}
	if node.kind == .Spread_Argument {
		return false
	}
	if node.kind == .Named_Argument {
		kids: [4]syntax.Node_ID
		count := check_children(nodes, id, kids[:])
		if count != 3 {
			return false
		}
		name_node, name_ok := check_at(nodes, kids[0])
		if !name_ok || name_node.kind != .Identifier_Expression {
			return false
		}
		text, text_ok := check_node_text(state, name_node)
		if !text_ok {
			return false
		}
		name^ = text
		value^ = kids[2]
		return true
	}
	name^ = ""
	value^ = id
	return true
}

// One evaluated call-argument batch: ready answers through the
// checker; deferred retries the call, skipped keeps the unchecked
// path, and ready lists check with expansion applied.
Call_Args_Outcome :: enum {
	Ready,
	Deferred,
	Skipped,
}

// Evaluates one call expression's arguments in order with per-node
// spans, spellings, and folds, fanning positional multi-result
// calls out per result. Named arguments span the whole `name =
// value` shape while the spelling keeps the value text; folds copy
// out of the shared scratch buffer so every argument keeps its own
// rendering. Named multi-result arguments report at the value span
// without fanning, and void arguments report the void use. Deferred
// values retry the call, while unevaluated and already-reported
// values count as already reported so arity still checks. Answers
// the expanded list on the state allocator for the caller to
// delete; anything unreadable skips the call silently.
@(private="package")
check_expand_call_args :: proc(state: ^Check_State, nodes: []syntax.Node, arguments: []syntax.Node_ID, scratch: mem.Allocator) -> (expanded: []semantic.Call_Argument, outcome: Call_Args_Outcome) {
	if len(arguments) > GENERIC_CALL_ARGS {
		return nil, .Skipped
	}
	values: [GENERIC_CALL_ARGS]Check_Value
	names: [GENERIC_CALL_ARGS]string
	spellings: [GENERIC_CALL_ARGS]string
	folded: [GENERIC_CALL_ARGS]string
	target_spans: [GENERIC_CALL_ARGS]source.Span
	arg_spans: [GENERIC_CALL_ARGS]source.Span
	for i in 0..<len(arguments) {
		name := ""
		target: syntax.Node_ID
		if !generic_read_argument(state, nodes, arguments[i], &name, &target) {
			return nil, .Skipped
		}
		value := check_eval(state, target, scratch)
		if value.deferred {
			return nil, .Deferred
		}
		arg_node, arg_ok := check_at(nodes, arguments[i])
		if !arg_ok {
			return nil, .Skipped
		}
		target_node, target_ok := check_at(nodes, target)
		if !target_ok {
			return nil, .Skipped
		}
		spelling, spelling_ok := check_node_text(state, target_node)
		if !spelling_ok {
			return nil, .Skipped
		}
		live := value.folded
		if len(live) > 0 {
			held := make([]u8, len(live), scratch)
			if held == nil {
				state.error = .Capacity
				return nil, .Skipped
			}
			copy(held, live)
			live = string(held)
		}
		if value.ok && value.call_proc != 0 && !value.gated {
			count, count_ok := check_call_result_count(state, value.call_proc)
			if !count_ok {
				return nil, .Skipped
			}
			if count == 0 {
				if !check_report_void_use(state, target_node.span, spelling) {
					return nil, .Skipped
				}
				value.gated = true
			} else if count > 1 && len(name) > 0 {
				if !check_report_multi_use(state, target_node.span, spelling, count) {
					return nil, .Skipped
				}
				value.gated = true
			}
		}
		values[i] = value
		names[i] = name
		spellings[i] = spelling
		folded[i] = live
		target_spans[i] = target_node.span
		arg_spans[i] = arg_node.span
	}
	total := 0
	for i in 0..<len(arguments) {
		width := 1
		if len(names[i]) == 0 {
			width = check_expansion_width(state, values[i])
		}
		total += width
	}
	expanded_list := make([]semantic.Call_Argument, total, state.allocator)
	if total > 0 && expanded_list == nil {
		state.error = .Capacity
		return nil, .Skipped
	}
	at := 0
	for i in 0..<len(arguments) {
		if len(names[i]) != 0 {
			expanded_list[at] = semantic.Call_Argument{name = names[i], value = values[i].operand, spelling = spellings[i], span = target_spans[i], folded = folded[i], arg_span = arg_spans[i], poisoned = !values[i].ok || values[i].poisoned || values[i].gated}
			at += 1
			continue
		}
		width := check_expansion_width(state, values[i])
		entries := make([]Expanded_Entry, width, scratch)
		if entries == nil {
			state.error = .Capacity
			if expanded_list != nil {
				delete(expanded_list, state.allocator)
			}
			return nil, .Skipped
		}
		filled, fill_ok := check_expand_value(state, values[i], target_spans[i], true, scratch, entries)
		if !fill_ok || filled != width {
			if expanded_list != nil {
				delete(expanded_list, state.allocator)
			}
			return nil, .Skipped
		}
		for j in 0..<filled {
			expanded_list[at] = semantic.Call_Argument{value = entries[j].operand, spelling = entries[j].spelling, folded = entries[j].folded, span = target_spans[i], arg_span = target_spans[i], poisoned = entries[j].poisoned}
			at += 1
		}
	}
	return expanded_list, .Ready
}

// Checks one call expression against a recorded generic: resolves
// the callee, evaluates arguments in order, and answers the
// instantiated result through `check_poly_call`. Anything outside
// recorded generics falls through to the direct call path.
@(private="package")
check_generic_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	kids: [4]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 1 || count > 2 {
		return {ok = false}
	}
	callee, callee_ok := check_at(nodes, kids[0])
	if !callee_ok {
		return {ok = false}
	}
	if callee.kind != .Identifier_Expression {
		return check_indirect_call(state, node, kids[0], scratch)
	}
	text, text_ok := check_node_text(state, callee)
	if !text_ok || len(text) == 0 {
		return {ok = false}
	}
	found, lookup_error := semantic.lookup_name(state.artifact, state.scope, text)
	if lookup_error == .Unresolved || (lookup_error == .None && found == 0) {
		// Unresolvable callees keep the unchecked path: silent
		// skip, no findings.
		return {ok = false}
	}
	if lookup_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	symbol_type, type_error := semantic.symbol_type(state.artifact, found)
	if type_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if symbol_type == 0 {
		return {deferred = true, ok = true}
	}
	index := -1
	for i in 0..<len(state.symbols) {
		if state.symbols[i] == found {
			index = i
			break
		}
	}
	if index < 0 || !state.generics[index].set {
		return check_direct_call(state, node, id, text, symbol_type, scratch)
	}
	record := state.generics[index]
	arguments: [GENERIC_CALL_ARGS]syntax.Node_ID
	argument_count := 0
	if count == 2 {
		list, list_ok := check_at(nodes, kids[1])
		if !list_ok || list.kind != .Argument_List {
			return {ok = false}
		}
		argument_count = check_children(nodes, kids[1], arguments[:])
		if argument_count < 0 || argument_count > GENERIC_CALL_ARGS {
			return {ok = false}
		}
	}
	call_arguments, args_outcome := check_expand_call_args(state, nodes, arguments[:argument_count], scratch)
	defer if call_arguments != nil {
		delete(call_arguments, state.allocator)
	}
	switch args_outcome {
	case .Deferred:
		return {deferred = true, ok = true}
	case .Skipped:
		return {ok = false}
	case .Ready:
	}
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	answer, answer_diagnostics, answer_error := semantic.check_poly_call(state.artifact, text, record.params, record.vars, record.result, nil, call_arguments, node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if answer_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	failed := answer_error != .None || check_error_reported(state, answer_diagnostics)
	if !check_drain(state, answer_diagnostics) {
		return {ok = false}
	}
	if failed {
		return {spelling = call_text, poisoned = true, ok = true}
	}
	folded := ""
	if answer.constant != 0 {
		folded = check_folded(state, answer.constant)
	}
	return {operand = answer, spelling = call_text, folded = folded, ok = true}
}

// Checks one call expression against a concrete procedure type:
// evaluates arguments in order and answers through `check_call`.
// Void calls answer with no operand and multi-result calls with
// the first result, both carrying the callee type so value lists
// can fan out per result; findings poison the value instead, which
// still expands. Non-procedure, polymorphic, and otherwise
// uncountable callees keep the unchecked path.
@(private="package")
check_direct_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, name: string, symbol_type: semantic.Type_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	results, count_error := semantic.proc_result_count(state.artifact, symbol_type)
	if count_error != .None {
		return {ok = false}
	}
	kids: [4]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 1 || count > 2 {
		return {ok = false}
	}
	arguments: [GENERIC_CALL_ARGS]syntax.Node_ID
	argument_count := 0
	if count == 2 {
		list, list_ok := check_at(nodes, kids[1])
		if !list_ok || list.kind != .Argument_List {
			return {ok = false}
		}
		argument_count = check_children(nodes, kids[1], arguments[:])
		if argument_count < 0 || argument_count > GENERIC_CALL_ARGS {
			return {ok = false}
		}
	}
	call_arguments, args_outcome := check_expand_call_args(state, nodes, arguments[:argument_count], scratch)
	defer if call_arguments != nil {
		delete(call_arguments, state.allocator)
	}
	switch args_outcome {
	case .Deferred:
		return {deferred = true, ok = true}
	case .Skipped:
		return {ok = false}
	case .Ready:
	}
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	answer, answer_diagnostics, answer_error := semantic.check_call(state.artifact, symbol_type, name, call_arguments, node.span, nil, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if answer_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	failed := answer_error != .None || check_error_reported(state, answer_diagnostics)
	if !check_drain(state, answer_diagnostics) {
		return {ok = false}
	}
	if failed {
		return {spelling = call_text, poisoned = true, ok = true, call_proc = symbol_type}
	}
	if results == 0 {
		return {spelling = call_text, ok = true, call_proc = symbol_type}
	}
	return {operand = answer, spelling = call_text, ok = true, call_proc = symbol_type}
}

// Gates one indirect call's callee expression: void and
// multi-result callees report at the callee span, and the outer
// call never runs. Anything else keeps the unchecked path.
@(private="package")
check_indirect_call :: proc(state: ^Check_State, node: syntax.Node, callee: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	callee_node, callee_ok := check_at(nodes, callee)
	if !callee_ok {
		return {ok = false}
	}
	value := check_eval(state, callee, scratch)
	if state.error != .None {
		return {ok = false}
	}
	if !value.ok || value.deferred || value.poisoned {
		return {ok = false}
	}
	_, gate_ok := check_gate_call_value(state, value, callee_node.span)
	if !gate_ok {
		return {ok = false}
	}
	return {ok = false}
}

