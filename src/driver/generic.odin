package driver

import "core:mem"

import "../source"
import "../syntax"
import "../diagnostic"
import "../semantic"

// One recorded generic procedure: ordered call parameters with
// resolved patterns, declared variables in first-appearance order,
// the single result type (0 for void), the procedure type on the
// symbol, and the raw convention text the procedure type was built
// with. Only set for declarations the signature builder fully
// resolved; anything else keeps the previous unchecked behavior
// with no findings. `$N` array lengths record one dependency per
// dependent slot with a `[0]` placeholder pattern; calls
// materialize the bound goals.
Generic_Sig :: struct {
	set:        bool,
	params:     []semantic.Poly_Param,
	vars:       []semantic.Type_ID,
	result:     semantic.Type_ID,
	proc_type:  semantic.Type_ID,
	convention: string,
	lengths:    []Poly_Length,
	// Body-walk state: the scope enclosing the declaration feeds
	// the walk's lookup parent. Each unique instantiation walks
	// once, keyed by hash of its substituted slot patterns; the
	// key goes up before walking so recursion and call retries
	// never re-walk. Reported body spans suppress repeat findings
	// at already-reported spans across instantiations, first
	// wording wins. Both lists stop the declaration's walks when
	// full, keeping silent. Uncalled declarations never walk and
	// keep silent.
	scope:          semantic.Scope_ID,
	walked:         [GENERIC_INSTANTIATION_WALKS]u64,
	walked_count:   int,
	reported:       [GENERIC_INSTANTIATION_WALKS]source.Span,
	reported_count: int,
}

// One retained procedure group entry in source order: the node
// kind selects the membership rule, the span locates findings,
// the identifier text (borrowed view text, empty otherwise) names
// members for duplicate and use checking, and the symbol holds
// the record-time lookup result (0 for selectors, undeclared
// names, and anything lookup never answers).
Group_Entry :: struct {
	kind:   syntax.Kind,
	span:   source.Span,
	text:   string,
	symbol: semantic.Symbol_ID,
}

// One procedure group's membership in source order: the group
// span anchors the empty diagnostic, the legality flag marks
// constant declarations (the only legal position; illegal
// positions report the use finding and skip member validation),
// collapsed member symbols route calls (first occurrence wins,
// unresolvable entries keep zero and never collapse), and every
// retained entry feeds the post-pass membership validation. The
// list stays empty when the shape is not a group. Member symbols
// are stable artifact IDs, so calls resolve member types then;
// only single resolved members route calls, anything else keeps
// the unchecked path.
Group_Sig :: struct {
	set:     bool,
	legal:   bool,
	span:    source.Span,
	members: []semantic.Symbol_ID,
	entries: []Group_Entry,
}

// One overload-candidate member for shape duplication checks:
// the resolved symbol, its procedure type, its declaration
// index (-1 when no file declaration owns it), its entry text,
// and its entry span locating tool-failure fallbacks.
Group_Proc :: struct {
	symbol:    semantic.Symbol_ID,
	proc_type: semantic.Type_ID,
	decl:      int,
	text:      string,
	span:      source.Span,
}

// Records one procedure group declaration's membership for call
// routing and post-pass validation. Runs once per declaration:
// entries are syntactic, so every pass would record the same
// outcome. Anything outside the group shape (missing nodes,
// overflowed children, allocation failure) keeps the record
// unset, so the group keeps today's unchecked behavior; no state
// error ever lands here, since the record only enables routing
// and must not conclude the declaration either way.
@(private="package")
generic_group_record :: proc(state: ^Check_State, index: int, root: syntax.Node_ID) {
	if index < 0 || index >= len(state.groups) {
		return
	}
	if state.groups[index].set {
		return
	}
	nodes := state.active
	group, group_ok := check_at(nodes, root)
	if !group_ok || group.kind != .Procedure_Group {
		return
	}
	kids: [65]syntax.Node_ID
	count := check_children(nodes, root, kids[:])
	if count < 0 {
		return
	}
	members := make([]semantic.Symbol_ID, count, state.allocator)
	entries := make([]Group_Entry, count, state.allocator)
	if count > 0 && (members == nil || entries == nil) {
		return
	}
	kept, stored := 0, 0
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok || child.kind == .Operator {
			continue
		}
		entry := Group_Entry{kind = child.kind, span = child.span}
		member: semantic.Symbol_ID
		if child.kind == .Identifier_Expression {
			if text, text_ok := check_node_text(state, child); text_ok && len(text) > 0 {
				entry.text = text
				found, lookup_error := semantic.lookup_name(state.artifact, state.scope, text)
				if lookup_error == .None {
					member = found
				}
			}
		}
		duplicate := false
		if member != 0 {
			for j in 0..<kept {
				if members[j] == member {
					duplicate = true
					break
				}
			}
		}
		entry.symbol = member
		entries[stored] = entry
		stored += 1
		if duplicate {
			continue
		}
		members[kept] = member
		kept += 1
	}
	state.groups[index] = Group_Sig{set = true, legal = state.decls[index].form == .Constant, span = group.span, members = members[:kept], entries = entries[:stored]}
}

// Membership finding code for every group declaration
// diagnostic: empty groups, invalid entries, duplicate members,
// and undeclared member names.
GROUP_FINDING_CODE :: "SEM030"

// Reports one group entry shape with the reference kind noun:
// calls, literals, parentheses, procedure literals (located
// zero-width at the entry start, matching the reference), unary,
// and binary expressions. Anything else keeps the grammar's eager
// finding, so unclassified shapes still fail closed there.
@(private="package")
generic_group_entity :: proc(state: ^Check_State, span: source.Span, noun: string, zero: bool) -> bool {
	at := span
	if zero {
		at.end = at.start
	}
	before := "Expected a valid entity name in procedure group, got "
	composed: [256]u8
	if len(before) + len(noun) > len(composed) {
		state.error = .Capacity
		return false
	}
	copy(composed[:], before)
	copy(composed[len(before):], noun)
	return check_report(state, at, GROUP_FINDING_CODE, string(composed[:len(before) + len(noun)]))
}

// Reports one repeated group member at the later occurrence.
@(private="package")
generic_group_previous :: proc(state: ^Check_State, span: source.Span, name: string) -> bool {
	before := "Previous use of `"
	after := "` in procedure group"
	composed: [256]u8
	if len(before) + len(name) + len(after) > len(composed) {
		state.error = .Capacity
		return false
	}
	copy(composed[:], before)
	copy(composed[len(before):], name)
	copy(composed[len(before) + len(name):], after)
	return check_report(state, span, GROUP_FINDING_CODE, string(composed[:len(before) + len(name) + len(after)]))
}

// Validates one identifier group entry against final names and
// types. Boolean keywords and nil name builtin constants, which
// are entities but never procedures. Unresolvable names report
// through the ordinary use path. Generic and procedure members
// route; members naming another group report the identifier
// shape. Unknowable members stay silent, variable members report
// the got-type shape with the rendered member type (unrenderable
// types keep the entity shape), and every other entity reports
// the procedure entity shape. Answers false only on tool
// failure.
@(private="package")
generic_group_member_valid :: proc(state: ^Check_State, entry: Group_Entry) -> bool {
	if entry.text == "true" || entry.text == "false" || entry.text == "nil" {
		return check_report(state, entry.span, GROUP_FINDING_CODE, "Expected a procedure entity")
	}
	found, lookup_error := semantic.lookup_name(state.artifact, state.scope, entry.text)
	if lookup_error == .Unresolved || (lookup_error == .None && found == 0) {
		used, use_diagnostics, use_error := semantic.check_use(state.artifact, state.scope, entry.text, entry.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		_ = used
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
	if lookup_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	index := generic_decl_index(state, found)
	if index >= 0 {
		if index < len(state.generics) && state.generics[index].set {
			return true
		}
		if index < len(state.groups) && state.groups[index].set && state.groups[index].legal {
			return generic_group_entity(state, entry.span, "identifier", false)
		}
	}
	kind, kind_error := semantic.symbol_kind(state.artifact, found)
	if kind_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	if kind == .Procedure {
		return true
	}
	if kind == .Procedure_Group {
		return generic_group_entity(state, entry.span, "identifier", false)
	}
	member_type, type_error := semantic.symbol_type(state.artifact, found)
	if type_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	if member_type == 0 {
		return true
	}
	info, info_error := semantic.type_info(state.artifact, member_type)
	if info_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	if info.kind == .Proc {
		return true
	}
	if kind == .Variable {
		// The render scratch lives only for this finding: member
		// validation runs once names and types are final, and
		// invalid members are already the rare path.
		buf: [1024]u8
		arena: mem.Arena
		mem.arena_init(&arena, buf[:])
		scratch := mem.arena_allocator(&arena)
		spelling, spelling_ok := semantic.render_member_type(state.artifact, member_type, state.description, scratch)
		if !spelling_ok {
			return check_report(state, entry.span, GROUP_FINDING_CODE, "Expected a procedure entity")
		}
		return generic_group_member_spelling(state, entry.span, spelling)
	}
	return check_report(state, entry.span, GROUP_FINDING_CODE, "Expected a procedure entity")
}

// Reports one non-procedure variable member with the reference
// type spelling. Overlong spellings keep the entity shape, so
// every invalid member still reports a finding.
@(private="package")
generic_group_member_spelling :: proc(state: ^Check_State, span: source.Span, spelling: string) -> bool {
	before := "Expected a procedure, got "
	composed: [256]u8
	if len(before) + len(spelling) > len(composed) {
		return check_report(state, span, GROUP_FINDING_CODE, "Expected a procedure entity")
	}
	copy(composed[:], before)
	copy(composed[len(before):], spelling)
	return check_report(state, span, GROUP_FINDING_CODE, string(composed[:len(before) + len(spelling)]))
}

// Validates every recorded procedure group's membership once
// names and types are final. Empty groups report at the `proc`
// keyword; later duplicate occurrences report the previous-use
// shape; selector entries keep the unchecked path since imports
// stay unscoped. Answers false only on tool failure.
@(private="package")
generic_group_validate :: proc(state: ^Check_State) -> bool {
	for i in 0..<len(state.groups) {
		group := state.groups[i]
		if !group.set {
			continue
		}
		if len(group.entries) == 0 {
			point := source.Span{group.span.file, group.span.start, group.span.start}
			if !check_report(state, point, GROUP_FINDING_CODE, "Expected a least 1 argument in a procedure group") {
				return false
			}
			continue
		}
		if !group.legal {
			continue
		}
		seen: [65]semantic.Symbol_ID
		seen_count := 0
		for entry in group.entries {
			if entry.kind == .Operator || entry.kind == .Selector_Expression {
				continue
			}
			if entry.kind != .Identifier_Expression {
				noun, zero, mapped := "", false, true
				#partial switch entry.kind {
				case .Call_Expression:
					noun = "call expression"
				case .Literal_Expression:
					noun = "basic literal"
				case .Parenthesized_Expression:
					noun = "parentheses expression"
				case .Procedure_Expression:
					noun = "procedure literal"
					zero = true
				case .Unary_Expression:
					noun = "unary expression"
				case .Binary_Expression:
					noun = "binary expression"
				case:
					mapped = false
				}
				if mapped && !generic_group_entity(state, entry.span, noun, zero) {
					return false
				}
				continue
			}
			duplicate := false
			if entry.symbol != 0 {
				for j in 0..<seen_count {
					if seen[j] == entry.symbol {
						duplicate = true
						break
					}
				}
			}
			if duplicate {
				if !generic_group_previous(state, entry.span, entry.text) {
					return false
				}
				continue
			}
			if entry.symbol != 0 && seen_count < len(seen) {
				seen[seen_count] = entry.symbol
				seen_count += 1
			}
			if !generic_group_member_valid(state, entry) {
				return false
			}
		}
		if i < len(state.decls) {
			if !generic_group_shape_duplicates(state, group, state.decls[i].name) {
				return false
			}
		}
	}
	return true
}

// Reports overloads with identical shapes in one legal group:
// same parameter and result types report the same-type shape,
// same parameters with different results report the parameters
// shape, each at the first member with one previous note per
// later duplicate. Exact-duplicate symbols belong to the
// previous-use shape and never reach here; members without a
// resolved procedure type stay silent. Answers false only on
// tool failure.
@(private="package")
generic_group_shape_duplicates :: proc(state: ^Check_State, group: Group_Sig, name: string) -> bool {
	procs: [65]Group_Proc
	proc_count := 0
	for entry in group.entries {
		if entry.kind != .Identifier_Expression || len(entry.text) == 0 {
			continue
		}
		found, lookup_error := semantic.lookup_name(state.artifact, state.scope, entry.text)
		if lookup_error != .None || found == 0 {
			continue
		}
		duplicate := false
		for j in 0..<proc_count {
			if procs[j].symbol == found {
				duplicate = true
				break
			}
		}
		if duplicate {
			continue
		}
		member_type, type_error := semantic.symbol_type(state.artifact, found)
		if type_error != .None {
			state.error = .Artifact_Failure
			return false
		}
		if member_type == 0 {
			continue
		}
		info, info_error := semantic.type_info(state.artifact, member_type)
		if info_error != .None {
			state.error = .Artifact_Failure
			return false
		}
		if info.kind != .Proc {
			continue
		}
		if proc_count < len(procs) {
			procs[proc_count] = Group_Proc{symbol = found, proc_type = member_type, decl = generic_decl_index(state, found), text = entry.text, span = entry.span}
			proc_count += 1
		}
	}
	listed: [65]bool
	for i in 0..<proc_count {
		if i < len(listed) && listed[i] {
			continue
		}
		dups: [65]int
		dup_count := 0
		same := false
		for j in i + 1..<proc_count {
			params, results, match_error := semantic.proc_shape_match(state.artifact, procs[i].proc_type, procs[j].proc_type)
			if match_error != .None {
				state.error = .Artifact_Failure
				return false
			}
			if !params {
				continue
			}
			same = same || results
			if dup_count < len(dups) {
				dups[dup_count] = j
				dup_count += 1
			}
			if j < len(listed) {
				listed[j] = true
			}
		}
		if dup_count == 0 {
			continue
		}
		if !generic_group_shape_duplicate(state, name, procs[i], procs[:proc_count], dups[:dup_count], same) {
			return false
		}
	}
	return true
}

// Reports one shape-duplicated overload at its declaration name
// start with one previous-procedure note per later duplicate.
// The note scratch lives only for this finding; overlong text
// fails the check instead of truncating a finding.
@(private="package")
generic_group_shape_duplicate :: proc(state: ^Check_State, name: string, first: Group_Proc, procs: []Group_Proc, dups: []int, same: bool) -> bool {
	before := "Overloaded procedure '"
	middle_same := "' has the same type as another procedure in the procedure group '"
	middle_params := "' has the same parameters but different results in the procedure group '"
	after := "'"
	middle := middle_params
	if same {
		middle = middle_same
	}
	composed: [512]u8
	need := len(before) + len(first.text) + len(middle) + len(name) + len(after)
	if need > len(composed) {
		state.error = .Capacity
		return false
	}
	at := copy(composed[:], before)
	at += copy(composed[at:], first.text)
	at += copy(composed[at:], middle)
	at += copy(composed[at:], name)
	at += copy(composed[at:], after)
	point := source.Span{first.span.file, first.span.start, first.span.start}
	if first.decl >= 0 && first.decl < len(state.decls) {
		name_span := state.decls[first.decl].name_span
		point = source.Span{name_span.file, name_span.start, name_span.start}
	}
	buf: [1024]u8
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	scratch := mem.arena_allocator(&arena)
	if state.msg_used >= len(state.messages) || state.note_used + len(dups) > len(state.notes) {
		state.error = .Capacity
		return false
	}
	text, text_ok := check_pool_copy(state, string(composed[:need]))
	if !text_ok {
		state.error = .Capacity
		return false
	}
	first_note := state.note_used
	for j in dups {
		note_span := procs[j].span
		if procs[j].decl >= 0 && procs[j].decl < len(state.decls) {
			note_span = state.decls[procs[j].decl].name_span
		}
		site, site_ok := group_member_location(state, note_span, scratch)
		if !site_ok {
			state.error = .Capacity
			return false
		}
		note_before := "\tprevious procedure at "
		note_buf: [512]u8
		if len(note_before) + len(site) > len(note_buf) {
			state.error = .Capacity
			return false
		}
		note_at := copy(note_buf[:], note_before)
		note_at += copy(note_buf[note_at:], site)
		note_text, note_ok := check_pool_copy(state, string(note_buf[:note_at]))
		if !note_ok {
			state.error = .Capacity
			return false
		}
		state.notes[state.note_used] = note_text
		state.note_used += 1
	}
	state.messages[state.msg_used] = diagnostic.Message{GROUP_FINDING_CODE, .Error, point, text, nil, state.notes[first_note:state.note_used], ""}
	state.msg_used += 1
	return true
}

// Answers the current file's package clause name for qualified
// group member display. Anything unreadable fails closed with
// no name.
@(private="package", require_results)
group_package_name :: proc(state: ^Check_State) -> (string, bool) {
	nodes := state.outline
	for i in 0..<len(nodes) {
		if nodes[i].kind != .Package_Clause {
			continue
		}
		for child in nodes {
			if int(child.parent) - 1 != i || child.kind != .Name {
				continue
			}
			view, view_error := source.view(state.snapshot)
			if view_error != .None || child.span.end > u64(len(view.text)) {
				return "", false
			}
			return view.text[child.span.start:child.span.end], true
		}
		return "", false
	}
	return "", false
}

// Composes one member's declaration site (`path(line:col)`)
// from its name span for group candidate display. Anything
// unreadable fails closed.
@(private="package", require_results)
group_member_location :: proc(state: ^Check_State, name_span: source.Span, scratch: mem.Allocator) -> (string, bool) {
	view, view_error := source.view(state.snapshot)
	if view_error != .None {
		return "", false
	}
	position, position_error := source.locate(state.snapshot, name_span.start)
	if position_error != .None {
		return "", false
	}
	lines: [20]u8
	columns: [20]u8
	line, line_ok := check_proc_digits(u64(position.line), lines[:])
	column, column_ok := check_proc_digits(u64(position.column), columns[:])
	if !line_ok || !column_ok {
		return "", false
	}
	composed := make([]u8, len(view.name) + 1 + len(line) + 1 + len(column) + 1, scratch)
	if composed == nil {
		return "", false
	}
	at := 0
	for i in 0..<len(view.name) {
		char := view.name[i]
		if char == '\\' {
			char = '/'
		}
		composed[at] = char
		at += 1
	}
	at += copy(composed[at:], "(")
	at += copy(composed[at:], line)
	at += copy(composed[at:], ":")
	at += copy(composed[at:], column)
	at += copy(composed[at:], ")")
	return string(composed[:at]), true
}

// Checks one multi-member group call through overload trials:
// builds one display row per valid member (concrete procedures
// with rendered signatures, including defaulted and composite
// ones, plus generics with `$` signatures triaged silently),
// excludes invalid members, and routes the remainder (one checks
// through the direct path, several trial, none report the no-match
// shape). Unresolvable members keep the unchecked path, forward
// members defer, and anything unrenderable keeps the unchecked
// path. Generic winners finish through the shared inferred path
// with instantiation walks.
// Renders one generic group member's candidate signature from its
// record: `proc` with named (`name: spelling`, defaulted named
// parameters appending the written `= value`) parameters, then the
// declared result (`-> type`, polymorphic results by bare name),
// and no convention. Unnamed defaulted parameters render bare
// without their default; overfull records, blank spellings, and
// unrenderable results fail closed.
@(private="package", require_results)
group_generic_signature :: proc(state: ^Check_State, record: Generic_Sig, scratch: mem.Allocator) -> (string, bool) {
	if len(record.params) > 32 {
		return "", false
	}
	names: [32]string
	spellings: [32]string
	defaults: [32]string
	need := len("proc(")
	for param, i in record.params {
		if len(param.spelling) == 0 {
			return "", false
		}
		if len(param.name) == 0 || param.name == "_" {
			spellings[i] = param.spelling
			need += len(param.spelling) + 2
			continue
		}
		names[i] = param.name
		spellings[i] = param.spelling
		need += len(param.name) + len(": ") + len(param.spelling) + 2
		if param.has_default {
			if len(param.default_spelling) == 0 {
				return "", false
			}
			defaults[i] = param.default_spelling
			need += len(" = ") + len(param.default_spelling)
		}
	}
	need += 1
	result := ""
	if record.result != 0 {
		canonical, canonical_error := semantic.type_identity(state.artifact, record.result)
		if canonical_error != .None {
			return "", false
		}
		info, info_error := semantic.type_info(state.artifact, canonical)
		if info_error != .None {
			return "", false
		}
		if info.kind == .Poly {
			bare, bare_error := semantic.poly_name(state.artifact, canonical)
			if bare_error != .None || len(bare) == 0 {
				return "", false
			}
			result = bare
		} else {
			rendered, rendered_ok := semantic.render_member_type(state.artifact, canonical, state.description, scratch)
			if !rendered_ok {
				return "", false
			}
			result = rendered
		}
		need += len(" -> ") + len(result)
	}
	out := make([]u8, need, scratch)
	if out == nil {
		return "", false
	}
	at := copy(out, "proc(")
	for i in 0..<len(record.params) {
		if i > 0 {
			at += copy(out[at:], ", ")
		}
		if len(names[i]) > 0 {
			at += copy(out[at:], names[i])
			at += copy(out[at:], ": ")
		}
		at += copy(out[at:], spellings[i])
		if len(defaults[i]) > 0 {
			at += copy(out[at:], " = ")
			at += copy(out[at:], defaults[i])
		}
	}
	at += copy(out[at:], ")")
	if len(result) > 0 {
		at += copy(out[at:], " -> ")
		at += copy(out[at:], result)
	}
	return string(out[:at]), true
}

// Trials one generic group member without reporting: arity
// pre-checks block before inference (mirroring concrete binding),
// lengthful records stay blocked without trial, and length-free
// records infer silently into discard buffers. Clean answers
// inference with no error findings; anything reported fails. Tool
// state is saved and restored so the later real check reruns
// everything.
@(private="package")
trial_generic_member :: proc(state: ^Check_State, node: syntax.Node, text: string, record: Generic_Sig, call_arguments: []semantic.Call_Argument, scratch: mem.Allocator) -> semantic.Group_Generic {
	if len(record.lengths) > 0 {
		return .Blocked
	}
	positionals := 0
	for arg in call_arguments {
		if arg.name == "" {
			positionals += 1
		}
	}
	if positionals > len(record.params) {
		return .Blocked
	}
	required := 0
	for param in record.params {
		if !param.has_default {
			required += 1
		}
	}
	if positionals < required && len(call_arguments) - positionals == 0 {
		return .Blocked
	}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, state.allocator, state.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	allocator := mem.dynamic_arena_allocator(&arena)
	copy: Check_State
	if !clone_trial_state(state, &copy, allocator) {
		state.error = .Capacity
		return .Blocked
	}
	defer destroy_trial_state(&copy)
	trial, trial_ok := trial_generic_inference(&copy, node, text, record, call_arguments, allocator)
	if copy.error != .None {
		state.error = copy.error
		return .Blocked
	}
	if !trial_ok {
		return .Blocked
	}
	return trial
}

// Finishes one inferred generic call: drains length findings,
// infers and drains argument findings, walks the instantiation
// body on clean calls, and fans out the single result exactly
// like a direct call. Failures poison without walking.
@(private="package")
finish_group_generic :: proc(state: ^Check_State, node: syntax.Node, text: string, index: int, call_arguments: []semantic.Call_Argument, call_text: string, scratch: mem.Allocator) -> Check_Value {
	record := state.generics[index]
	mat_params, mat_result, pre_diagnostics, mat_ok := generic_materialize_lengths(state, record, call_arguments, scratch)
	if !mat_ok {
		return {ok = false}
	}
	if !check_drain(state, pre_diagnostics) {
		return {ok = false}
	}
	inferred := make([]semantic.Type_ID, len(record.vars), scratch)
	if len(record.vars) > 0 && inferred == nil {
		return {ok = false}
	}
	answer, answer_diagnostics, answer_error := semantic.check_poly_call(state.artifact, text, mat_params, record.vars, mat_result, nil, call_arguments, node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], inferred)
	if answer_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	failed := answer_error != .None || pre_diagnostics > 0 || check_error_reported(state, answer_diagnostics)
	if !check_drain(state, answer_diagnostics) {
		return {ok = false}
	}
	if failed {
		if record.result == 0 {
			return {spelling = call_text, poisoned = true, ok = true, call_proc = record.proc_type}
		}
		return {spelling = call_text, poisoned = true, ok = true}
	}
	// The call checked clean, so its instantiation owes a body
	// walk: uncalled declarations never reach this path and keep
	// silent, while invalid calls report without walking.
	generic_walk_called(state, index, mat_params, record.vars, inferred, scratch)
	if state.error != .None {
		return {ok = false}
	}
	if record.result == 0 {
		return {spelling = call_text, ok = true, call_proc = record.proc_type}
	}
	folded := ""
	if answer.constant != 0 {
		folded = check_folded(state, answer.constant)
	}
	return {operand = answer, spelling = call_text, folded = folded, ok = true}
}

// Runs one silent generic inference into the shared wire buffers;
// the caller discards the count, keeping the trial silent. Only
// length-free records reach here, so materialization reports
// nothing and only the inference findings classify.
@(private="package", require_results)
trial_generic_inference :: proc(state: ^Check_State, node: syntax.Node, text: string, record: Generic_Sig, call_arguments: []semantic.Call_Argument, scratch: mem.Allocator) -> (semantic.Group_Generic, bool) {
	mat_params, mat_result, pre_diagnostics, mat_ok := generic_materialize_lengths(state, record, call_arguments, scratch)
	if !mat_ok {
		return .Blocked, false
	}
	inferred := make([]semantic.Type_ID, len(record.vars), scratch)
	if len(record.vars) > 0 && inferred == nil {
		state.error = .Capacity
		return .Blocked, false
	}
	_, trial_diagnostics, trial_error := semantic.check_poly_call(state.artifact, text, mat_params, record.vars, mat_result, nil, call_arguments, node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], inferred)
	if trial_error != .None {
		state.error = .Capacity if trial_error == .Exhausted || trial_error == .Allocation_Failed else .Artifact_Failure
		return .Blocked, false
	}
	if pre_diagnostics > 0 || check_error_reported(state, trial_diagnostics) {
		return .Failed, true
	}
	return .Clean, true
}

@(private="package")
check_group_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, text: string, index: int, scratch: mem.Allocator) -> Check_Value {
	if index < 0 || index >= len(state.groups) {
		return {deferred = true, ok = true}
	}
	group := state.groups[index]
	if !group.set || !group.legal || len(group.members) < 2 {
		return {deferred = true, ok = true}
	}
	pkg, pkg_ok := group_package_name(state)
	if !pkg_ok {
		return {deferred = true, ok = true}
	}
	members := make([]semantic.Call_Group_Member, len(group.members), scratch)
	types := make([]semantic.Type_ID, len(group.members), scratch)
	gen_records := make([]int, len(group.members), scratch)
	if members == nil || types == nil || gen_records == nil {
		state.error = .Capacity
		return {ok = false}
	}
	for i in 0..<len(gen_records) {
		gen_records[i] = -1
	}
	count := 0
	for member in group.members {
		entry_text := ""
		for entry in group.entries {
			if entry.symbol == member && entry.kind == .Identifier_Expression && len(entry.text) > 0 {
				entry_text = entry.text
				break
			}
		}
		if member == 0 || len(entry_text) == 0 {
			return {ok = false}
		}
		member_index := generic_decl_index(state, member)
		if member_index >= 0 && member_index < len(state.generics) && state.generics[member_index].set {
			record := state.generics[member_index]
			signature, signature_ok := group_generic_signature(state, record, scratch)
			if !signature_ok {
				return {ok = false}
			}
			qualified := make([]u8, len(pkg) + 1 + len(entry_text), scratch)
			if qualified == nil {
				state.error = .Capacity
				return {ok = false}
			}
			at := copy(qualified, pkg)
			at += copy(qualified[at:], ".")
			at += copy(qualified[at:], entry_text)
			location := ""
			if member_index >= 0 && member_index < len(state.decls) {
				site, site_ok := group_member_location(state, state.decls[member_index].name_span, scratch)
				if !site_ok {
					return {ok = false}
				}
				location = site
			} else {
				return {ok = false}
			}
			members[count] = semantic.Call_Group_Member{proc_type = 0, name = entry_text, qualified = string(qualified[:at]), signature = signature, location = location, params = nil, generic = .Blocked}
			types[count] = 0
			gen_records[count] = member_index
			count += 1
			continue
		}
		member_type, type_error := semantic.symbol_type(state.artifact, member)
		if type_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		if member_type == 0 {
			return {deferred = true, ok = true}
		}
		info, info_error := semantic.type_info(state.artifact, member_type)
		if info_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		if info.kind != .Proc {
			continue
		}
		// Shape duplicates collapse for routing exactly like
		// repeated symbols: the validation sweep owns the
		// declaration error, so calls route to the first shape.
		collapsed := false
		for k in 0..<count {
			if types[k] == 0 {
				continue
			}
			params, _, match_error := semantic.proc_shape_match(state.artifact, member_type, types[k])
			if match_error != .None {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			if params {
				collapsed = true
				break
			}
		}
		if collapsed {
			continue
		}
		signature, signature_ok := semantic.render_group_signature(state.artifact, member_type, state.description, scratch)
		if !signature_ok {
			return {ok = false}
		}
		qualified := make([]u8, len(pkg) + 1 + len(entry_text), scratch)
		if qualified == nil {
			state.error = .Capacity
			return {ok = false}
		}
		at := copy(qualified, pkg)
		at += copy(qualified[at:], ".")
		at += copy(qualified[at:], entry_text)
		location := ""
		if member_index >= 0 && member_index < len(state.decls) {
			site, site_ok := group_member_location(state, state.decls[member_index].name_span, scratch)
			if !site_ok {
				return {ok = false}
			}
			location = site
		} else {
			return {ok = false}
		}
		members[count] = semantic.Call_Group_Member{proc_type = member_type, name = entry_text, qualified = string(qualified[:at]), signature = signature, location = location, params = nil}
		types[count] = member_type
		count += 1
	}
	if count == 1 && types[0] != 0 {
		return check_direct_call(state, node, id, text, 0, types[0], scratch)
	}
	nodes := state.active
	_, id_ok := check_at(nodes, id)
	if !id_ok {
		return {ok = false}
	}
	kids: [65]syntax.Node_ID
	call_count := check_children(nodes, id, kids[:])
	if call_count < 0 {
		return {ok = false}
	}
	callee, callee_ok := check_at(nodes, kids[0])
	if !callee_ok {
		return {ok = false}
	}
	arguments: [GENERIC_CALL_ARGS]syntax.Node_ID
	argument_count := 0
	if call_count == 2 {
		list, list_ok := check_at(nodes, kids[1])
		if !list_ok || list.kind != .Argument_List {
			return {ok = false}
		}
		argument_count = check_children(nodes, kids[1], arguments[:])
		if argument_count < 0 || argument_count > GENERIC_CALL_ARGS {
			return {ok = false}
		}
	}
	call_arguments, args_outcome := check_expand_call_args(state, nodes, arguments[:argument_count], 0, scratch)
	defer if call_arguments != nil {
		delete(call_arguments, state.allocator)
	}
	switch args_outcome {
	case .Deferred:
		return {deferred = true, ok = true}
	case .Skipped, .Missing_Context:
		return {ok = false}
	case .Ready:
	}
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	if count == 1 {
		// One surviving generic member: the concrete direct path
		// cannot take it, so run the real generic path.
		if gen_records[0] < 0 {
			return {ok = false}
		}
		return finish_group_generic(state, node, text, gen_records[0], call_arguments, call_text, scratch)
	}
	// Trial length-free generics silently; lengthful ones stay
	// blocked without trial.
	for i in 0..<count {
		if gen_records[i] < 0 {
			continue
		}
		members[i].generic = trial_generic_member(state, node, text, state.generics[gen_records[i]], call_arguments, scratch)
		if state.error != .None { return {ok = false} }
	}
	answer, winner, generic, answer_diagnostics, answer_error := semantic.check_call_group(state.artifact, text, members[:count], call_arguments, node.span, callee.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if answer_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	if generic >= 0 {
		if !check_drain(state, answer_diagnostics) {
			return {ok = false}
		}
		return finish_group_generic(state, node, text, gen_records[generic], call_arguments, call_text, scratch)
	}
	failed := answer_error != .None || check_error_reported(state, answer_diagnostics)
	if !check_drain(state, answer_diagnostics) {
		return {ok = false}
	}
	if failed {
		return {spelling = call_text, poisoned = true, ok = true}
	}
	// Trial winners carry their procedure type exactly like direct
	// calls so value lists fan out and void uses report through the
	// shared machinery; failures stay poisoned without one.
	if answer.type == 0 {
		return {spelling = call_text, ok = true, call_proc = winner}
	}
	return {operand = answer, spelling = call_text, ok = true, call_proc = winner}
}

// Answers the file declaration index owning a symbol, or -1 when
// no file declaration owns it.
@(private="package")
generic_decl_index :: proc(state: ^Check_State, found: semantic.Symbol_ID) -> int {
	for i in 0..<len(state.symbols) {
		if state.symbols[i] == found {
			return i
		}
	}
	return -1
}

// Answers one group declaration's routed member: exactly one
// resolved member symbol in a legal (constant) declaration.
// Anything else (undeclared groups, empty groups, several
// members, unresolvable members, illegal positions) keeps the
// existing unchecked call behavior.
@(private="package")
generic_group_member :: proc(state: ^Check_State, index: int) -> (member: semantic.Symbol_ID, single: bool) {
	if index < 0 || index >= len(state.groups) {
		return 0, false
	}
	group := state.groups[index]
	if !group.set || !group.legal || len(group.members) != 1 || group.members[0] == 0 {
		return 0, false
	}
	return group.members[0], true
}

// One `$N` array-length dependency: the expanded call-parameter
// slot holding the `[0]` placeholder (or -1 for the result), the
// expanded slot of the `$N` value parameter (or -1 when no
// argument can bind, as with plain parameters and undeclared
// names), the element type under the placeholder, the source text
// of the element for bound goal spellings, and the length span
// for instantiation diagnostics.
Poly_Length :: struct {
	slot:          int,
	value_slot:    int,
	elem:          semantic.Type_ID,
	elem_spelling: string,
	span:          source.Span,
}

// One outermost array length naming a `$` variable: the bound
// identifier text, whether it carries a `$` marker, its span, and
// the element type node for normal resolution.
Length_Bound :: struct {
	name: string,
	poly: bool,
	span: source.Span,
	elem: syntax.Node_ID,
}

// How an array-length name resolves against earlier parameters:
// a `$` value parameter binds, a plain parameter names its
// runtime value, and anything else is not a parameter at all.
Length_Site :: enum {
	None,
	Plain_Param,
	Value_Param,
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

// Collects `$` name declarations in parameter order for duplicate
// detection and generic entry. Only `Name_List` markers count:
// bounds, defaults, and types never declare. Returns false when
// the walk overflows.
@(private="package")
generic_scan_names :: proc(state: ^Check_State, nodes: []syntax.Node, root: syntax.Node_ID, sites: []Poly_Site, found: ^int) -> bool {
	list, list_ok := check_at(nodes, root)
	if !list_ok || list.kind != .Parameter_List {
		return true
	}
	kids: [64]syntax.Node_ID
	count := check_children(nodes, root, kids[:])
	if count < 0 || count > len(kids) {
		return false
	}
	for i in 0..<count {
		decl, decl_ok := check_at(nodes, kids[i])
		if !decl_ok || decl.kind != .Parameter_Declaration {
			continue
		}
		dkids: [16]syntax.Node_ID
		dcount := check_children(nodes, kids[i], dkids[:])
		if dcount < 0 || dcount > len(dkids) {
			return false
		}
		for j in 0..<dcount {
			names, names_ok := check_at(nodes, dkids[j])
			if !names_ok || names.kind != .Name_List {
				continue
			}
			nkids: [34]syntax.Node_ID
			ncount := check_children(nodes, dkids[j], nkids[:])
			if ncount < 0 || ncount > len(nkids) {
				return false
			}
			for k in 0..<ncount {
				named, named_ok := check_at(nodes, nkids[k])
				if !named_ok || named.kind != .Polymorphic_Name {
					continue
				}
				name, span, name_ok := generic_poly_name(state, nodes, nkids[k])
				if !name_ok {
					continue
				}
				if found^ >= len(sites) {
					return false
				}
				sites[found^] = Poly_Site{name, span}
				found^ += 1
			}
		}
	}
	return true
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
	// Set when the name carries a `$` marker, declaring a
	// compile-time value parameter such as `$N`.
	poly: bool,
}

// Reads a `$` name's inner identifier text and span. Anything
// outside the `$`-then-name shape fails.
@(private="package")
generic_poly_name :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> (name: string, span: source.Span, ok: bool) {
	kids: [4]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count != 2 {
		return "", {}, false
	}
	marker, marker_ok := check_at(nodes, kids[0])
	if !marker_ok || marker.kind != .Operator {
		return "", {}, false
	}
	inner, inner_ok := check_at(nodes, kids[1])
	if !inner_ok || inner.kind != .Name {
		return "", {}, false
	}
	text, text_ok := check_node_text(state, inner)
	if !text_ok || len(text) == 0 {
		return "", {}, false
	}
	return text, inner.span, true
}

Sig_Param :: struct {
	names:      [16]Sig_Name,
	name_count: int,
	types:      syntax.Node_ID,
	default:    syntax.Node_ID,
	no_alias:   bool,
	by_ptr:     bool,
	no_capture: bool,
	any_int:    bool,
}

// Maximum binding names expanded from one shared declaration.
// More names fail the generic path without findings.
GENERIC_PARAM_NAMES :: 16

// Reads the supported parameter policies in source order.
@(private="package")
Signature_Prefixes :: struct { no_alias, by_ptr, no_capture, any_int: bool }

@(private="package", require_results)
signature_parameter_prefixes :: proc(nodes: []syntax.Node, source_text: string, id: syntax.Node_ID) -> (prefixes: Signature_Prefixes, ok: bool) {
	entries: [8]syntax.Node_ID
	count := check_children(nodes, id, entries[:])
	if count < 0 { return {}, false }
	for i in 0..<count {
		kids: [4]syntax.Node_ID
		if check_children(nodes, entries[i], kids[:]) != 2 { return {}, false }
		name, name_ok := check_at(nodes, kids[1])
		if !name_ok || name.span.end > u64(len(source_text)) || name.span.start > name.span.end { return {}, false }
		switch source_text[name.span.start:name.span.end] {
		case "no_alias": prefixes.no_alias = true
		case "by_ptr": prefixes.by_ptr = true
		case "no_capture": prefixes.no_capture = true
		case "any_int": prefixes.any_int = true
		case: return {}, false
		}
	}
	return prefixes, true
}

// A single named parameter keeps its full name span. Shared and unnamed
// parameters start at their first binding or type and cover one UTF-8 scalar.
@(private="package", require_results)
signature_parameter_span :: proc(state: ^Check_State, param: Sig_Param, nodes: []syntax.Node) -> (source.Span, bool) {
	span: source.Span
	if param.name_count > 0 { span = param.names[0].span } else {
		node, ok := check_at(nodes, param.types)
		if !ok { return {}, false }
		span = node.span
	}
	if span.start >= u64(len(state.text)) { return {}, false }
	if param.name_count == 1 && param.names[0].text != "" && !param.names[0].poly {
		if span.end > u64(len(state.text)) || span.end <= span.start { return {}, false }
		return span, true
	}
	first := state.text[span.start]
	width: u64 = 1
	if first & 0xe0 == 0xc0 { width = 2 } else if first & 0xf0 == 0xe0 { width = 3 } else if first & 0xf8 == 0xf0 { width = 4 }
	span.end = min(span.start + width, span.end)
	return span, true
}

@(private="package", require_results)
no_alias_already_reported :: proc(state: ^Check_State, span: source.Span) -> bool {
	for i in 0..<state.msg_used {
		message := state.messages[i]
		if message.code == "SEM017" && message.primary == span && message.message == "'#no_alias' can only be applied to pointer-like type parameters" { return true }
	}
	return false
}

@(private="package")
check_no_alias_nonpointer :: proc(state: ^Check_State, param: Sig_Param, nodes: []syntax.Node) {
	span, ok := signature_parameter_span(state, param, nodes)
	if !ok || no_alias_already_reported(state, span) { return }
	found, err := semantic.check_no_alias_nonpointer(span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	_ = check_reported(state, found, err)
}

@(private="package", require_results)
check_no_alias_type :: proc(state: ^Check_State, param: Sig_Param, nodes: []syntax.Node, typ: semantic.Type_ID) -> bool {
	if !param.no_alias { return true }
	span, span_ok := signature_parameter_span(state, param, nodes)
	if !span_ok { return false }
	if no_alias_already_reported(state, span) { return false }
	found, err := semantic.check_no_alias_parameter(state.artifact, typ, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !check_reported(state, found, err) { return false }
	return found == 0
}

@(private="package", require_results)
by_ptr_already_reported :: proc(state: ^Check_State, span: source.Span) -> bool {
	for i in 0..<state.msg_used {
		message := state.messages[i]
		if message.code == "SEM017" && message.primary == span && message.message == "'#by_ptr' can only be applied to non-pointer-like parameters" { return true }
	}
	return false
}

@(private="package")
check_by_ptr_pointer :: proc(state: ^Check_State, param: Sig_Param, nodes: []syntax.Node) {
	span, ok := signature_parameter_span(state, param, nodes)
	if !ok || by_ptr_already_reported(state, span) { return }
	found, err := semantic.check_by_ptr_pointer(span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	_ = check_reported(state, found, err)
}

@(private="package", require_results)
check_by_ptr_type :: proc(state: ^Check_State, param: Sig_Param, nodes: []syntax.Node, typ: semantic.Type_ID) -> bool {
	if !param.by_ptr { return true }
	span, ok := signature_parameter_span(state, param, nodes)
	if !ok || by_ptr_already_reported(state, span) { return false }
	found, err := semantic.check_by_ptr_parameter(state.artifact, typ, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !check_reported(state, found, err) { return false }
	return found == 0
}

@(private="package", require_results)
no_capture_already_reported :: proc(state: ^Check_State, span: source.Span) -> bool {
	for i in 0..<state.msg_used {
		message := state.messages[i]
		if message.code == "SEM017" && message.primary == span && (message.message == "'#no_capture' can only be applied to pointer-like types" || message.message == "'#no_capture' is currently reserved for future use") { return true }
	}
	return false
}

// A non-pointer no-capture policy adds its reference note to an earlier
// no-alias finding at the same parameter instead of a second finding.
@(private="package")
attach_no_capture_note :: proc(state: ^Check_State, span: source.Span) {
	for i in 0..<state.msg_used {
		message := &state.messages[i]
		if message.code != "SEM017" || message.primary != span || message.message != "'#no_alias' can only be applied to pointer-like type parameters" { continue }
		if len(message.notes) != 0 { return }
		if state.note_used >= len(state.notes) { state.error = .Capacity; return }
		note, ok := check_pool_copy(state, "\t'#no_capture' does not currently do anything useful")
		if !ok { state.error = .Capacity; return }
		start := state.note_used
		state.notes[start] = note
		state.note_used += 1
		message.notes = state.notes[start:state.note_used]
		return
	}
}

@(private="package")
check_no_capture_shape :: proc(state: ^Check_State, param: Sig_Param, nodes: []syntax.Node, pointer_like: bool) {
	span, ok := signature_parameter_span(state, param, nodes)
	if !ok || no_capture_already_reported(state, span) || by_ptr_already_reported(state, span) { return }
	if no_alias_already_reported(state, span) {
		if !pointer_like { attach_no_capture_note(state, span) }
		return
	}
	found, err := semantic.check_no_capture_shape(span, pointer_like, state.allocator, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	defer for i in 0..<found { if state.wire_messages[i].notes != nil { delete(state.wire_messages[i].notes, state.allocator) } }
	_ = check_reported(state, found, err)
}

@(private="package", require_results)
check_no_capture_type :: proc(state: ^Check_State, param: Sig_Param, nodes: []syntax.Node, typ: semantic.Type_ID) -> bool {
	if !param.no_capture { return true }
	span, ok := signature_parameter_span(state, param, nodes)
	if !ok || no_capture_already_reported(state, span) || by_ptr_already_reported(state, span) { return false }
	if no_alias_already_reported(state, span) {
		if !semantic.pattern_has_poly_var(state.artifact, typ, 0) { attach_no_capture_note(state, span) }
		return false
	}
	found, err := semantic.check_no_capture_parameter(state.artifact, typ, span, state.allocator, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	defer for i in 0..<found { if state.wire_messages[i].notes != nil { delete(state.wire_messages[i].notes, state.allocator) } }
	if !check_reported(state, found, err) { return false }
	return found == 0
}

@(private="package", require_results)
check_any_int_type :: proc(state: ^Check_State, param: Sig_Param, nodes: []syntax.Node, typ, specialization: semantic.Type_ID, scratch: mem.Allocator) -> bool {
	if !param.any_int { return true }
	span, ok := signature_parameter_span(state, param, nodes)
	if !ok || by_ptr_already_reported(state, span) || no_alias_already_reported(state, span) || no_capture_already_reported(state, span) { return false }
	for i in 0..<state.msg_used {
		message := state.messages[i]
		if message.code == "SEM017" && message.primary == span && len(message.message) >= 52 && message.message[:52] == "A parameter with '#any_int' must be an integer, got " { return false }
	}
	found, err := semantic.check_any_int_parameter(state.artifact, typ, specialization, span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !check_reported(state, found, err) { return false }
	return found == 0
}

// A parenthesized name still has the invalid-type spelling of the name.
@(private="package", require_results)
signature_bare_type_name :: proc(nodes: []syntax.Node, id: syntax.Node_ID) -> syntax.Node_ID {
	current := id
	for _ in 0..<32 {
		node, ok := check_at(nodes, current)
		if !ok { return 0 }
		if node.kind == .Identifier_Expression { return current }
		if node.kind != .Parenthesized_Expression && node.kind != .Type_Region { return 0 }
		kids: [4]syntax.Node_ID
		count := check_children(nodes, current, kids[:])
		inner: syntax.Node_ID
		for i in 0..<count {
			part, part_ok := check_at(nodes, kids[i])
			if part_ok && part.kind != .Operator {
				if inner != 0 { return 0 }
				inner = kids[i]
			}
		}
		if inner == 0 { return 0 }
		current = inner
	}
	return 0
}

// Reports the implicit context name according to the enclosing signature.
@(private="package", require_results)
signature_context_type_message :: proc(state: ^Check_State, nodes: []syntax.Node, proc_type: syntax.Node_ID) -> string {
	info: Sig_Info
	convention := ""
	if generic_read_signature(state, nodes, proc_type, &info) { convention = check_strip_convention(info.convention) }
	if convention != "" && convention != "odin" { return "'context' has not been defined within this scope" }
	return "'context' is not a type"
}

// Finds an unresolved element behind composite constructors that the ordinary
// resolver cannot construct, without treating a merely unsupported type as bad.
@(private="package", require_results)
recovery_find_missing :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, depth: int) -> (Resolve_Result, bool) {
	if depth > 32 { return {}, false }
	node, ok := check_at(nodes, id)
	if !ok { return {}, false }
	#partial switch node.kind {
	case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Array_Type, .Dynamic_Array_Type, .Parenthesized_Expression, .Type_Region:
	case: return {}, false
	}
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 { return {}, false }
	element: syntax.Node_ID
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok { return {}, false }
		if child.kind == .Operator || child.kind == .Type_Parameters { continue }
		if element != 0 { return {}, false }
		element = kids[i]
	}
	if element == 0 { return {}, false }
	resolved, err := resolve_type(state.artifact, state.scope, state.snapshot, nodes, element, state.description, state.allocator, &state.matrix_dims)
	if err == .Undeclared_Name { return resolved, true }
	if err == .Unsupported_Shape { return recovery_find_missing(state, nodes, element, depth + 1) }
	if err == .Artifact_Failure { state.error = .Artifact_Failure }
	return {}, false
}

// Recovery evaluates syntax without calls or directives and preserves
// the ordinary deferred checking of forward bindings.
@(private="package", require_results)
recovery_count_is_pure :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, depth: int) -> bool {
	if depth > 32 { return false }
	node, ok := check_at(nodes, id)
	if !ok { return false }
	#partial switch node.kind {
	case .Literal_Expression:
		if int(node.tokens.start) >= len(state.tokens) { return false }
		#partial switch state.tokens[int(node.tokens.start)].kind {
		case .Integer, .Float, .String, .Raw_String, .Multiline_String, .Multiline_Raw_String, .Rune: return true
		case: return false
		}
	case .Identifier_Expression:
		name, name_ok := check_node_text(state, node)
		if !name_ok { return false }
		if name == "context" { return false }
		return true
	case .Binary_Expression, .Unary_Expression, .Parenthesized_Expression:
		kids: [8]syntax.Node_ID
		count := check_children(nodes, id, kids[:])
		if count <= 0 { return false }
		operands := 0
		for i in 0..<count {
			part, part_ok := check_at(nodes, kids[i])
			if !part_ok { return false }
			if part.kind == .Operator { continue }
			if !recovery_count_is_pure(state, nodes, kids[i], depth + 1) { return false }
			operands += 1
		}
		return operands > 0
	case: return false
	}
}

// Array-count division errors point at the divisor in the reference.
@(private="package", require_results)
recovery_divisor_span :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, operator_span: source.Span, depth: int) -> (source.Span, string, bool) {
	if depth > 32 { return {}, "", false }
	node, ok := check_at(nodes, id)
	if !ok || operator_span.start < node.span.start || operator_span.end > node.span.end { return {}, "", false }
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 { return {}, "", false }
	if node.kind == .Binary_Expression {
		for i in 0..<count {
			part, part_ok := check_at(nodes, kids[i])
			if part_ok && part.kind == .Operator && part.span == operator_span {
				operands: [2]syntax.Node_ID
				if check_operands(state, id, operands[:]) != 2 { return {}, "", false }
				divisor, divisor_ok := check_at(nodes, operands[1])
				if divisor_ok { if op, op_ok := check_node_text(state, part); op_ok { return divisor.span, op, true } }
			}
		}
	}
	for i in 0..<count {
		if span, op, found := recovery_divisor_span(state, nodes, kids[i], operator_span, depth + 1); found { return span, op, true }
	}
	return {}, "", false
}

// Resolves a pure count using the ordinary expression checker.
@(private="package", require_results)
recovery_count :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> (u64, bool) {
	if !recovery_count_is_pure(state, nodes, id, 0) { return 0, false }
	saved := state.active
	state.active = nodes
	defer state.active = saved
	before := state.msg_used
	value := check_eval(state, id, scratch)
	if state.error != .None { return 0, false }
	if state.msg_used != before {
		erred := false
		for i in before..<state.msg_used {
			message := &state.messages[i]
			if message.severity == .Error { erred = true }
			if message.message == "Division by zero not allowed" {
				if span, op, found := recovery_divisor_span(state, nodes, id, message.primary, 0); found {
					message.primary = span
					if op == "%" { message.message = "Division by zero through '%' not allowed" }
				}
			}
		}
		if erred { return 0, true }
	}
	if !value.ok || value.poisoned || value.deferred { return 0, false }
	bound, bound_ok := check_at(nodes, id)
	if !bound_ok { return 0, false }
	text := ""
	got := ""
	if value.operand.constant == 0 {
		got = value.spelling
	} else {
		info, err := semantic.constant_info(state.artifact, value.operand.constant)
		if err != .None { state.error = .Artifact_Failure; return 0, false }
		if info.kind == .Integer || info.kind == .Rational {
			text = check_folded(state, value.operand.constant)
			if !semantic.const_is_integer(text) { text = "" }
		}
	}
	if len(text) == 0 {
		found, err := semantic.check_recovery_array_non_integer(got, bound.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, err) { return 0, false }
		return 0, true
	}
	count, found, count_error := semantic.check_recovery_array_count(text, bound.span, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if count_error == .Exhausted { state.error = .Capacity; return 0, false }
	if count_error != .None && count_error != .Negative_Count && count_error != .Overflow { state.error = .Artifact_Failure; return 0, false }
	if !check_drain(state, found) { return 0, false }
	return count, true
}

// Checks a map key whose type may contain an unresolved element. A bare
// invalid key is rejected; an invalid element inside an array is retained.
@(private="package", require_results)
recovery_map_key :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator, embedded: bool, depth: int) -> (valid, known: bool) {
	if depth > 32 { return false, false }
	node, ok := check_at(nodes, id)
	if !ok { return false, false }
	resolved, err := resolve_type(state.artifact, state.scope, state.snapshot, nodes, id, state.description, scratch, &state.matrix_dims)
	if err == .None && resolved.pattern != 0 && resolved.spec == 0 {
		allowed, key_error := semantic.is_map_key_type(state.artifact, resolved.pattern)
		if key_error == .None { return allowed, true }
		return false, false
	}
	if err == .Artifact_Failure { state.error = .Artifact_Failure; return false, false }
	#partial switch node.kind {
	case .Identifier_Expression: return embedded, true
	case .Pointer_Type, .Multi_Pointer_Type, .Procedure_Type: return true, true
	case .Slice_Type, .Dynamic_Array_Type, .Map_Type: return false, true
	case .Array_Type, .Parenthesized_Expression, .Type_Region:
		if node.kind == .Array_Type {
			kids: [8]syntax.Node_ID
			count := check_children(nodes, id, kids[:])
			if count < 0 { return false, false }
			for i in 0..<count {
				child, child_ok := check_at(nodes, kids[i])
				if !child_ok || child.kind != .Type_Parameters { continue }
				bounds: [2]syntax.Node_ID
				if check_children(nodes, kids[i], bounds[:]) != 1 { return false, false }
				amount, known_count := recovery_count(state, nodes, bounds[0], scratch)
				if !known_count { return false, false }
				if amount == 0 { return false, true }
				break
			}
		}
		kids: [8]syntax.Node_ID
		count := check_children(nodes, id, kids[:])
		if count < 0 { return false, false }
		element: syntax.Node_ID
		for i in 0..<count {
			child, child_ok := check_at(nodes, kids[i])
			if !child_ok { return false, false }
			if child.kind == .Operator || child.kind == .Type_Parameters { continue }
			if element != 0 { return false, false }
			element = kids[i]
		}
		if element == 0 { return false, false }
		return recovery_map_key(state, nodes, element, scratch, embedded || node.kind == .Array_Type, depth + 1)
	case: return false, false
	}
}

// Reports a map-key finding only once across repeated signature walks.
@(private="package", require_results)
recovery_report_map_key :: proc(state: ^Check_State, spelling: string, span: source.Span) -> bool {
	for i in 0..<state.msg_used {
		if state.messages[i].code == "SEM037" && state.messages[i].primary == span { return true }
	}
	found, err := semantic.check_invalid_map_key(spelling, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	return check_reported(state, found, err)
}

// Builds the reference type spelling around one unresolved type name.
// Other parts must resolve independently; unrenderable shapes fail closed.
@(private="package", require_results)
recovery_type_append :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, missing: source.Span, out: []u8, used: ^int, scratch: mem.Allocator, extra: ^[dynamic]Resolve_Result, allow_more: bool, depth: int) -> bool {
	if depth > 32 { return false }
	node, ok := check_at(nodes, id)
	if !ok { return false }
	if node.span == missing && node.kind == .Identifier_Expression {
		return recovery_append(out, used, "invalid type")
	}
	if node.kind == .Procedure_Type && missing.start >= node.span.start && missing.end <= node.span.end {
		return recovery_proc_append(state, nodes, id, missing, out, used, scratch, extra, depth + 1)
	}
	if missing.start < node.span.start || missing.end > node.span.end {
		resolved, err := resolve_type(state.artifact, state.scope, state.snapshot, nodes, id, state.description, scratch, &state.matrix_dims)
		if err == .Unsupported_Shape && node.kind == .Dynamic_Array_Type && missing.start <= node.span.start && missing.end >= node.span.end {
			return recovery_type_append(state, nodes, id, node.span, out, used, scratch, extra, allow_more, depth + 1)
		}
		if err == .Undeclared_Name && allow_more {
			eligible := false
			#partial switch node.kind {
			case .Identifier_Expression, .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Array_Type, .Parenthesized_Expression, .Procedure_Type: eligible = true
			}
			if !eligible || (check_defer_name(state, "", resolved.missing_name) && !recovery_failed_symbol(state, resolved.missing_name)) { return false }
			known := false
			for prior in extra^ { if prior.missing_span == resolved.missing_span { known = true; break } }
			if !known && append(extra, resolved) != 1 { state.error = .Capacity; return false }
			return recovery_type_append(state, nodes, id, resolved.missing_span, out, used, scratch, extra, allow_more, depth + 1)
		}
		if err != .None || resolved.pattern == 0 || resolved.spec != 0 { return false }
		text, text_ok := semantic.render_deref_type(state.artifact, resolved.pattern, state.description, scratch)
		return text_ok && recovery_append(out, used, text)
	}
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 { return false }
	element, parameters: syntax.Node_ID
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok { return false }
		if child.kind == .Operator { continue }
		if child.kind == .Type_Parameters { parameters = kids[i]; continue }
		if element != 0 { return false }
		element = kids[i]
	}
	if element == 0 { return false }
	#partial switch node.kind {
	case .Parenthesized_Expression, .Type_Region:
		return recovery_type_append(state, nodes, element, missing, out, used, scratch, extra, allow_more, depth + 1)
	case .Pointer_Type:
		if !recovery_append(out, used, "^") { return false }
	case .Multi_Pointer_Type:
		if !recovery_append(out, used, "[^]") { return false }
	case .Slice_Type:
		if !recovery_append(out, used, "[]") { return false }
	case .Dynamic_Array_Type:
		if !recovery_append(out, used, "[dynamic]") { return false }
	case .Array_Type:
		bounds: [2]syntax.Node_ID
		if parameters == 0 || check_children(nodes, parameters, bounds[:]) != 1 { return false }
		amount, amount_ok := recovery_count(state, nodes, bounds[0], scratch)
		if !amount_ok { return false }
		digits: [20]u8
		at := len(digits)
		for {
			at -= 1
			digits[at] = u8(amount % 10) + '0'
			amount /= 10
			if amount == 0 { break }
		}
		if !recovery_append(out, used, "[") || !recovery_append(out, used, string(digits[at:])) || !recovery_append(out, used, "]") { return false }
	case .Map_Type:
		key: [2]syntax.Node_ID
		if parameters == 0 || check_children(nodes, parameters, key[:]) != 1 { return false }
		if !recovery_append(out, used, "map[") { return false }
		key_start := used^
		if !recovery_type_append(state, nodes, key[0], missing, out, used, scratch, extra, !allow_more, depth + 1) { return false }
		key_end := used^
		if !recovery_append(out, used, "]") { return false }
		if !allow_more {
			valid, known := recovery_map_key(state, nodes, key[0], scratch, false, 0)
			if state.error != .None { return false }
			if known && !valid && !recovery_report_map_key(state, string(out[key_start:key_end]), node.span) { return false }
		}
	case:
		return false
	}
	child_allow_more := allow_more
	if node.kind == .Map_Type { child_allow_more = !allow_more }
	return recovery_type_append(state, nodes, element, missing, out, used, scratch, extra, child_allow_more, depth + 1)
}

// Renders a procedure type with one unresolved signature member.
@(private="package", require_results)
recovery_proc_append :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, missing: source.Span, out: []u8, used: ^int, scratch: mem.Allocator, extra: ^[dynamic]Resolve_Result, depth: int) -> bool {
	if depth > 32 { return false }
	info := new(Sig_Info, scratch)
	if info == nil { state.error = .Capacity; return false }
	if !generic_read_signature(state, nodes, id, info) { return false }
	if !recovery_append(out, used, "proc") { return false }
	kids: [10]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 { return false }
	for i in 0..<count {
		child, ok := check_at(nodes, kids[i])
		if !ok { return false }
		if child.kind != .Calling_Convention { continue }
		convention, conv_ok := check_convention_text(state, nodes, kids[i])
		if !conv_ok { return false }
		if convention == "" || convention == "odin" { break }
		if convention == "c" { convention = "cdecl" }
		if !recovery_append(out, used, " \"") || !recovery_append(out, used, convention) || !recovery_append(out, used, "\" ") { return false }
		break
	}
	if !recovery_append(out, used, "(") { return false }
	members := 0
	for i in 0..<info.param_count {
		param := info.params[i]
		if param.types == 0 { return false }
		for _ in 0..<param.name_count {
			if members > 0 && !recovery_append(out, used, ", ") { return false }
			if !recovery_type_append(state, nodes, param.types, missing, out, used, scratch, extra, true, depth + 1) { return false }
			members += 1
		}
	}
	if !recovery_append(out, used, ")") { return false }
	results := 0
	for i in 0..<info.result_count { results += max(info.results[i].name_count, 1) }
	if results == 0 { return true }
	if !recovery_append(out, used, " -> ") { return false }
	if results > 1 && !recovery_append(out, used, "(") { return false }
	at := 0
	for i in 0..<info.result_count {
		result := info.results[i]
		if result.types == 0 { return false }
		for _ in 0..<max(result.name_count, 1) {
			if at > 0 && !recovery_append(out, used, ", ") { return false }
			if !recovery_type_append(state, nodes, result.types, missing, out, used, scratch, extra, true, depth + 1) { return false }
			at += 1
		}
	}
	if results > 1 && !recovery_append(out, used, ")") { return false }
	return true
}

@(private="package", require_results)
recovery_append :: proc(out: []u8, used: ^int, text: string) -> bool {
	if len(text) > len(out) - used^ { used^ = -1; return false }
	used^ += copy(out[used^:], text)
	return true
}

// Reports an unresolved parameter type without inventing a semantic type.
@(private="package")
check_any_int_invalid :: proc(state: ^Check_State, param: Sig_Param, nodes: []syntax.Node, spelling := "invalid type") {
	span, ok := signature_parameter_span(state, param, nodes)
	if !ok || by_ptr_already_reported(state, span) || no_alias_already_reported(state, span) || no_capture_already_reported(state, span) { return }
	for i in 0..<state.msg_used {
		message := state.messages[i]
		if message.code == "SEM017" && message.primary == span && len(message.message) >= 52 && message.message[:52] == "A parameter with '#any_int' must be an integer, got " { return }
	}
	found, err := semantic.check_any_int_invalid_shape(spelling, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	_ = check_reported(state, found, err)
}

// Reports the policy and name failures for one renderable unresolved type.
@(private="package", require_results)
check_any_int_unresolved :: proc(state: ^Check_State, param: Sig_Param, nodes: []syntax.Node, proc_type: syntax.Node_ID, resolved: Resolve_Result) -> bool {
	out: [2048]u8
	used := 0
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, state.allocator, state.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	extra := make([dynamic]Resolve_Result, 0, 4, scratch)
	if extra == nil { state.error = .Capacity; return false }
	defer delete(extra)
	if !recovery_type_append(state, nodes, param.types, resolved.missing_span, out[:], &used, scratch, &extra, false, 0) {
		if used < 0 { state.error = .Capacity }
		return state.error == .None
	}
	if param.no_capture && signature_bare_type_name(nodes, param.types) != 0 { check_no_capture_shape(state, param, nodes, false) }
	check_any_int_invalid(state, param, nodes, string(out[:used]))
	if !recovery_report_missing(state, nodes, proc_type, resolved) { return false }
	for additional in extra {
		if !recovery_report_missing(state, nodes, proc_type, additional) { return false }
	}
	return true
}

// Render a dynamic-array parameter only when its element resolves independently.
@(private="package", require_results)
check_any_int_dynamic_array :: proc(state: ^Check_State, param: Sig_Param, nodes: []syntax.Node, span: source.Span) -> bool {
	out: [2048]u8
	used := 0
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, state.allocator, state.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	extra := make([dynamic]Resolve_Result, 0, 4, scratch)
	if extra == nil { state.error = .Capacity; return false }
	defer delete(extra)
	if !recovery_type_append(state, nodes, param.types, span, out[:], &used, scratch, &extra, false, 0) {
		if used < 0 { state.error = .Capacity }
		return state.error == .None
	}
	check_any_int_invalid(state, param, nodes, string(out[:used]))
	return state.error == .None
}

// A declaration that settled without a type has a distinct type-use finding.
@(private="package")
recovery_failed_symbol :: proc(state: ^Check_State, name: string) -> bool {
	symbol, lookup_error := semantic.lookup_name(state.artifact, state.scope, name)
	if lookup_error != .None || symbol == 0 { return false }
	type, type_error := semantic.symbol_type(state.artifact, symbol)
	if type_error != .None || type != 0 { return false }
	for recorded, index in state.symbols {
		if recorded == symbol { return state.done[index] }
	}
	return false
}

// Reports one unresolved signature member once at its original span.
@(private="package", require_results)
recovery_report_missing :: proc(state: ^Check_State, nodes: []syntax.Node, proc_type: syntax.Node_ID, resolved: Resolve_Result) -> bool {
	if resolved.missing_name == "context" {
		owner := proc_type
		width := max(u64)
		for node, index in nodes {
			if node.kind != .Procedure_Type || node.span.file != resolved.missing_span.file || node.span.start > resolved.missing_span.start || node.span.end < resolved.missing_span.end { continue }
			if node.span.end - node.span.start < width {
				owner = syntax.Node_ID(index + 1)
				width = node.span.end - node.span.start
			}
		}
		if owner == 0 { return check_report_context(state, resolved.missing_span, true) }
		message := signature_context_type_message(state, nodes, owner)
		for i in 0..<state.msg_used { if state.messages[i].code == "SEM025" && state.messages[i].primary == resolved.missing_span { return true } }
		return check_report(state, resolved.missing_span, "SEM025", message)
	}
	symbol, lookup_error := semantic.lookup_name(state.artifact, state.scope, resolved.missing_name)
	if lookup_error != .None && lookup_error != .Unresolved { state.error = .Artifact_Failure; return false }
	if symbol == 0 { return check_proc_report_undeclared(state, state.scope, resolved.missing_name, resolved.missing_span) }
	for i in 0..<state.msg_used { if state.messages[i].code == "SEM025" && state.messages[i].primary == resolved.missing_span { return true } }
	if recovery_failed_symbol(state, resolved.missing_name) {
		for node in nodes {
			if node.kind != .Identifier_Expression || node.span != resolved.missing_span { continue }
			parent, parent_ok := check_at(nodes, node.parent)
			if parent_ok && parent.kind == .Pointer_Type { return true }
			break
		}
		found, err := semantic.check_failed_type_name(resolved.missing_name, resolved.missing_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		return check_reported(state, found, err)
	}
	found, err := semantic.check_parameter_value_type(resolved.missing_name, resolved.missing_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	return check_reported(state, found, err)
}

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
			prefixes, prefix_ok := signature_parameter_prefixes(nodes, state.text, kids[i])
			if !prefix_ok { return false }
			out_param.no_alias = prefixes.no_alias
			out_param.by_ptr = prefixes.by_ptr
			out_param.no_capture = prefixes.no_capture
			out_param.any_int = prefixes.any_int
		case .Name_List:
			name_kids: [34]syntax.Node_ID
			name_count := check_children(nodes, kids[i], name_kids[:])
			if name_count < 0 || name_count > GENERIC_PARAM_NAMES {
				return false
			}
			for j in 0..<name_count {
				name_node, name_ok := check_at(nodes, name_kids[j])
				if !name_ok {
					return false
				}
				if name_node.kind == .Prefixed_Name {
					parts: [4]syntax.Node_ID
					if check_children(nodes, name_kids[j], parts[:]) != 2 { return false }
					_, prefix_ok := signature_parameter_prefixes(nodes, state.text, parts[0])
					if !prefix_ok { return false }
					name_node, name_ok = check_at(nodes, parts[1])
					if !name_ok { return false }
				}
				if name_node.kind == .Name {
					text, text_ok := check_node_text(state, name_node)
					if !text_ok {
						return false
					}
					out_param.names[out_param.name_count] = Sig_Name{text = text, span = name_node.span}
					out_param.name_count += 1
					continue
				}
				if name_node.kind != .Polymorphic_Name {
					return false
				}
				poly_text, _, poly_ok := generic_poly_name(state, nodes, name_kids[j])
				if !poly_ok {
					return false
				}
				out_param.names[out_param.name_count] = Sig_Name{text = poly_text, span = name_node.span, poly = true}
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
		case .Where_Clause:
			return false
		case .Procedure_Tag_List:
			continue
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
			parameter_type, type_ok := check_at(nodes, info.params[i].types)
			if !type_ok { return false }
			info.params[i].names[0] = Sig_Name{text = "", span = parameter_type.span}
			info.params[i].name_count = 1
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
	for i in 0..<state.msg_used {
		if state.messages[i].code == "SEM025" && state.messages[i].primary == span { return true }
	}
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

// Reads the outermost array length when it is a bare identifier
// or a `$` name, answering the bound text, its marker, its span,
// and the element type node. Decimal counts, complex bounds, and
// anything outside the single-bound shape answer false for the
// normal resolution path.
@(private="package")
generic_length_bound :: proc(state: ^Check_State, nodes: []syntax.Node, root: syntax.Node_ID) -> (bound: Length_Bound, ok: bool) {
	root_node, root_ok := check_at(nodes, root)
	if !root_ok || root_node.kind != .Array_Type {
		return {}, false
	}
	kids: [8]syntax.Node_ID
	count := check_children(nodes, root, kids[:])
	if count < 0 {
		return {}, false
	}
	params_node: syntax.Node_ID
	elem: syntax.Node_ID
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return {}, false
		}
		#partial switch child.kind {
		case .Type_Parameters:
			if params_node != 0 {
				return {}, false
			}
			params_node = kids[i]
		case .Operator:
		case:
			if elem != 0 {
				return {}, false
			}
			elem = kids[i]
		}
	}
	if params_node == 0 || elem == 0 {
		return {}, false
	}
	bound_kids: [8]syntax.Node_ID
	bound_count := check_children(nodes, params_node, bound_kids[:])
	if bound_count < 0 {
		return {}, false
	}
	found := false
	for i in 0..<bound_count {
		child, child_ok := check_at(nodes, bound_kids[i])
		if !child_ok {
			return {}, false
		}
		#partial switch child.kind {
		case .Operator:
			continue
		case .Identifier_Expression:
			if found {
				return {}, false
			}
			text, text_ok := check_node_text(state, child)
			if !text_ok || len(text) == 0 {
				return {}, false
			}
			bound = Length_Bound{name = text, span = child.span, elem = elem}
			found = true
		case .Polymorphic_Name, .Polymorphic_Type:
			if found {
				return {}, false
			}
			name, span, name_ok := generic_poly_name(state, nodes, bound_kids[i])
			if !name_ok {
				return {}, false
			}
			bound = Length_Bound{name = name, poly = true, span = span, elem = elem}
			found = true
		case:
			return {}, false
		}
	}
	if !found {
		return {}, false
	}
	return bound, true
}

// Resolves an array-length name against the earlier parameters in
// order: a `$` name declares a value parameter, a plain name a
// runtime one. First match wins; later duplicates keep the first
// binding the reference keeps.
@(private="package")
generic_length_site :: proc(info: ^Sig_Info, name: string, upto: int) -> (kind: Length_Site, param, name_index: int) {
	for j in 0..<upto {
		if j < 0 || j >= len(info.params) {
			break
		}
		for k in 0..<info.params[j].name_count {
			if info.params[j].names[k].text != name {
				continue
			}
			if info.params[j].names[k].poly {
				return .Value_Param, j, k
			}
			return .Plain_Param, j, k
		}
	}
	return .None, -1, -1
}

// Reports whether one parameter declares a `$` value name.
@(private="package")
generic_param_is_poly :: proc(info: ^Sig_Info, index: int) -> bool {
	if index < 0 || index >= len(info.params) {
		return false
	}
	for k in 0..<info.params[index].name_count {
		if info.params[index].names[k].poly {
			return true
		}
	}
	return false
}

// Reports whether a parameter type node is the bare `typeid`
// identifier, marking a type parameter rather than a constant one.
@(private="package")
generic_type_is_typeid :: proc(state: ^Check_State, nodes: []syntax.Node, root: syntax.Node_ID) -> bool {
	if root == 0 {
		return false
	}
	node, node_ok := check_at(nodes, root)
	if !node_ok || node.kind != .Identifier_Expression {
		return false
	}
	text, text_ok := check_node_text(state, node)
	return text_ok && text == "typeid"
}

// What one `$N` length use declares: normal resolution, a
// bindable dependency, an unbindable dependency after reporting,
// or a finished report without recording.
Length_Action :: enum {
	Resolve_Normal,
	Record_Dep,
	Record_Dead,
	Done_Reported,
}

// One recorded `$N` length use within a signature: the bound, the
// resolved element under the `[0]` placeholder, the element
// spelling for bound goal spellings, and the value-parameter
// position (-1 when no argument can bind).
Length_Spec :: struct {
	bound:         Length_Bound,
	elem:          semantic.Type_ID,
	elem_spelling: string,
	n_param:       int,
	n_name:        int,
	set:           bool,
}

// Decides one `$N` length use against the signature: `$`-marked
// bounds redeclare against the `$` name declarations, value
// parameters record a dependency, plain parameters report the
// runtime length and record an unbindable dependency, and anything
// else reports the undeclared name and records one. Fresh `$`
// bounds and type variables keep the normal path. Emissions drain
// before returning; false leaves the generic path silently.
@(private="package")
generic_length_action :: proc(state: ^Check_State, info: ^Sig_Info, name_sites: []Poly_Site, sig_scope: semantic.Scope_ID, bound: Length_Bound, upto: int) -> (action: Length_Action, n_param, n_name: int, ok: bool) {
	if bound.poly {
		for site in name_sites {
			if site.name != bound.name {
				continue
			}
			if !generic_report_redeclare(state, bound.name, bound.span, site.span) {
				return .Resolve_Normal, -1, -1, false
			}
			return .Done_Reported, -1, -1, true
		}
		return .Resolve_Normal, -1, -1, true
	}
	kind, param, name_index := generic_length_site(info, bound.name, upto)
	switch kind {
	case .Value_Param:
		return .Record_Dep, param, name_index, true
	case .Plain_Param:
		found, poly_error := semantic.check_poly_length_count(bound.name, bound.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if poly_error == .Exhausted {
			state.error = .Capacity
			return .Resolve_Normal, -1, -1, false
		}
		if poly_error != .None {
			state.error = .Artifact_Failure
			return .Resolve_Normal, -1, -1, false
		}
		if !check_drain(state, found) {
			return .Resolve_Normal, -1, -1, false
		}
		return .Record_Dead, -1, -1, true
	case .None:
	}
	if generic_scope_has_poly(state, sig_scope, bound.name) {
		return .Resolve_Normal, -1, -1, true
	}
	if !generic_report_undeclared(state, bound.name, bound.span) {
		return .Resolve_Normal, -1, -1, false
	}
	return .Record_Dead, -1, -1, true
}

// Reports whether the signature scope already minted a `$` type
// variable for a name, keeping type-variable lengths on the
// normal path.
@(private="package")
generic_scope_has_poly :: proc(state: ^Check_State, scope: semantic.Scope_ID, name: string) -> bool {
	key: [128]u8
	if len(name) + 1 > len(key) {
		return false
	}
	key[0] = '$'
	copy(key[1:], name)
	found, lookup_error := semantic.lookup_name(state.artifact, scope, string(key[:len(name) + 1]))
	if lookup_error != .None || found == 0 {
		return false
	}
	kind, kind_error := semantic.symbol_kind(state.artifact, found)
	return kind_error == .None && kind == .Type_Name
}

// Resolves one recorded `$N` length's element and stores the `[0]`
// placeholder pattern with its dependency spec. The element
// outcome passes through: reported ends the declaration after
// draining, anything else ends it silently.
@(private="package")
generic_record_length :: proc(state: ^Check_State, sig_scope: semantic.Scope_ID, nodes: []syntax.Node, bound: Length_Bound, minted: ^[dynamic]semantic.Type_ID, pattern: ^Resolve_Result, spec: ^Length_Spec, n_param, n_name: int, scratch: mem.Allocator) -> Resolve_Outcome {
	elem_resolved, elem_outcome := generic_resolve_part(state, sig_scope, nodes, bound.elem, minted, scratch)
	if elem_outcome != .Resolved {
		return elem_outcome
	}
	placeholder, array_error := semantic.artifact_array(state.artifact, elem_resolved.pattern, 0)
	if array_error != .None || placeholder == 0 {
		state.error = .Artifact_Failure
		return .Failed
	}
	pattern^ = Resolve_Result{pattern = placeholder, spelling = elem_resolved.spelling}
	spec^ = Length_Spec{bound = bound, elem = elem_resolved.pattern, elem_spelling = elem_resolved.spelling, n_param = n_param, n_name = n_name, set = true}
	return .Resolved
}

// Resolves one signature part in the shared `$` scope, collecting
// minted variables. Undeclared names report at their span;
// specializations and other failures end silently.
@(private="package")
generic_resolve_part :: proc(state: ^Check_State, scope: semantic.Scope_ID, nodes: []syntax.Node, root: syntax.Node_ID, minted: ^[dynamic]semantic.Type_ID, scratch: mem.Allocator, allow_specialized := false) -> (resolved: Resolve_Result, outcome: Resolve_Outcome) {
	check_type_conventions(state, nodes, root)
	pattern, resolve_error := resolve_pattern(state.artifact, scope, state.snapshot, nodes, root, minted, state.description, scratch, &state.matrix_dims)
	if resolve_error == .Undeclared_Name {
		if !generic_report_undeclared(state, pattern.missing_name, pattern.missing_span) {
			return {}, .Failed
		}
		return {}, .Reported
	}
	if resolve_error != .None {
		return {}, .Failed
	}
	if pattern.spec != 0 && !allow_specialized {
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
	dash_found := false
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
		} else if child.kind == .Operator {
			if text, text_ok := check_node_text(state, child); text_ok && text == "---" {
				dash_found = true
			}
		}
	}
	if dash_found && body == 0 && proc_type != 0 {
		// A `---` signature outside a foreign block never
		// declares: only foreign procedures may lack bodies.
		check_report(state, state.decls[index].decl_span, TAG_SEM, "Only a foreign procedure cannot have a body")
		return true, .Checked
	}
	// Conventions validate at declaration even when nested `$`
	// variables skip the rest of generic checking: the walk needs
	// no resolution and matches the reference's declaration-site
	// finding.
	if check_pending_map_key(state, state.scope, nodes, proc_type, state.decls[index].name, scratch, 0) { return true, .Deferred }
	check_type_conventions(state, nodes, proc_type)
	if proc_type == 0 || body == 0 {
		return true, .Skipped
	}
	if check_proc_tag_policy(state, nodes, proc_type, state.scope, scratch) {
		if state.error != .None {
			return true, .Skipped
		}
		return true, .Checked
	}
	if state.error != .None {
		return true, .Skipped
	}
	if state.decls[index].attr_wrapper != 0 {
		attr_wait, attr_ok := check_file_proc_attrs(state, index, nodes, proc_type, scratch)
		if !attr_ok || state.error != .None {
			return true, .Skipped
		}
		if attr_wait {
			return true, .Deferred
		}
	}
	type_kids: [10]syntax.Node_ID
	type_count := check_children(nodes, proc_type, type_kids[:])
	if type_count < 0 {
		return true, .Skipped
	}
	site_buffer: [GENERIC_POLY_SITES]Poly_Site
	site_count := 0
	name_buffer: [GENERIC_POLY_SITES]Poly_Site
	name_count := 0
	nested := false
	for i in 0..<type_count {
		child, child_ok := check_at(nodes, type_kids[i])
		if !child_ok {
			return true, .Skipped
		}
		if child.kind == .Where_Clause {
			return true, .Skipped
		}
		if child.kind == .Procedure_Tag_List {
			continue
		}
		if child.kind == .Parameter_List || child.kind == .Result_List {
			if !generic_scan_poly(state, nodes, type_kids[i], site_buffer[:], &site_count, &nested, 0) {
				return true, .Skipped
			}
		}
		if child.kind == .Parameter_List {
			if !generic_scan_names(state, nodes, type_kids[i], name_buffer[:], &name_count) {
				return true, .Skipped
			}
		}
	}
	if site_count == 0 && name_count == 0 {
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
	for i in 1..<name_count {
		for j in 0..<i {
			if name_buffer[i].name != name_buffer[j].name {
				continue
			}
			if !generic_report_redeclare(state, name_buffer[i].name, name_buffer[i].span, name_buffer[j].span) {
				return true, .Skipped
			}
			return true, .Checked
		}
	}
	info: Sig_Info
	if !generic_read_signature(state, nodes, proc_type, &info) {
		return true, .Skipped
	}
	// Multi-result shapes keep today's unchecked path; void and one
	// resolved result record.
	if info.result_count > 1 {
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
	length_specs: [32]Length_Spec
	invalid_no_alias := false
	for i in 0..<info.param_count {
		if info.params[i].types == 0 && info.params[i].default == 0 {
			return true, .Skipped
		}
		if info.params[i].default != 0 && generic_param_is_poly(&info, i) {
			is_type := generic_type_is_typeid(state, nodes, info.params[i].types)
			span := source.Span{}
			if is_type {
				type_node, type_ok := check_at(nodes, info.params[i].types)
				if !type_ok {
					return true, .Skipped
				}
				span = type_node.span
			} else {
				default_node, default_ok := check_at(nodes, info.params[i].default)
				if !default_ok {
					return true, .Skipped
				}
				span = default_node.span
			}
			default_found, default_error := semantic.check_poly_param_default(is_type, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if default_error == .Exhausted {
				state.error = .Capacity
				return true, .Skipped
			}
			if default_error != .None {
				state.error = .Artifact_Failure
				return true, .Skipped
			}
			if !check_drain(state, default_found) {
				return true, .Skipped
			}
			return true, .Checked
		}
		if info.params[i].types != 0 {
			bound, bound_ok := generic_length_bound(state, nodes, info.params[i].types)
			if bound_ok {
				action, n_param, n_name, action_ok := generic_length_action(state, &info, name_buffer[:name_count], sig_scope, bound, i)
				if !action_ok {
					return true, .Skipped
				}
				if action == .Done_Reported {
					return true, .Checked
				}
				if action == .Record_Dep || action == .Record_Dead {
					record_outcome := generic_record_length(state, sig_scope, nodes, bound, &minted, &patterns[i], &length_specs[i], n_param, n_name, scratch)
					if record_outcome == .Reported {
						return true, .Checked
					}
					if record_outcome == .Failed {
						return true, .Skipped
					}
					continue
				}
			}
			resolved, outcome := generic_resolve_part(state, sig_scope, nodes, info.params[i].types, &minted, scratch, info.params[i].any_int)
			if outcome == .Reported {
				return true, .Checked
			}
			if outcome == .Failed {
				return true, .Skipped
			}
			patterns[i] = resolved
			if info.params[i].by_ptr && !check_by_ptr_type(state, info.params[i], nodes, resolved.pattern) {
				if state.error != .None { return true, .Skipped }
				invalid_no_alias = true
			}
			if info.params[i].no_alias && !check_no_alias_type(state, info.params[i], nodes, resolved.pattern) {
				if state.error != .None { return true, .Skipped }
				invalid_no_alias = true
			}
			if info.params[i].no_capture && !check_no_capture_type(state, info.params[i], nodes, resolved.pattern) {
				if state.error != .None { return true, .Skipped }
				invalid_no_alias = true
			}
			if info.params[i].any_int && !check_any_int_type(state, info.params[i], nodes, resolved.pattern, resolved.spec, scratch) {
				if state.error != .None { return true, .Skipped }
				invalid_no_alias = true
			}
		}
	}
	if invalid_no_alias { return true, .Checked }
	result_resolved: Resolve_Result
	result_spec: Length_Spec
	result_is_length := false
	result_bound, result_bound_ok := generic_length_bound(state, nodes, info.result.types)
	if info.result_count == 0 {
		result_bound_ok = false
	}
	if result_bound_ok {
		result_action, result_n_param, result_n_name, result_action_ok := generic_length_action(state, &info, name_buffer[:name_count], sig_scope, result_bound, info.param_count)
		if !result_action_ok {
			return true, .Skipped
		}
		if result_action == .Done_Reported {
			return true, .Checked
		}
		if result_action == .Record_Dep || result_action == .Record_Dead {
			result_outcome := generic_record_length(state, sig_scope, nodes, result_bound, &minted, &result_resolved, &result_spec, result_n_param, result_n_name, scratch)
			if result_outcome == .Reported {
				return true, .Checked
			}
			if result_outcome == .Failed {
				return true, .Skipped
			}
			result_is_length = true
		}
	}
	if !result_is_length && info.result_count == 1 {
		resolved, outcome := generic_resolve_part(state, sig_scope, nodes, info.result.types, &minted, scratch)
		if outcome == .Reported {
			return true, .Checked
		}
		if outcome == .Failed {
			return true, .Skipped
		}
		result_resolved = resolved
	}
	if info.result_count == 1 {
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
	length_total := 0
	for i in 0..<info.param_count {
		if length_specs[i].set {
			length_total += info.params[i].name_count
		}
	}
	if result_spec.set {
		length_total += 1
	}
	lengths: []Poly_Length
	if length_total > 0 {
		lengths = make([]Poly_Length, length_total, state.allocator)
		if lengths == nil {
			state.error = .Capacity
			return true, .Skipped
		}
	}
	lengths_done := false
	defer if !lengths_done && lengths != nil {
		delete(lengths, state.allocator)
	}
	length_at := 0
	bases: [32]int
	slot := 0
	for i in 0..<info.param_count {
		pattern := patterns[i].pattern
		if info.params[i].types == 0 {
			pattern = defaults[i].type
		}
		if pattern == 0 {
			return true, .Skipped
		}
		bases[i] = slot
		for j in 0..<info.params[i].name_count {
			parameter_symbol, symbol_error := semantic.artifact_symbol(state.artifact, info.params[i].names[j].text, params_scope, .Variable, pattern, false, info.params[i].names[j].span)
			if symbol_error != .None {
				state.error = .Artifact_Failure
				return true, .Skipped
			}
			if info.params[i].any_int {
				if mark_error := semantic.artifact_mark_parameter_any_int(state.artifact, parameter_symbol); mark_error != .None {
					state.error = .Artifact_Failure
					return true, .Skipped
				}
			}
			if info.params[i].no_capture {
				if mark_error := semantic.artifact_mark_parameter_no_capture(state.artifact, parameter_symbol); mark_error != .None {
					state.error = .Artifact_Failure
					return true, .Skipped
				}
			}
			if info.params[i].by_ptr {
				if mark_error := semantic.artifact_mark_parameter_by_ptr(state.artifact, parameter_symbol); mark_error != .None {
					state.error = .Artifact_Failure
					return true, .Skipped
				}
			}
			if info.params[i].no_alias {
				if mark_error := semantic.artifact_mark_parameter_no_alias(state.artifact, parameter_symbol); mark_error != .None {
					state.error = .Artifact_Failure
					return true, .Skipped
				}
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
				any_int = info.params[i].any_int,
				pattern = pattern,
				spec = patterns[i].spec,
				spelling = patterns[i].spelling,
				spec_spelling = "",
				has_default = info.params[i].default != 0,
				default = defaults[i],
				default_span = default_span,
				default_spelling = default_spelling,
			}
			if length_specs[i].set {
				value_slot := -1
				if length_specs[i].n_param >= 0 && length_specs[i].n_param < len(bases) {
					value_slot = bases[length_specs[i].n_param] + length_specs[i].n_name
				}
				lengths[length_at] = Poly_Length{slot = slot, value_slot = value_slot, elem = length_specs[i].elem, elem_spelling = length_specs[i].elem_spelling, span = length_specs[i].bound.span}
				length_at += 1
			}
			slot += 1
		}
	}
	if result_spec.set {
		value_slot := -1
		if result_spec.n_param >= 0 && result_spec.n_param < len(bases) {
			value_slot = bases[result_spec.n_param] + result_spec.n_name
		}
		lengths[length_at] = Poly_Length{slot = -1, value_slot = value_slot, elem = result_spec.elem, elem_spelling = result_spec.elem_spelling, span = result_spec.bound.span}
		length_at += 1
	}
	if info.result_count == 1 {
		result_name := "result"
		if info.result.name_count > 0 {
			result_name = info.result.names[0].text
		}
		result_node, result_node_ok := check_at(nodes, info.result.types)
		if !result_node_ok {
			return true, .Skipped
		}
		_, result_symbol_error := semantic.artifact_symbol(state.artifact, result_name, results_scope, .Variable, result_resolved.pattern, false, result_node.span)
		if result_symbol_error != .None {
			state.error = .Artifact_Failure
			return true, .Skipped
		}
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
	state.generics[index] = Generic_Sig{set = true, params = call_params, vars = minted[:], result = result_resolved.pattern, proc_type = proc_id, convention = info.convention, lengths = lengths, scope = state.scope}
	call_params_done = true
	lengths_done = true
	minted_done = true
	return true, .Checked
}

// Maximum instantiated body walks per generic declaration.
// Each unique instantiation walks once; recursive instantiations
// with ever-growing types would otherwise walk forever (the
// reference hangs on those), so the cap stops the declaration's
// walks silently when full.
GENERIC_INSTANTIATION_WALKS :: 16

// One instantiation's substituted view for a body walk: concrete
// slot patterns alongside the minted variables, with each
// variable's inferred type (the variable itself when uninferred).
// Length materialization already fixed `$N` counts inside the
// patterns before substitution.
Generic_Inst :: struct {
	patterns:  []semantic.Type_ID,
	variables: []semantic.Type_ID,
}

// Hashes one instantiation key over substituted slot patterns so
// repeated calls share one walk. Collisions skip a walk silently,
// keeping the fail-closed direction.
@(private="package", require_results)
generic_instantiation_key :: proc(patterns: []semantic.Type_ID) -> u64 {
	key: u64 = 14695981039346656037
	for pattern in patterns {
		key = (key ~ u64(pattern)) * 1099511628211
	}
	key = (key ~ u64(len(patterns))) * 1099511628211
	return key
}

// Reports whether a span already produced a body finding for the
// declaration, so later instantiations keep first wording wins.
@(private="package", require_results)
generic_span_reported :: proc(record: ^Generic_Sig, span: source.Span) -> bool {
	if record == nil {
		return false
	}
	for i in 0..<record.reported_count {
		if i < 0 || i >= len(record.reported) {
			return true
		}
		if record.reported[i] == span {
			return true
		}
	}
	return false
}

// Walks one recorded generic's body for one call's instantiation,
// inline at a successful call with evaluated arguments. Slot
// patterns substitute with the call's inferred types over the
// length-materialized parameters; uninferred variables keep their
// identity and declare untyped through the existing blanking.
// Declaration nodes borrow per-declaration scratch, so the
// declaration value re-parses here into that same scratch; the
// walker's own body buffer is untouched, and the caller's active
// window restores after. The instantiation key goes up before
// walking so recursion and call retries never re-walk; new body
// spans join the record's reported set after, bounded by the same
// cap. Findings drain at the instantiation site through the
// walk's ordinary paths, ordered with everything else at the end.
@(private="package")
generic_walk_called :: proc(state: ^Check_State, index: int, mat_params: []semantic.Poly_Param, vars, inferred: []semantic.Type_ID, scratch: mem.Allocator) {
	record := &state.generics[index]
	if len(vars) != len(inferred) {
		return
	}
	inst_patterns := make([]semantic.Type_ID, len(mat_params), scratch)
	if len(mat_params) > 0 && inst_patterns == nil {
		return
	}
	for param, i in mat_params {
		substituted, subst_error := semantic.substitute_poly(state.artifact, param.pattern, vars, inferred, 0)
		if subst_error != .None {
			return
		}
		inst_patterns[i] = substituted
	}
	inst_variables := make([]semantic.Type_ID, len(vars), scratch)
	if len(vars) > 0 && inst_variables == nil {
		return
	}
	for variable, i in vars {
		if inferred[i] != 0 {
			inst_variables[i] = inferred[i]
		} else {
			inst_variables[i] = variable
		}
	}
	key := generic_instantiation_key(inst_patterns)
	for i in 0..<record.walked_count {
		if i < 0 || i >= len(record.walked) {
			return
		}
		if record.walked[i] == key {
			return
		}
	}
	if record.walked_count < 0 || record.walked_count >= len(record.walked) {
		return
	}
	record.walked[record.walked_count] = key
	record.walked_count += 1
	before := state.msg_used
	saved_active := state.active
	saved_record := state.generic_record
	root, parse_ok := check_clean_parse(state, state.decls[index].value_range)
	if !parse_ok {
		state.active = saved_active
		return
	}
	// Twin of the declaration scan above: the re-parsed value is
	// the same procedure expression, so the same shape answers
	// the signature and body nodes. Anything else keeps the
	// unchecked path without findings.
	root_node, root_ok := check_at(state.active, root)
	if !root_ok || root_node.kind != .Procedure_Expression {
		state.active = saved_active
		return
	}
	kids: [4]syntax.Node_ID
	count := check_children(state.active, root, kids[:])
	if count < 0 {
		state.active = saved_active
		return
	}
	proc_type: syntax.Node_ID
	body: syntax.Node_ID
	for i in 0..<count {
		child, child_ok := check_at(state.active, kids[i])
		if !child_ok {
			state.active = saved_active
			return
		}
		if child.kind == .Procedure_Type {
			if proc_type != 0 {
				state.active = saved_active
				return
			}
			proc_type = kids[i]
		} else if child.kind == .Region {
			if body != 0 {
				state.active = saved_active
				return
			}
			body = kids[i]
		}
	}
	if proc_type == 0 || body == 0 {
		state.active = saved_active
		return
	}
	inst := Generic_Inst{patterns = inst_patterns, variables = inst_variables}
	state.generic_record = record
	check_proc_body_walk(state, state.decls[index].name, record.scope, false, proc_type, body, state.active, scratch, index, inst)
	state.generic_record = saved_record
	state.active = saved_active
	for i in before..<state.msg_used {
		if i < 0 || i >= len(state.messages) {
			break
		}
		span := state.messages[i].primary
		if generic_span_reported(record, span) {
			continue
		}
		if record.reported_count < 0 || record.reported_count >= len(record.reported) {
			break
		}
		record.reported[record.reported_count] = span
		record.reported_count += 1
	}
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
	Missing_Context,
	Ready,
	Deferred,
	Skipped,
}

// Whether a call argument expression is addressable for the
// address-taking hint: a variable identifier, or a parenthesized,
// selector, index, or dereference chain bottoming at one, with no
// constant or call result at the leaf and no procedure parameter
// or loop variable at the root. Calls, operators, literals, and
// constants answer false without failing; unexpected shapes fail
// closed the same way. Only the leaf value's constness is visible
// here, so exotic constant-base chains stay approximate.
@(private="package", require_results)
check_arg_addressable :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, value: Check_Value) -> bool {
	current := id
	for _ in 0..=32 {
		node, node_ok := check_at(nodes, current)
		if !node_ok {
			return false
		}
		#partial switch node.kind {
		case .Selector_Expression:
			kids: [3]syntax.Node_ID
			if check_children(nodes, current, kids[:]) != 3 {
				return false
			}
			current = kids[0]
		case .Index_Expression, .Dereference_Expression:
			kids: [2]syntax.Node_ID
			if check_children(nodes, current, kids[:]) != 2 {
				return false
			}
			current = kids[0]
		case .Parenthesized_Expression:
			kids: [1]syntax.Node_ID
			if check_children(nodes, current, kids[:]) != 1 {
				return false
			}
			current = kids[0]
		case .Identifier_Expression:
			if value.operand.constant != 0 || value.call_proc != 0 {
				return false
			}
			text, text_ok := check_node_text(state, node)
			if !text_ok || len(text) == 0 {
				return false
			}
			found, lookup_error := semantic.lookup_name(state.artifact, state.scope, text)
			if lookup_error != .None || found == 0 {
				return false
			}
			if mark, marked := state.unaddressable[found]; marked && mark != .None {
				return false
			}
			return true
		case:
			return false
		}
	}
	return false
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
check_expand_call_args :: proc(state: ^Check_State, nodes: []syntax.Node, arguments: []syntax.Node_ID, known_proc: semantic.Type_ID, scratch: mem.Allocator) -> (expanded: []semantic.Call_Argument, outcome: Call_Args_Outcome) {
	if len(arguments) > GENERIC_CALL_ARGS {
		return nil, .Skipped
	}
	// Positional goal types from a known concrete procedure so
	// bare composite arguments elaborate: named arguments and
	// polymorphic or otherwise unreadable callees keep the
	// missing-type path.
	param_goals: [GENERIC_CALL_ARGS]semantic.Type_ID
	param_count := 0
	if known_proc != 0 {
		canonical, canonical_error := semantic.type_identity(state.artifact, known_proc)
		if canonical_error == .None && canonical != 0 {
			info, info_error := semantic.type_info(state.artifact, canonical)
			if info_error == .None && info.kind == .Proc {
				filled, fill_error := semantic.proc_param_types(state.artifact, canonical, param_goals[:])
				if fill_error == .None && filled >= 0 && filled <= len(param_goals) {
					param_count = filled
					for p in 0..<param_count {
						if semantic.pattern_has_poly_var(state.artifact, param_goals[p], 0) {
							param_count = 0
							break
						}
					}
				}
			}
		}
	}
	values: [GENERIC_CALL_ARGS]Check_Value
	names: [GENERIC_CALL_ARGS]string
	spellings: [GENERIC_CALL_ARGS]string
	folded: [GENERIC_CALL_ARGS]string
	target_spans: [GENERIC_CALL_ARGS]source.Span
	arg_spans: [GENERIC_CALL_ARGS]source.Span
	targets: [GENERIC_CALL_ARGS]syntax.Node_ID
	// A positional argument may never follow a named one: the
	// reference reports one dedicated diagnostic at the first
	// offending positional and skips every other argument
	// finding, so this pre-scan runs before any evaluation.
	{
		seen_named := false
		for i in 0..<len(arguments) {
			scan_name := ""
			scan_target: syntax.Node_ID
			if !generic_read_argument(state, nodes, arguments[i], &scan_name, &scan_target) {
				return nil, .Skipped
			}
			if len(scan_name) > 0 {
				seen_named = true
				continue
			}
			if seen_named {
				scan_node, scan_ok := check_at(nodes, scan_target)
				if !scan_ok {
					return nil, .Skipped
				}
				scan_found, scan_error := semantic.check_positional_after_named(scan_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if scan_error == .Exhausted {
					state.error = .Capacity
					return nil, .Skipped
				}
				if scan_error != .None {
					state.error = .Artifact_Failure
					return nil, .Skipped
				}
				if !check_drain(state, scan_found) {
					return nil, .Skipped
				}
				return nil, .Skipped
			}
		}
	}
	positional := 0
	named_seen := false
	missing_named_literal := false
	for i in 0..<len(arguments) {
		name := ""
		target: syntax.Node_ID
		if !generic_read_argument(state, nodes, arguments[i], &name, &target) {
			return nil, .Skipped
		}
		goal: semantic.Type_ID
		unknown_name := false
		if len(name) == 0 {
			if !named_seen && positional < param_count {
				goal = param_goals[positional]
			}
		} else {
			named_seen = true
			if known_proc != 0 {
				parameter_type, found, param_error := semantic.proc_named_param_type(state.artifact, known_proc, name)
				if param_error == .None {
					unknown_name = !found
					if found && !semantic.pattern_has_poly_var(state.artifact, parameter_type, 0) { goal = parameter_type }
				}
			}
		}
		value: Check_Value
		literal_target := target
		for {
			part, part_ok := check_at(nodes, literal_target)
			if !part_ok || part.kind != .Parenthesized_Expression { break }
			child: [1]syntax.Node_ID
			if check_operands(state, literal_target, child[:]) != 1 { break }
			literal_target = child[0]
		}
		target_shape, shape_ok := check_at(nodes, literal_target)
		bare_children: [2]syntax.Node_ID
		if unknown_name && shape_ok && target_shape.kind == .Composite_Expression && check_children(nodes, literal_target, bare_children[:]) == 1 {
			list, list_ok := check_at(nodes, bare_children[0])
			if list_ok && list.kind == .Element_List {
				found, report_error := semantic.check_missing_composite_type(target_shape.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, found, report_error) { return nil, .Skipped }
				value = {poisoned = true, ok = true}
				missing_named_literal = true
			} else {
				value = check_array_element_goal(state, nodes, target, goal, scratch)
			}
		} else {
			value = check_array_element_goal(state, nodes, target, goal, scratch)
		}
		if value.deferred {
			return nil, .Deferred
		}
		// Call arguments never splice assertions: `take(u.(int))`
		// takes the asserted value even when the callee takes
		// two parameters.
		value.assert_second = 0
		if len(name) == 0 { positional += check_expansion_width(state, value) }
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
		// Bare postfix-`^` dereferences report at the caret
		// operator so the appended-`&` suggestion reads against
		// it; every other shape keeps the whole argument span.
		report_span := target_node.span
		if target_node.kind == .Dereference_Expression {
			shape: [2]syntax.Node_ID
			if check_children(nodes, target, shape[:]) == 2 {
				operator_node, operator_ok := check_at(nodes, shape[1])
				if operator_ok && operator_node.kind == .Operator {
					report_span = operator_node.span
				}
			}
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
				if !value.call_binding_failed {
					if !check_report_void_use(state, target_node.span, spelling) {
						return nil, .Skipped
					}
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
		target_spans[i] = report_span
		arg_spans[i] = arg_node.span
		targets[i] = target
	}
	if missing_named_literal { return nil, .Missing_Context }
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
			expanded_list[at] = semantic.Call_Argument{name = names[i], value = values[i].operand, spelling = spellings[i], span = target_spans[i], folded = folded[i], arg_span = arg_spans[i], poisoned = !values[i].ok || values[i].poisoned || values[i].gated, addressable = check_arg_addressable(state, nodes, targets[i], values[i]), invalid_text = call_invalid_text(spellings[i], values[i].invalid_text, values[i].is_type), is_nil = values[i].is_nil}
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
		// Later argument evaluations reuse the volatile
		// digit/string buffers, so expand the scratch-stable
		// copy taken above instead of the value's live alias.
		values[i].folded = folded[i]
		filled, fill_ok := check_expand_value(state, values[i], target_spans[i], true, scratch, entries)
		if !fill_ok || filled != width {
			if expanded_list != nil {
				delete(expanded_list, state.allocator)
			}
			return nil, .Skipped
		}
		// Fanned-out entries never vouch addressability; the
		// shape walk stays bounded and allocation-free. Single
		// values keep the argument source spelling so
		// parenthesized shapes suggest against their parens.
		addressable := filled == 1 && check_arg_addressable(state, nodes, targets[i], values[i])
		for j in 0..<filled {
			entry_spelling := entries[j].spelling
			if filled == 1 {
				entry_spelling = spellings[i]
			}
			expanded_list[at] = semantic.Call_Argument{value = entries[j].operand, spelling = entry_spelling, folded = entries[j].folded, span = target_spans[i], arg_span = target_spans[i], poisoned = entries[j].poisoned, addressable = addressable, invalid_text = call_invalid_text(entry_spelling, entries[j].invalid_text, entries[j].is_type), is_nil = entries[j].is_nil}
			at += 1
		}
	}
	return expanded_list, .Ready
}

// Answers one call argument's invalid-type rendering: a type name
// passed as a value reports the assign-a-type shape at the call.
@(private="package", require_results)
call_invalid_text :: proc(spelling, invalid: string, is_type: bool) -> string {
	if is_type && len(invalid) == 0 {
		return spelling
	}
	return invalid
}

// Renders `[<count>]<element>` goal spellings into the caller's
// buffer: at most 20 digits plus brackets, so short buffers fail.
@(private="package")
generic_length_spelling :: proc(count: u64, elem: string, out: []u8) -> (string, bool) {
	width := 1
	scaled := count
	for scaled >= 10 {
		width += 1
		scaled /= 10
	}
	if 2 + width + len(elem) > len(out) {
		return "", false
	}
	out[0] = '['
	rest := count
	for i := width - 1; i >= 0; i -= 1 {
		out[1 + i] = u8(rest % 10) + '0'
		rest /= 10
	}
	at := 1 + width
	at += copy(out[at:], "]")
	at += copy(out[at:], elem)
	return string(out[:at]), true
}

// Binds one `$N` value slot to its call argument for length
// reading. Exactly one clean binding judges: the positional
// argument at the slot index with no matching name, or one named
// argument with no positional occupant. Anything else stays
// missing: duplicates report through the arity checker while the
// length falls back, matching the reference unbound goals.
@(private="package")
generic_length_arg :: proc(call_arguments: []semantic.Call_Argument, params: []semantic.Poly_Param, slot: int) -> int {
	if slot < 0 || slot >= len(params) {
		return -1
	}
	name := params[slot].name
	position := 0
	positional := -1
	for arg, index in call_arguments {
		if arg.name != "" {
			continue
		}
		if position == slot {
			positional = index
		}
		position += 1
	}
	named := -1
	named_count := 0
	for arg, index in call_arguments {
		if arg.name == "" {
			continue
		}
		if arg.name == name {
			named = index
			named_count += 1
		}
	}
	if positional >= 0 {
		if named_count > 0 {
			return -1
		}
		return positional
	}
	if named_count != 1 {
		return -1
	}
	return named
}

// Judges one `$N` value slot from the call arguments. Missing and
// poisoned arguments stay absent for the arity checker, and query
// failures do the same; only classified integers judge further.
// Absent judgments answer Bound with a zero count the caller
// never reads.
@(private="package")
generic_judge_length :: proc(state: ^Check_State, call_arguments: []semantic.Call_Argument, params: []semantic.Poly_Param, slot: int) -> (count: u64, status: semantic.Poly_Length_Status, present: bool, arg: int) {
	target := generic_length_arg(call_arguments, params, slot)
	if target < 0 || target >= len(call_arguments) || call_arguments[target].poisoned {
		return 0, .Bound, false, -1
	}
	value_count, value_status, length_error := semantic.poly_length_value(state.artifact, call_arguments[target].value, state.description)
	if length_error != .None {
		return 0, .Bound, false, -1
	}
	return value_count, value_status, true, target
}

// Reports one judged length and drains before returning: bound
// counts stay silent while constness reports at the argument and
// every other shape reports at the declaring length.
@(private="package")
generic_report_length :: proc(state: ^Check_State, dep: Poly_Length, status: semantic.Poly_Length_Status, arg: semantic.Call_Argument) -> (diagnostics: int, ok: bool) {
	switch status {
	case .Bound:
		return 0, true
	case .Not_Constant:
		found, poly_error := semantic.check_poly_const_arg(arg.spelling, arg.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if poly_error == .Exhausted {
			state.error = .Capacity
			return 0, false
		}
		if poly_error != .None {
			state.error = .Artifact_Failure
			return 0, false
		}
		if !check_drain(state, found) {
			return 0, false
		}
		return found, true
	case .Not_Integer:
		// Non-constant arguments stay silent here: their conversion
		// already fails loudly, and the reference skips length
		// validation for them.
		if arg.value.constant == 0 {
			return 0, true
		}
		found, poly_error := semantic.check_poly_length_count("", dep.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if poly_error == .Exhausted {
			state.error = .Capacity
			return 0, false
		}
		if poly_error != .None {
			state.error = .Artifact_Failure
			return 0, false
		}
		if !check_drain(state, found) {
			return 0, false
		}
		return found, true
	case .Negative:
		text := arg.folded
		if len(text) == 0 {
			text = arg.spelling
		}
		found, poly_error := semantic.check_poly_length_bound(true, text, dep.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if poly_error == .Exhausted {
			state.error = .Capacity
			return 0, false
		}
		if poly_error != .None {
			state.error = .Artifact_Failure
			return 0, false
		}
		if !check_drain(state, found) {
			return 0, false
		}
		return found, true
	case .Too_Large:
		text := arg.folded
		if len(text) == 0 {
			text = arg.spelling
		}
		found, poly_error := semantic.check_poly_length_bound(false, text, dep.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if poly_error == .Exhausted {
			state.error = .Capacity
			return 0, false
		}
		if poly_error != .None {
			state.error = .Artifact_Failure
			return 0, false
		}
		if !check_drain(state, found) {
			return 0, false
		}
		return found, true
	}
	return 0, true
}

// Instantiates one dependency to its `[V]element` goal with the
// composed spelling, or to `[0]` for anything unbound. Failures
// abort the call path.
@(private="package")
generic_place_length :: proc(state: ^Check_State, answered: ^semantic.Type_ID, made: []semantic.Poly_Param, dep: Poly_Length, count: u64, scratch: mem.Allocator) -> bool {
	goal, goal_error := semantic.artifact_array(state.artifact, dep.elem, count)
	if goal_error != .None || goal == 0 {
		state.error = .Artifact_Failure
		return false
	}
	if dep.slot < 0 {
		answered^ = goal
		return true
	}
	if dep.slot >= len(made) {
		state.error = .Artifact_Failure
		return false
	}
	buf := make([]u8, 2 + 20 + len(dep.elem_spelling), scratch)
	if buf == nil {
		state.error = .Capacity
		return false
	}
	spelling, spelling_ok := generic_length_spelling(count, dep.elem_spelling, buf)
	if !spelling_ok {
		state.error = .Capacity
		return false
	}
	made[dep.slot].pattern = goal
	made[dep.slot].spelling = spelling
	made[dep.slot].length_bound = true
	return true
}

// Materializes `$N` length goals for one generic call: copies the
// recorded parameters, judges each value slot once from its
// argument, and instantiates every dependency to its bound goal
// with a `[0]` fallback for anything unbound. Non-constant
// integers report constness at the argument, non-integers,
// negatives, and overflows report at the declaring length, and
// every finding drains before the call checker reuses the wire.
// Records without dependencies answer their stored patterns with
// no work.
@(private="package")
generic_materialize_lengths :: proc(state: ^Check_State, record: Generic_Sig, call_arguments: []semantic.Call_Argument, scratch: mem.Allocator) -> (params: []semantic.Poly_Param, result: semantic.Type_ID, diagnostics: int, ok: bool) {
	if len(record.lengths) == 0 {
		return record.params, record.result, 0, true
	}
	made := make([]semantic.Poly_Param, len(record.params), scratch)
	if len(record.params) > 0 && made == nil {
		state.error = .Capacity
		return nil, 0, 0, false
	}
	copy(made, record.params)
	judged := make([]bool, len(made), scratch)
	counts := make([]u64, len(made), scratch)
	kinds := make([]semantic.Poly_Length_Status, len(made), scratch)
	present := make([]bool, len(made), scratch)
	args := make([]int, len(made), scratch)
	if len(made) > 0 && (judged == nil || counts == nil || present == nil || kinds == nil || args == nil) {
		state.error = .Capacity
		return nil, 0, 0, false
	}
	answered := record.result
	reported := 0
	for dep in record.lengths {
		count := u64(0)
		slot := dep.value_slot
		if slot >= 0 && slot < len(made) {
			if !judged[slot] {
				judged[slot] = true
				counts[slot], kinds[slot], present[slot], args[slot] = generic_judge_length(state, call_arguments, made, slot)
			}
			if present[slot] {
				arg := args[slot]
				if arg < 0 || arg >= len(call_arguments) {
					state.error = .Artifact_Failure
					return nil, 0, 0, false
				}
				count = counts[slot]
				if kinds[slot] != .Bound {
					found, report_ok := generic_report_length(state, dep, kinds[slot], call_arguments[arg])
					if !report_ok {
						return nil, 0, 0, false
					}
					reported += found
					count = 0
				}
			}
		}
		if !generic_place_length(state, &answered, made, dep, count, scratch) {
			return nil, 0, 0, false
		}
	}
	return made, answered, reported, true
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
	if callee.kind == .Basic_Directive {
		return check_compile_assert_literal(state, node, id, scratch)
	}
	if callee.kind != .Identifier_Expression {
		return check_indirect_call(state, node, kids[0], scratch)
	}
	text, text_ok := check_node_text(state, callee)
	if !text_ok || len(text) == 0 {
		return {ok = false}
	}
	// The `typeid_of` builtin never declares: it answers the typeid
	// of its single type argument through its own checker.
	if text == "typeid_of" {
		return check_typeid_of_call(state, node, id, scratch)
	}
	found, lookup_error := semantic.lookup_name(state.artifact, state.scope, text)
	if lookup_error == .Unresolved || (lookup_error == .None && found == 0) {
		// The implicit `context` value never declares: outside
		// procedures and in procedures without one it reports
		// its own shape, while procedures with one evaluate the
		// callee through the indirect path so the call reports
		// the non-procedure shape.
		if text == "context" {
			if state.proc_depth == 0 || !state.context_available {
				if !check_report_context(state, callee.span, false) {
					return {ok = false}
				}
				call_text, call_ok := check_node_text(state, node)
				if !call_ok {
					return {ok = false}
				}
				return Check_Value{spelling = call_text, poisoned = true, ok = true}
			}
			return check_indirect_call(state, node, kids[0], scratch)
		}
		// The assertion builtins never declare: with no shadowing
		// declaration in scope they check through their own
		// checker, which mints hidden procedure types with the
		// reference signatures. Type-layout queries answer
		// through their own checker the same way. Anything else
		// spelling a builtin type converts through the shared
		// cast checker.
		if text == "assert" || text == "panic" || text == "unreachable" || text == "ensure" || text == "unimplemented" {
			return check_assertion_call(state, node, id, text, scratch)
		}
		if text == "size_of" || text == "align_of" {
			return check_size_of_call(state, node, id, text, scratch)
		}
		if text == "len" || text == "cap" {
			return check_len_call(state, node, id, text, scratch)
		}
		if text == "offset_of" || text == "offset_of_by_string" {
			return check_offset_of_call(state, node, id, text, scratch)
		}
		if text == "type_info_of" {
			return check_type_info_of_call(state, node, id, scratch)
		}
		// The `type_of` builtin never declares: with no shadowing
		// declaration in scope it answers its operand's type
		// through its own checker.
		if text == "type_of" {
			return check_type_of_call(state, node, id, scratch)
		}
		// The math builtins never declare: with no shadowing
		// declaration in scope they check through their own
		// checkers, which fold constant arguments and convert
		// the rest toward the first typed domain.
		if text == "min" || text == "max" || text == "clamp" {
			return check_min_max_call(state, node, id, text, scratch)
		}
		if text == "abs" {
			return check_abs_call(state, node, id, scratch)
		}
		resolver := Resolver{artifact = state.artifact}
		if builtin, builtin_ok := resolve_builtin(&resolver, text); builtin_ok {
			return check_conversion_call(state, node, id, builtin, scratch)
		}
		// All file-level names record before checking, and body
		// locals declare before use, so a missed callee can never
		// resolve on a later pass: report through the ordinary use
		// entry at the callee span and conclude poisoned, matching
		// identifier uses. Forward-declared names are found (though
		// untyped) and keep the deferral path below.
		used, use_diagnostics, use_error := semantic.check_use(state.artifact, state.scope, text, callee.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		_ = used
		if use_error == .Exhausted {
			state.error = .Capacity
			return {ok = false}
		}
		if use_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		if !check_drain(state, use_diagnostics) {
			return {ok = false}
		}
		call_text, call_ok := check_node_text(state, node)
		if !call_ok {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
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
	index := generic_decl_index(state, found)
	if symbol_type == 0 {
		// Untyped callees are forward references, except
		// single-member procedure groups, which route to the
		// member and check through the normal paths below under
		// the group name. Multi-member groups check through
		// overload trials; anything else defers as before.
		if member, single := generic_group_member(state, index); single {
			member_type, member_error := semantic.symbol_type(state.artifact, member)
			if member_error != .None {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			if member_type == 0 {
				return {deferred = true, ok = true}
			}
			found = member
			symbol_type = member_type
			index = generic_decl_index(state, found)
		} else {
			return check_group_call(state, node, id, text, index, scratch)
		}
	}
	if index < 0 || !state.generics[index].set {
		return check_direct_call(state, node, id, text, found, symbol_type, scratch)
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
	call_arguments, args_outcome := check_expand_call_args(state, nodes, arguments[:argument_count], 0, scratch)
	defer if call_arguments != nil {
		delete(call_arguments, state.allocator)
	}
	switch args_outcome {
	case .Deferred:
		return {deferred = true, ok = true}
	case .Skipped, .Missing_Context:
		return {ok = false}
	case .Ready:
	}
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	return finish_group_generic(state, node, text, index, call_arguments, call_text, scratch)
}

// Checks one call expression against a concrete procedure type:
// evaluates arguments in order and answers through `check_call`.
// Void calls answer with no operand and multi-result calls with
// the first result, both carrying the callee type so value lists
// can fan out per result; findings poison the value instead, which
// still expands. Non-procedure callees report through the callee
// path below; polymorphic and otherwise uncountable callees keep
// the unchecked path.
@(private="package")
check_direct_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, name: string, found: semantic.Symbol_ID, symbol_type: semantic.Type_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	results, count_error := semantic.proc_result_count(state.artifact, symbol_type)
	if count_error == .Invalid_Kind {
		return check_non_proc_call(state, node, id, name, found, symbol_type, scratch)
	}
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
	call_arguments, args_outcome := check_expand_call_args(state, nodes, arguments[:argument_count], symbol_type, scratch)
	defer if call_arguments != nil {
		delete(call_arguments, state.allocator)
	}
	switch args_outcome {
	case .Deferred:
		return {deferred = true, ok = true}
	case .Skipped:
		return {ok = false}
	case .Missing_Context:
		call_text, call_ok := check_node_text(state, node)
		if !call_ok { return {ok = false} }
		if results == 0 { return {spelling = call_text, ok = true, call_proc = symbol_type} }
		result_types := make([]semantic.Type_ID, results, scratch)
		if result_types == nil { state.error = .Capacity; return {ok = false} }
		filled, result_error := semantic.proc_result_types(state.artifact, symbol_type, result_types)
		if result_error != .None || filled != results { state.error = .Artifact_Failure; return {ok = false} }
		return {operand = {type = result_types[0]}, spelling = call_text, ok = true, call_proc = symbol_type}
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
		// Overflow collapses the call to an undetermined single
		// value; every other failure keeps the declared result
		// shape (type and call identity) so outer positions
		// still check against it. Binding failures additionally
		// mark the value so select checks stay silent and void
		// uses stay silent while `&` keeps its taken shape.
		overflowed, binding_failed, trial_error := semantic.check_call_trial(state.artifact, symbol_type, name, call_arguments, node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if trial_error == .Exhausted {
			state.error = .Capacity
			return {ok = false}
		}
		if trial_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		if overflowed {
			return {spelling = call_text, poisoned = true, ok = true}
		}
		if answer.type != 0 {
			return {operand = answer, spelling = call_text, poisoned = true, ok = true, call_proc = symbol_type, call_binding_failed = binding_failed}
		}
		return {spelling = call_text, poisoned = true, ok = true, call_proc = symbol_type, call_binding_failed = binding_failed}
	}
	if results == 0 {
		return {spelling = call_text, ok = true, call_proc = symbol_type}
	}
	return {operand = answer, spelling = call_text, ok = true, call_proc = symbol_type}
}

// Reports one call whose callee resolved to a non-procedure type:
// type names convert through the shared conversion path and
// procedure groups still trial, so groups keep the unchecked path,
// as do untracked callees. Anything else reports at the callee span
// and concludes poisoned. Callee findings dominate, so arguments
// never expand on the diagnostic path.
@(private="package")
check_non_proc_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, name: string, found: semantic.Symbol_ID, symbol_type: semantic.Type_ID, scratch: mem.Allocator) -> Check_Value {
	if found == 0 {
		return {ok = false}
	}
	kind, kind_error := semantic.symbol_kind(state.artifact, found)
	if kind_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if kind == .Procedure_Group {
		return {ok = false}
	}
	if kind == .Type_Name {
		// Polymorphic variables have no conversion domain: they
		// keep the unchecked path they always had.
		canonical, canonical_error := semantic.type_identity(state.artifact, symbol_type)
		if canonical_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		if canonical != 0 {
			info, info_error := semantic.type_info(state.artifact, canonical)
			if info_error != .None {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			if info.kind == .Poly {
				return {ok = false}
			}
		}
		return check_conversion_call(state, node, id, symbol_type, scratch)
	}
	span := node.span
	kids: [4]syntax.Node_ID
	if check_children(state.active, id, kids[:]) >= 1 {
		if callee_node, callee_ok := check_at(state.active, kids[0]); callee_ok {
			span = callee_node.span
			if kind == .Constant {
				value := check_eval(state, kids[0], scratch)
				if state.error != .None {return {ok = false}}
				if value.ok && check_untyped_nil_constant(state, value.operand) {
					return check_invalid_indirect_call(state, node, id, value, scratch)
				}
			}
		}
	}
	constant: semantic.Constant_ID = 0
	if stored, stored_ok := state.const_values[found]; stored_ok && stored.type == 0 {
		constant = stored.constant
	}
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	reported, call_error := semantic.check_call_callee(state.artifact, name, symbol_type, constant, span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if call_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	if call_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if !check_drain(state, reported) {
		return {ok = false}
	}
	return {spelling = call_text, poisoned = true, ok = true}
}

// Checks one conversion call `T(v)` where the callee resolved to
// a builtin type (missed lookup) or a non-procedure type name:
// missing and extra arguments report at the whole call without
// evaluating anything, mixed positional and named arguments report
// at the first divergent argument the same way, and a lone
// `field = value` reports at the whole call before its value still
// evaluates for follow-on findings. A single positional value
// evaluates, gates void and multi-result calls at the value span,
// and converts through the shared cast checker, answering the goal
// type with any folded constant. Argument lists longer than the
// batch cap still count as too many either way.
@(private="package")
check_conversion_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, goal: semantic.Type_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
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
	arg_names: [GENERIC_CALL_ARGS]string
	targets: [GENERIC_CALL_ARGS]syntax.Node_ID
	for i in 0..<argument_count {
		if !generic_read_argument(state, nodes, arguments[i], &arg_names[i], &targets[i]) {
			return {ok = false}
		}
	}
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	if argument_count >= 2 {
		first_named := len(arg_names[0]) != 0
		for i in 1..<argument_count {
			if (len(arg_names[i]) != 0) != first_named {
				arg_node, arg_ok := check_at(nodes, arguments[i])
				if !arg_ok {
					return {ok = false}
				}
				reported, arity_error := semantic.check_conversion_arity(state.artifact, goal, .Mixture, arg_node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, reported, arity_error) {
					return {ok = false}
				}
				return Check_Value{spelling = call_text, poisoned = true, ok = true}
			}
		}
		reported, arity_error := semantic.check_conversion_arity(state.artifact, goal, .Too_Many, node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, reported, arity_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	if argument_count == 0 {
		reported, arity_error := semantic.check_conversion_arity(state.artifact, goal, .Missing, node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, reported, arity_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	target_node, target_ok := check_at(nodes, targets[0])
	if !target_ok {
		return {ok = false}
	}
	// A lone `field = value` reports at the whole call, then its
	// value still evaluates and converts for follow-on findings;
	// the arity finding dominates the answer either way.
	named := len(arg_names[0]) != 0
	if named {
		reported, arity_error := semantic.check_conversion_arity(state.artifact, goal, .Named_Field, node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, reported, arity_error) {
			return {ok = false}
		}
	}
	before := state.msg_used
	value := check_eval(state, targets[0], scratch)
	if state.error != .None {
		return {ok = false}
	}
	if value.deferred {
		return {deferred = true, ok = true}
	}
	if !value.ok || value.poisoned {
		zero_divisor := !named && semantic.reported_zero_divisor(state.messages[before:state.msg_used])
		return Check_Value{spelling = call_text, poisoned = true, invalid_nil_operand = !named && value.invalid_nil_operand, invalid_zero_divisor = zero_divisor, invalid_cast_type = !named && value.invalid_cast_type, ok = true}
	}
	if check_untyped_nil_constant(state, value.operand) {
		return Check_Value{spelling = call_text, poisoned = true, invalid_nil_operand = !named, ok = true}
	}
	// Void and multi-result calls gate at the value span: voids take
	// the compound value-use shape here, not the call-argument one.
	if value.call_proc != 0 && !value.gated && len(value.spelling) > 0 {
		yielded, yield_ok := check_call_result_count(state, value.call_proc)
		if !yield_ok {
			return {ok = false}
		}
		if yielded == 0 {
			reported, void_error := semantic.check_void_compound_use(state.artifact, target_node.span, value.spelling, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, reported, void_error) {
				return {ok = false}
			}
			return Check_Value{spelling = call_text, poisoned = true, ok = true}
		}
		if yielded > 1 {
			if !check_report_multi_use(state, target_node.span, value.spelling, yielded) {
				return {ok = false}
			}
			return Check_Value{spelling = call_text, poisoned = true, ok = true}
		}
	}
	spelling, spelling_ok := check_node_text(state, target_node)
	if !spelling_ok {
		return {ok = false}
	}
	// Union goals convert with declaration-style diagnostics
	// instead of casting: unique fits and nil conclude while
	// ambiguous, close, and rejected shapes report. Anything else
	// keeps the cast path below.
	canonical_goal, canonical_error := semantic.type_identity(state.artifact, goal)
	if canonical_error == .None {
		goal_info, goal_info_error := semantic.type_info(state.artifact, canonical_goal)
		if goal_info_error == .None && goal_info.kind == .Union {
			callee_text := call_text
			if callee_node, callee_ok := check_at(nodes, kids[0]); callee_ok {
				if text, text_ok := check_node_text(state, callee_node); text_ok {
					callee_text = text
				}
			}
			union_spelling := callee_text
			if union_name, union_ok := semantic.render_deref_type(state.artifact, goal, state.description, scratch); union_ok {
				union_spelling = union_name
			}
			union_result, union_found, union_handled, union_error := semantic.check_union_convert(state.artifact, goal, union_spelling, value.operand, spelling, target_node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, union_found, union_error) {
				return {ok = false}
			}
			if union_handled {
				if named || check_error_reported(state, union_found) {
					return Check_Value{spelling = call_text, poisoned = true, ok = true}
				}
				return Check_Value{operand = union_result, spelling = call_text, folded = check_folded(state, union_result.constant), ok = true}
			}
		}
	}
	if value.is_nil {
		result, found, cast_error := semantic.check_cast_nil(state.artifact, goal, target_node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, cast_error) {
			return {ok = false}
		}
		if named || check_error_reported(state, found) {
			return Check_Value{spelling = call_text, poisoned = true, ok = true}
		}
		return Check_Value{operand = result, spelling = call_text, ok = true}
	}
	result, found, cast_error := semantic.check_cast(state.artifact, goal, value.operand, spelling, target_node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !check_reported(state, found, cast_error) {
		return {ok = false}
	}
	if named || check_error_reported(state, found) {
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	return Check_Value{operand = result, spelling = call_text, folded = check_folded(state, result.constant), ok = true}
}

// Checks one `typeid_of(T)` call: arities other than one report at
// the call-end point, the argument evaluates, and type answers
// conclude cleanly with the typeid type while every other argument
// reports the expected-type shape at the argument span. Failed
// arguments propagate their poison; tool failures stop the call
// silently.
@(private="package")
check_typeid_of_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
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
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	if argument_count != 1 {
		// The reference points arities at the closing parenthesis
		// byte, not the exclusive call end.
		if node.span.end == 0 {
			return {ok = false}
		}
		point := source.Span{node.span.file, node.span.end - 1, node.span.end - 1}
		arity_found, arity_error := semantic.check_typeid_of_arity(argument_count, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, arity_found, arity_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	target_node, target_ok := check_at(nodes, arguments[0])
	if !target_ok {
		return {ok = false}
	}
	value := check_eval(state, arguments[0], scratch)
	if state.error != .None {
		return {ok = false}
	}
	if value.deferred {
		return {deferred = true, ok = true}
	}
	if !value.ok || value.poisoned {
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	if !value.is_type {
		expected_found, expected_error := semantic.check_typeid_of_expected(target_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, expected_found, expected_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	typeid_type, typeid_error := semantic.artifact_type(state.artifact, .Typeid)
	if typeid_error != .None || typeid_type == 0 {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	return Check_Value{operand = {type = typeid_type}, spelling = call_text, ok = true}
}

// Checks one `type_of(x)` call: arities other than one report at
// the closing parenthesis point, a lone named argument reports at
// the whole call, and each argument that mixes named and
// positional form reports at its own span, all before evaluation.
// Type operands report the not-an-expression shape, untyped
// operands (including runes and nil) the undetermined shape, both
// at the operand span. Shadowing declarations win through the
// ordinary lookup miss the caller already confirmed. Failed
// operands propagate their poison; missing primitive tables keep
// the unchecked path, and tool failures stop the call silently.
// Clean answers carry the operand's type as a type, so value
// positions take the ordinary type-use shapes.
@(private="package")
check_type_of_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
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
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	names: [GENERIC_CALL_ARGS]string
	for i in 0..<argument_count {
		target: syntax.Node_ID
		if !generic_read_argument(state, nodes, arguments[i], &names[i], &target) {
			return {ok = false}
		}
	}
	named_count := 0
	for i in 0..<argument_count {
		if len(names[i]) != 0 {
			named_count += 1
		}
	}
	// Mixed named and positional arguments report at each mixing
	// argument without evaluating anything, preempting arity.
	if named_count > 0 && named_count < argument_count {
		seen_named := false
		seen_positional := false
		for i in 0..<argument_count {
			arg_node, arg_ok := check_at(nodes, arguments[i])
			if !arg_ok {
				return {ok = false}
			}
			if len(names[i]) != 0 {
				if seen_positional {
					mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
					if !check_reported(state, mix_found, mix_error) {
						return {ok = false}
					}
				}
				seen_named = true
				continue
			}
			if seen_named {
				mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, mix_found, mix_error) {
					return {ok = false}
				}
			}
			seen_positional = true
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	// A lone named argument reports at the whole call without
	// evaluating.
	if named_count == argument_count && argument_count == 1 {
		field_found, field_error := semantic.check_builtin_field_call(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, field_found, field_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	if argument_count != 1 {
		// The reference points arities at the closing parenthesis
		// byte, not the exclusive call end.
		if node.span.end == 0 {
			return {ok = false}
		}
		point := source.Span{node.span.file, node.span.end - 1, node.span.end - 1}
		arity_found, arity_error := semantic.check_type_query_arity("type_of", argument_count, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, arity_found, arity_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	target_node, target_ok := check_at(nodes, arguments[0])
	if !target_ok {
		return {ok = false}
	}
	value := check_eval(state, arguments[0], scratch)
	if state.error != .None {
		return {ok = false}
	}
	if value.deferred {
		return {deferred = true, ok = true}
	}
	if !value.ok || value.poisoned {
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	// Downstream type-use shapes spell the resolved type, not the
	// call, so answers carry the rendered operand type.
	answer_spelling, answer_ok := semantic.render_member_type(state.artifact, value.operand.type, state.description, scratch)
	if !answer_ok {
		answer_spelling = call_text
	}
	if value.is_type {
		type_spelling, type_ok := check_node_text(state, target_node)
		if !type_ok {
			return {ok = false}
		}
		type_found, type_error := semantic.check_type_of_not_expression(type_spelling, target_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, type_found, type_error) {
			return {ok = false}
		}
		// The operand type still answers: value positions take
		// the ordinary type-use shapes.
		return Check_Value{operand = {type = value.operand.type}, spelling = answer_spelling, is_type = true, ok = true}
	}
	domain := ""
	if value.operand.boolean_result {
		domain = "untyped bool"
	} else if value.rune_literal {
		domain = "untyped rune"
	} else if value.is_nil {
		domain = "untyped nil"
	} else if value.operand.constant != 0 {
		info, info_error := semantic.constant_info(state.artifact, value.operand.constant)
		if info_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		if info.type == 0 {
			switch info.kind {
			case .Integer:
				domain = "untyped integer"
			case .Rational, .Float_Bits:
				domain = "untyped float"
			case .Boolean:
				domain = "untyped bool"
			case .String:
				domain = "untyped string"
			case .Empty, .Array, .Nil:
				domain = "untyped nil"
			}
		}
	}
	if len(domain) != 0 {
		undetermined_found, undetermined_error := semantic.check_type_of_undetermined(domain, target_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, undetermined_found, undetermined_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	return Check_Value{operand = {type = value.operand.type}, spelling = answer_spelling, is_type = true, ok = true}
}

// Checks one `min`, `max`, or `clamp` call: arities other than the
// required count point at the closing parenthesis byte, except the
// single-argument `min` and `max` shape reporting at the whole
// call, and each argument that mixes named and positional form
// reports at its own span, all before evaluation. `clamp` takes
// exactly three values; `min` and `max` take two or more.
// Evaluation stops at the first failed argument; the ordered,
// mismatch, conversion, and fold shapes check through the shared
// semantic entry, which sees failed operands as invalid and the
// original count for arity. Any failure poisons; clean answers
// carry the call spelling.
@(private="package")
check_min_max_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, name: string, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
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
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	names: [GENERIC_CALL_ARGS]string
	for i in 0..<argument_count {
		target: syntax.Node_ID
		if !generic_read_argument(state, nodes, arguments[i], &names[i], &target) {
			return {ok = false}
		}
	}
	named_count := 0
	for i in 0..<argument_count {
		if len(names[i]) != 0 {
			named_count += 1
		}
	}
	// Mixed named and positional arguments report at each mixing
	// argument without evaluating anything, preempting arity.
	if named_count > 0 && named_count < argument_count {
		seen_named := false
		seen_positional := false
		for i in 0..<argument_count {
			arg_node, arg_ok := check_at(nodes, arguments[i])
			if !arg_ok {
				return {ok = false}
			}
			if len(names[i]) != 0 {
				if seen_positional {
					mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
					if !check_reported(state, mix_found, mix_error) {
						return {ok = false}
					}
				}
				seen_named = true
				continue
			}
			if seen_named {
				mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, mix_found, mix_error) {
					return {ok = false}
				}
			}
			seen_positional = true
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	// Named-only calls report at the whole call without evaluating.
	if named_count == argument_count && argument_count > 0 {
		field_found, field_error := semantic.check_builtin_field_call(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, field_found, field_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	// `clamp` counts before evaluation; `min` and `max` count
	// through the semantic entry after orderedness.
	if name == "clamp" && argument_count != 3 {
		if node.span.end == 0 {
			return {ok = false}
		}
		point := source.Span{node.span.file, node.span.end - 1, node.span.end - 1}
		arity_found, arity_error := semantic.check_math_builtin_arity(name, 3, argument_count, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, arity_found, arity_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	operands: [GENERIC_CALL_ARGS]semantic.Operand
	arg_spans: [GENERIC_CALL_ARGS]source.Span
	arg_spellings: [GENERIC_CALL_ARGS]string
	invalid: [GENERIC_CALL_ARGS]bool
	saw_invalid := false
	for i in 0..<argument_count {
		target_node, target_ok := check_at(nodes, arguments[i])
		if !target_ok {
			return {ok = false}
		}
		value := check_eval(state, arguments[i], scratch)
		if state.error != .None {
			return {ok = false}
		}
		if value.deferred {
			return {deferred = true, ok = true}
		}
		arg_spans[i] = target_node.span
		spelling, spelling_ok := check_node_text(state, target_node)
		if !spelling_ok {
			return {ok = false}
		}
		arg_spellings[i] = spelling
		if !value.ok || value.poisoned {
			saw_invalid = true
			for j in i..<argument_count {
				invalid[j] = true
			}
			break
		}
		operands[i] = value.operand
	}
	// The reference points arities at the closing parenthesis
	// byte, not the exclusive call end.
	if node.span.end == 0 {
		return {ok = false}
	}
	point := source.Span{node.span.file, node.span.end - 1, node.span.end - 1}
	answer, found, call_error := semantic.check_min_max_call(state.artifact, name, name == "max", operands[:argument_count], invalid[:argument_count], arg_spans[:argument_count], arg_spellings[:argument_count], node.span, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], state.description, scratch)
	if !check_reported(state, found, call_error) {
		return {ok = false}
	}
	if found != 0 || saw_invalid {
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	return Check_Value{operand = answer, spelling = call_text, ok = true}
}

// Checks one `abs` call: arities other than one point at the
// closing parenthesis byte, a lone named argument reports at the
// whole call, and each argument that mixes named and positional
// form reports at its own span, all before evaluation. The fold
// and numeric shapes check through the shared semantic entry,
// which sees a failed operand as invalid. Any failure poisons;
// clean answers carry the call spelling.
@(private="package")
check_abs_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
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
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	names: [GENERIC_CALL_ARGS]string
	for i in 0..<argument_count {
		target: syntax.Node_ID
		if !generic_read_argument(state, nodes, arguments[i], &names[i], &target) {
			return {ok = false}
		}
	}
	named_count := 0
	for i in 0..<argument_count {
		if len(names[i]) != 0 {
			named_count += 1
		}
	}
	// Mixed named and positional arguments report at each mixing
	// argument without evaluating anything, preempting arity.
	if named_count > 0 && named_count < argument_count {
		seen_named := false
		seen_positional := false
		for i in 0..<argument_count {
			arg_node, arg_ok := check_at(nodes, arguments[i])
			if !arg_ok {
				return {ok = false}
			}
			if len(names[i]) != 0 {
				if seen_positional {
					mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
					if !check_reported(state, mix_found, mix_error) {
						return {ok = false}
					}
				}
				seen_named = true
				continue
			}
			if seen_named {
				mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, mix_found, mix_error) {
					return {ok = false}
				}
			}
			seen_positional = true
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	// A lone named argument reports at the whole call without
	// evaluating.
	if named_count == argument_count && argument_count == 1 {
		field_found, field_error := semantic.check_builtin_field_call(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, field_found, field_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	if argument_count != 1 {
		// The reference points arities at the closing parenthesis
		// byte, not the exclusive call end.
		if node.span.end == 0 {
			return {ok = false}
		}
		point := source.Span{node.span.file, node.span.end - 1, node.span.end - 1}
		arity_found, arity_error := semantic.check_math_builtin_arity("abs", 1, argument_count, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, arity_found, arity_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	value := check_eval(state, arguments[0], scratch)
	if state.error != .None {
		return {ok = false}
	}
	if value.deferred {
		return {deferred = true, ok = true}
	}
	answer, found, call_error := semantic.check_abs_call(state.artifact, value.operand, !value.ok || value.poisoned, node.span, call_text, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], state.description, scratch)
	if !check_reported(state, found, call_error) {
		return {ok = false}
	}
	if found != 0 || !value.ok || value.poisoned {
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	return Check_Value{operand = answer, spelling = call_text, ok = true}
}

// Checks one `size_of(T)` or `align_of(T)` call: the callee answers
// the target extent of a type or typed value as an untyped integer
// constant, with untyped literals defaulting to their implicit
// type (`rune` literals take `i32`). Arity and `field = value`
// shapes report before evaluation: arities other than one point
// at the closing parenthesis, a lone named argument reports at
// the whole call, and each argument that mixes named and
// positional form reports at its own span. Shadowing
// declarations win through the ordinary lookup miss the caller
// already confirmed. Failed arguments propagate their poison;
// layout failures and missing primitive tables keep the unchecked
// path, and tool failures stop the call silently. Clean answers
// carry the builtin name so bare uses report result-use.
@(private="package")
check_size_of_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, name: string, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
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
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	names: [GENERIC_CALL_ARGS]string
	for i in 0..<argument_count {
		target: syntax.Node_ID
		if !generic_read_argument(state, nodes, arguments[i], &names[i], &target) {
			return {ok = false}
		}
	}
	named_count := 0
	for i in 0..<argument_count {
		if len(names[i]) != 0 {
			named_count += 1
		}
	}
	// Mixed named and positional arguments report at each mixing
	// argument without evaluating anything, preempting arity.
	if named_count > 0 && named_count < argument_count {
		seen_named := false
		seen_positional := false
		for i in 0..<argument_count {
			arg_node, arg_ok := check_at(nodes, arguments[i])
			if !arg_ok {
				return {ok = false}
			}
			if len(names[i]) != 0 {
				if seen_positional {
					mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
					if !check_reported(state, mix_found, mix_error) {
						return {ok = false}
					}
				}
				seen_named = true
				continue
			}
			if seen_named {
				mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, mix_found, mix_error) {
					return {ok = false}
				}
			}
			seen_positional = true
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	// A lone named argument reports at the whole call without
	// evaluating.
	if named_count == argument_count && argument_count == 1 {
		field_found, field_error := semantic.check_builtin_field_call(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, field_found, field_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	if argument_count != 1 {
		// The reference points arities at the closing parenthesis
		// byte, not the exclusive call end.
		if node.span.end == 0 {
			return {ok = false}
		}
		point := source.Span{node.span.file, node.span.end - 1, node.span.end - 1}
		arity_found, arity_error := semantic.check_type_query_arity(name, argument_count, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, arity_found, arity_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = name}
	}
	target_node, target_ok := check_at(nodes, arguments[0])
	if !target_ok {
		return {ok = false}
	}
	value: Check_Value
	if target_node.kind == .Array_Type {
		resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, nodes, arguments[0], state.description, scratch, &state.matrix_dims)
		if resolve_error == .Artifact_Failure {state.error = .Artifact_Failure; return {ok = false}}
		if resolve_error == .None && resolved.pattern != 0 && resolved.spec == 0 {
			value = Check_Value{operand = {type = resolved.pattern}, spelling = resolved.spelling, is_type = true, ok = true}
		} else {
			value = check_eval(state, arguments[0], scratch)
		}
	} else {
		value = check_eval(state, arguments[0], scratch)
	}
	if state.error != .None {
		return {ok = false}
	}
	if value.deferred {
		return {deferred = true, ok = true}
	}
	if !value.ok || value.poisoned {
		return Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = name}
	}
	goal, goal_ok := check_size_of_goal(state, name, value, target_node.span, scratch)
	if !goal_ok {
		return {ok = false}
	}
	if goal == 0 {
		return Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = name}
	}
	prims, prims_ok := check_cast_prims(state.description)
	if !prims_ok {
		return {ok = false}
	}
	measured: u64
	if name == "align_of" {
		_, align, extent_error := semantic.type_extent(state.artifact, goal, prims, state.description)
		if extent_error != .None {
			return {ok = false}
		}
		measured = align
	} else {
		size, _, extent_error := semantic.type_extent(state.artifact, goal, prims, state.description)
		if extent_error != .None {
			return {ok = false}
		}
		measured = size
	}
	digits: [20]u8
	text, text_ok := check_proc_digits(measured, digits[:])
	if !text_ok {
		return {ok = false}
	}
	constant, constant_error := semantic.artifact_constant_integer(state.artifact, 0, text)
	if constant_error != .None || constant == 0 {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	return Check_Value{operand = {constant = constant}, spelling = call_text, folded = check_folded(state, constant), ok = true, query_builtin = name}
}

// Answers one `size_of`/`align_of` argument's extent goal: types
// answer directly, typed values answer their type, and untyped
// constants default to their implicit type with rune literals
// taking `i32`. Anything without a usable type (such as `nil`)
// reports the expected-type shape and answers zero. Evaluation
// failures stop the call silently; artifact failures latch on the
// state error.
@(private="package")
check_size_of_goal :: proc(state: ^Check_State, name: string, value: Check_Value, span: source.Span, scratch: mem.Allocator) -> (semantic.Type_ID, bool) {
	if value.is_type {
		return value.operand.type, true
	}
	if value.operand.type != 0 {
		return value.operand.type, true
	}
	if value.operand.constant == 0 {
		expected_found, expected_error := semantic.check_type_query_expected(name, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, expected_found, expected_error) {
			return 0, false
		}
		return 0, true
	}
	resolver := Resolver{artifact = state.artifact}
	goal := ""
	if value.rune_literal {
		goal = "i32"
	} else {
		info, info_error := semantic.constant_info(state.artifact, value.operand.constant)
		if info_error != .None {
			state.error = .Artifact_Failure
			return 0, false
		}
		switch info.kind {
		case .Integer:
			goal = "int"
		case .Rational, .Float_Bits:
			goal = "f64"
		case .Boolean:
			goal = "bool"
		case .String:
			goal = "string"
		case .Empty, .Array, .Nil:
			expected_found, expected_error := semantic.check_type_query_expected(name, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, expected_found, expected_error) {
				return 0, false
			}
			return 0, true
		}
	}
	if len(goal) == 0 {
		expected_found, expected_error := semantic.check_type_query_expected(name, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, expected_found, expected_error) {
			return 0, false
		}
		return 0, true
	}
	builtin, builtin_ok := resolve_builtin(&resolver, goal)
	if !builtin_ok || builtin == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	return builtin, true
}

// Maximum positional arguments each assertion builtin accepts:
// `condition, message, loc` for assert, `message, loc` for panic,
// and none for unreachable. Overflow renders the reference range
// (`1..=3`, `1..=2`) or the bare zero for unreachable, which omits
// the `arguments` word ordinary calls keep.
@(private="package", require_results)
assertion_max_args :: proc(name: string) -> int {
	switch name {
	case "assert", "ensure":
		return 3
	case "panic", "unimplemented":
		return 2
	}
	return 0
}

// Mints one hidden parameter scope with the named, typed
// parameters: entries at and past `defaults_from` record an empty
// default, so calls may omit them. Artifact failures latch on the
// state error.
@(private="package")
check_mint_assertion_params :: proc(state: ^Check_State, hidden: semantic.Scope_ID, names: []string, types: []semantic.Type_ID, defaults_from: int) -> (semantic.Scope_ID, bool) {
	params, params_error := semantic.artifact_scope(state.artifact, hidden, .Block)
	if params_error != .None || params == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	point := source.Span{}
	for i in 0..<len(names) {
		symbol, symbol_error := semantic.artifact_symbol(state.artifact, names[i], params, .Variable, types[i], false, point)
		if symbol_error != .None || symbol == 0 {
			state.error = .Artifact_Failure
			return 0, false
		}
		if i >= defaults_from {
			if default_error := semantic.artifact_param_default(state.artifact, symbol, 0, ""); default_error != .None {
				state.error = .Artifact_Failure
				return 0, false
			}
		}
	}
	return params, true
}

// Mints the hidden `assert`, `panic`, `unreachable`, `ensure`, and
// `unimplemented` procedure types on first use: void results with
// recorded defaults for the optional parameters, cached in the check
// state. `ensure` takes the assert parameters, `unimplemented` the
// panic ones. The boolean and
// string goals come from the semantic vocabulary; the location
// goal is a hidden empty struct whose spelling the call passes
// explicitly as `Source_Code_Location`, so only identical types
// (unreachable from file scope today) could ever fit. Scopes nest
// under the minting scope, so user lookup never sees them.
// Artifact failures latch on the state error.
@(private="package")
check_mint_assertion_procs :: proc(state: ^Check_State) -> bool {
	if state.assert_builtin != 0 && state.panic_builtin != 0 && state.unreachable_builtin != 0 && state.ensure_builtin != 0 && state.unimplemented_builtin != 0 {
		return true
	}
	boolean, boolean_error := semantic.artifact_type(state.artifact, .Boolean)
	if boolean_error != .None || boolean == 0 {
		state.error = .Artifact_Failure
		return false
	}
	string_type, string_error := semantic.artifact_type(state.artifact, .String)
	if string_error != .None || string_type == 0 {
		state.error = .Artifact_Failure
		return false
	}
	hidden, hidden_error := semantic.artifact_scope(state.artifact, state.scope, .Block)
	if hidden_error != .None || hidden == 0 {
		state.error = .Artifact_Failure
		return false
	}
	loc_members, loc_members_error := semantic.artifact_scope(state.artifact, hidden, .Block)
	if loc_members_error != .None || loc_members == 0 {
		state.error = .Artifact_Failure
		return false
	}
	location, location_error := semantic.artifact_struct(state.artifact, loc_members)
	if location_error != .None || location == 0 {
		state.error = .Artifact_Failure
		return false
	}
	results, results_error := semantic.artifact_scope(state.artifact, hidden, .Block)
	if results_error != .None || results == 0 {
		state.error = .Artifact_Failure
		return false
	}
	assert_names := [?]string{"condition", "message", "loc"}
	assert_types := [?]semantic.Type_ID{boolean, string_type, location}
	assert_params, assert_params_ok := check_mint_assertion_params(state, hidden, assert_names[:], assert_types[:], 1)
	if !assert_params_ok {
		return false
	}
	assert_proc, assert_error := semantic.artifact_proc(state.artifact, assert_params, results, "odin")
	if assert_error != .None || assert_proc == 0 {
		state.error = .Artifact_Failure
		return false
	}
	panic_names := [?]string{"message", "loc"}
	panic_types := [?]semantic.Type_ID{string_type, location}
	panic_params, panic_params_ok := check_mint_assertion_params(state, hidden, panic_names[:], panic_types[:], 1)
	if !panic_params_ok {
		return false
	}
	panic_proc, panic_error := semantic.artifact_proc(state.artifact, panic_params, results, "odin")
	if panic_error != .None || panic_proc == 0 {
		state.error = .Artifact_Failure
		return false
	}
	unreachable_params, unreachable_params_error := semantic.artifact_scope(state.artifact, hidden, .Block)
	if unreachable_params_error != .None || unreachable_params == 0 {
		state.error = .Artifact_Failure
		return false
	}
	unreachable_proc, unreachable_error := semantic.artifact_proc(state.artifact, unreachable_params, results, "odin")
	if unreachable_error != .None || unreachable_proc == 0 {
		state.error = .Artifact_Failure
		return false
	}
	ensure_names := [?]string{"condition", "message", "loc"}
	ensure_types := [?]semantic.Type_ID{boolean, string_type, location}
	ensure_params, ensure_params_ok := check_mint_assertion_params(state, hidden, ensure_names[:], ensure_types[:], 1)
	if !ensure_params_ok {
		return false
	}
	ensure_proc, ensure_error := semantic.artifact_proc(state.artifact, ensure_params, results, "odin")
	if ensure_error != .None || ensure_proc == 0 {
		state.error = .Artifact_Failure
		return false
	}
	unimplemented_names := [?]string{"message", "loc"}
	unimplemented_types := [?]semantic.Type_ID{string_type, location}
	unimplemented_params, unimplemented_params_ok := check_mint_assertion_params(state, hidden, unimplemented_names[:], unimplemented_types[:], 0)
	if !unimplemented_params_ok {
		return false
	}
	unimplemented_proc, unimplemented_error := semantic.artifact_proc(state.artifact, unimplemented_params, results, "odin")
	if unimplemented_error != .None || unimplemented_proc == 0 {
		state.error = .Artifact_Failure
		return false
	}
	state.assert_builtin = assert_proc
	state.panic_builtin = panic_proc
	state.unreachable_builtin = unreachable_proc
	state.ensure_builtin = ensure_proc
	state.unimplemented_builtin = unimplemented_proc
	return true
}

// Reports one assertion-builtin arity violation at the closing
// parenthesis point: the reference range for assert, panic, ensure
// (`1..=3`), and unimplemented (`0..=2`), the bare zero without the
// `arguments` word for unreachable.
@(private="package")
check_report_assertion_arity :: proc(state: ^Check_State, point: source.Span, name: string, got: int) -> bool {
	digits: [20]u8
	count, count_ok := check_proc_digits(u64(got), digits[:])
	if !count_ok {
		return false
	}
	if name == "unreachable" {
		head, head_ok := check_pool_compose(state, "Too many arguments for '", name, "', expected ")
		if !head_ok {
			return false
		}
		middle, middle_ok := check_pool_compose(state, head, "0", ", got ")
		if !middle_ok {
			return false
		}
		full, full_ok := check_pool_compose(state, middle, count, "")
		if !full_ok {
			return false
		}
		return check_report(state, point, "SEM015", full)
	}
	range_text := "1..=3"
	if name == "panic" {
		range_text = "1..=2"
	}
	if name == "unimplemented" {
		range_text = "0..=2"
	}
	head, head_ok := check_pool_compose(state, "Too many arguments for '", name, "', expected ")
	if !head_ok {
		return false
	}
	middle, middle_ok := check_pool_compose(state, head, range_text, " arguments, got ")
	if !middle_ok {
		return false
	}
	full, full_ok := check_pool_compose(state, middle, count, "")
	if !full_ok {
		return false
	}
	return check_report(state, point, "SEM015", full)
}

// Checks one `assert`, `panic`, `unreachable`, `ensure`, or
// `unimplemented` call against the reference builtin signatures:
// `assert`/`ensure` take `(condition, message, loc)` and
// `panic`/`unimplemented` take `(message, loc)` with defaults for
// everything past the first parameter, and no parameters for
// `unreachable`. `unimplemented` diverges like `panic`; `ensure`
// never diverges like `assert`. The caller
// already confirmed no shadowing declaration. A positional argument
// after a named one reports the mixture shape without evaluating
// anything; overflow reports the builtin range shape before
// arguments evaluate for their own findings, then concludes without
// conversions; `unreachable` with any arguments reports the
// result-use shape plus the bare-zero arity without evaluating
// either. Everything else evaluates through the shared argument
// expansion and checks through `check_call` against the minted
// procedure type with the `Source_Code_Location` goal spelling, so
// missing, unknown, duplicate, and conversion findings match the
// ordinary call shapes. Void answers carry the callee type for the
// value-use path; clean `panic` and `unreachable` calls also mark
// divergence for statement position.
@(private="package")
check_assertion_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, name: string, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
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
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	max_args := assertion_max_args(name)
	seen_named := false
	positionals := 0
	for i in 0..<argument_count {
		arg_name := ""
		target: syntax.Node_ID
		if !generic_read_argument(state, nodes, arguments[i], &arg_name, &target) {
			return {ok = false}
		}
		if len(arg_name) != 0 {
			seen_named = true
			continue
		}
		if seen_named {
			arg_node, arg_ok := check_at(nodes, arguments[i])
			if !arg_ok {
				return {ok = false}
			}
			if !check_report(state, arg_node.span, "SEM015", "Non-named parameter is not allowed to follow named parameter i.e. 'field = value' in a procedure call") {
				return {ok = false}
			}
			return Check_Value{spelling = call_text, poisoned = true, ok = true}
		}
		positionals += 1
	}
	if name == "unreachable" && argument_count > 0 {
		required, required_ok := check_pool_compose(state, "'", name, "' requires that its results must be handled")
		if !required_ok {
			return {ok = false}
		}
		if !check_report(state, node.span, ATTR_SEM, required) {
			return {ok = false}
		}
		if node.span.end == 0 {
			return {ok = false}
		}
		point := source.Span{node.span.file, node.span.end - 1, node.span.end - 1}
		if !check_report_assertion_arity(state, point, name, argument_count) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	if positionals > max_args {
		// Overflow shapes evaluate arguments for their own
		// findings after reporting, then conclude without
		// conversions; the span covers the whole call like
		// ordinary calls. (`unreachable` with arguments exits
		// through the result-use path above, which keeps its
		// own closing-paren arity span.)
		if !check_report_assertion_arity(state, node.span, name, positionals) {
			return {ok = false}
		}
		expanded, args_outcome := check_expand_call_args(state, nodes, arguments[:argument_count], 0, scratch)
		defer if expanded != nil {
			delete(expanded, state.allocator)
		}
		switch args_outcome {
		case .Deferred:
			return {deferred = true, ok = true}
		case .Skipped, .Missing_Context:
			return {ok = false}
		case .Ready:
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	expanded, args_outcome := check_expand_call_args(state, nodes, arguments[:argument_count], 0, scratch)
	defer if expanded != nil {
		delete(expanded, state.allocator)
	}
	switch args_outcome {
	case .Deferred:
		return {deferred = true, ok = true}
	case .Skipped, .Missing_Context:
		return {ok = false}
	case .Ready:
	}
	// Multi-result arguments fan out during expansion, so a call
	// that fits syntactically can still overflow once expanded;
	// like syntactic overflow it reports the range shape without
	// conversions. (`unreachable` with arguments already exited
	// through the result-use path, which counts syntactically.)
	if name != "unreachable" {
		fanned := 0
		for arg in expanded {
			if arg.name == "" {
				fanned += 1
			}
		}
		if fanned > max_args {
			if !check_report_assertion_arity(state, node.span, name, fanned) {
				return {ok = false}
			}
			return Check_Value{spelling = call_text, poisoned = true, ok = true}
		}
	}
	if !check_mint_assertion_procs(state) {
		return {ok = false}
	}
	proc_type: semantic.Type_ID
	spellings: []string
	switch name {
	case "assert", "ensure":
		if name == "assert" {
			proc_type = state.assert_builtin
		} else {
			proc_type = state.ensure_builtin
		}
		spellings = []string{"", "", "Source_Code_Location"}
	case "panic", "unimplemented":
		if name == "panic" {
			proc_type = state.panic_builtin
		} else {
			proc_type = state.unimplemented_builtin
		}
		spellings = []string{"", "Source_Code_Location"}
	case:
		proc_type = state.unreachable_builtin
		spellings = {}
	}
	_, answer_diagnostics, answer_error := semantic.check_call(state.artifact, proc_type, name, expanded, node.span, spellings, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if answer_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	failed := answer_error != .None || check_error_reported(state, answer_diagnostics)
	if !check_drain(state, answer_diagnostics) {
		return {ok = false}
	}
	if failed {
		return Check_Value{spelling = call_text, poisoned = true, ok = true, call_proc = proc_type}
	}
	diverging := name == "panic" || name == "unreachable" || name == "unimplemented"
	return Check_Value{spelling = call_text, ok = true, call_proc = proc_type, diverging = diverging}
}

// One `offset_of` or `offset_of_by_string` type-argument outcome:
// resolved carries the struct-side type, reported means a finding
// already drained, silent keeps the unchecked path, and deferred
// retries the call.
Offset_Type_Arg :: enum {
	Resolved,
	Reported,
	Silent,
	Deferred,
}

// Strips parenthesized wrappers around one `offset_of` argument,
// answering the innermost node. Anything unexpected stops at the
// current node so callers stay silent instead of looping.
@(private="package")
offset_strip_parens :: proc(state: ^Check_State, id: syntax.Node_ID) -> syntax.Node_ID {
	current := id
	for _ in 0..=16 {
		node, node_ok := check_at(state.active, current)
		if !node_ok || node.kind != .Parenthesized_Expression {
			return current
		}
		kids: [4]syntax.Node_ID
		count := check_children(state.active, current, kids[:])
		inner: syntax.Node_ID
		for i in 0..<count {
			part, part_ok := check_at(state.active, kids[i])
			if part_ok && part.kind != .Operator {
				if inner != 0 {
					return current
				}
				inner = kids[i]
			}
		}
		if inner == 0 {
			return current
		}
		current = inner
	}
	return current
}

// Whether one `offset_of` type-argument node is a composite type
// constructor rather than a value: pointers, slices, arrays,
// maps, distinct bindings, aggregates, procedures, and their
// helpers resolve directly instead of evaluating.
@(private="package", require_results)
is_offset_type_constructor :: proc(kind: syntax.Kind) -> bool {
	#partial switch kind {
	case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Array_Type, .Dynamic_Array_Type, .Fixed_Dynamic_Array_Type, .Map_Type, .Distinct_Type, .Struct_Type, .Union_Type, .Enum_Type, .Procedure_Type, .Matrix_Type, .Bit_Set_Type, .Bit_Field_Type, .Helper_Type:
		return true
	}
	return false
}

// Classifies one `offset_of` type argument: types answer directly
// while values report the reference shapes. Parenthesized
// non-types report the expected shape at the outer span with the
// value rule at the stripped span; void and multi-result calls
// gate at the stripped span. Unresolvable and poisoned values
// report through the ordinary paths; polymorphic placeholders keep
// the unchecked path.
@(private="package")
check_offset_type_arg :: proc(state: ^Check_State, arg: syntax.Node_ID, scratch: mem.Allocator) -> (semantic.Type_ID, Offset_Type_Arg, bool) {
	arg_node, arg_ok := check_at(state.active, arg)
	if !arg_ok {
		return 0, .Silent, false
	}
	stripped := offset_strip_parens(state, arg)
	stripped_node, stripped_ok := check_at(state.active, stripped)
	if !stripped_ok {
		return 0, .Silent, false
	}
	// Composite type constructors resolve directly: evaluating
	// them would reify the poisoned type-as-value shape instead.
	// Anything unresolvable falls through to evaluation, so
	// undeclared names still report through the use entry.
	if is_offset_type_constructor(stripped_node.kind) {
		resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, state.active, stripped, state.description, scratch, &state.matrix_dims)
		if resolve_error == .Artifact_Failure {
			state.error = .Artifact_Failure
			return 0, .Silent, false
		}
		if resolve_error == .None && resolved.spec == 0 && resolved.pattern != 0 {
			return resolved.pattern, .Resolved, true
		}
	}
	value := check_eval(state, arg, scratch)
	if state.error != .None {
		return 0, .Silent, false
	}
	if value.deferred {
		return 0, .Deferred, true
	}
	// Parenthesized non-types report the expected shape at the
	// outer span before any gate or value rule runs. Gates then
	// quote the stripped spelling, matching the bare-call shape.
	outer_paren := stripped != arg
	if outer_paren && !value.is_type {
		expected_found, expected_error := semantic.check_offset_expected_type(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, expected_found, expected_error) {
			return 0, .Silent, false
		}
		if value.ok && value.call_proc != 0 {
			inner_text, inner_ok := check_node_text(state, stripped_node)
			if !inner_ok {
				return 0, .Silent, false
			}
			value.spelling = inner_text
		}
	}
	if value.ok && value.call_proc != 0 && !value.gated {
		if !check_gate_call_value(state, &value, stripped_node.span) {
			return 0, .Silent, false
		}
	}
	if !value.ok || value.poisoned || value.gated {
		return 0, .Reported, true
	}
	if value.is_type {
		return value.operand.type, .Resolved, true
	}
	// Identifiers (including named constants) and nil report
	// used-as-type; every other value reports is-not-a-type.
	spelling, spelling_ok := check_node_text(state, stripped_node)
	if !spelling_ok {
		return 0, .Silent, false
	}
	if value.is_nil || stripped_node.kind == .Identifier_Expression {
		used_found, used_error := semantic.check_offset_used_as_type(spelling, stripped_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, used_found, used_error) {
			return 0, .Silent, false
		}
		return 0, .Reported, true
	}
	if value.operand.constant != 0 {
		info, info_error := semantic.constant_info(state.artifact, value.operand.constant)
		if info_error != .None {
			state.error = .Artifact_Failure
			return 0, .Silent, false
		}
		if info.kind == .Boolean || info.kind == .Empty {
			used_found, used_error := semantic.check_offset_used_as_type(spelling, stripped_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, used_found, used_error) {
				return 0, .Silent, false
			}
			return 0, .Reported, true
		}
	}
	typed_found, typed_error := semantic.check_offset_not_type(spelling, stripped_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !check_reported(state, typed_found, typed_error) {
		return 0, .Silent, false
	}
	return 0, .Reported, true
}

// Reports one `offset_of` field lookup miss or pointer crossing:
// single-pointer remainders with a resolving field report the
// embedded shape, anything else the missing shape with struct
// suggestions. Selections strip one pointer silently while type
// arguments never do. Type rendering failures stop the call
// silently; artifact failures latch on the state error.
@(private="package")
check_offset_lookup :: proc(state: ^Check_State, type: semantic.Type_ID, field: string, span: source.Span, deref: bool, scratch: mem.Allocator) -> (offset: u64, found: bool, ok: bool) {
	canonical, canonical_error := semantic.type_identity(state.artifact, type)
	if canonical_error != .None || canonical == 0 {
		return 0, false, false
	}
	probe := canonical
	if probe_info, probe_error := semantic.type_info(state.artifact, probe); probe_error != .None {
		return 0, false, false
	} else if probe_info.kind == .Pointer && deref {
		if pointed, pointed_error := semantic.type_identity(state.artifact, probe_info.elem_a); pointed_error != .None || pointed == 0 {
			return 0, false, false
		} else {
			probe = pointed
		}
	}
	if probe_info, probe_error := semantic.type_info(state.artifact, probe); probe_error != .None {
		return 0, false, false
	} else if probe_info.kind == .Pointer {
		pointed, pointed_error := semantic.type_identity(state.artifact, probe_info.elem_a)
		if pointed_error != .None || pointed == 0 {
			return 0, false, false
		}
		prims, prims_ok := check_cast_prims(state.description)
		if !prims_ok {
			return 0, false, false
		}
		location, location_error := semantic.struct_field_location(state.artifact, pointed, field, prims, state.description)
		if location_error != .None {
			return 0, false, false
		}
		spelling, spelling_ok := semantic.render_member_type(state.artifact, probe, state.description, scratch)
		if !spelling_ok || len(spelling) == 0 {
			return 0, false, false
		}
		if location.found {
			embedded_found, embedded_error := semantic.check_offset_embedded(field, spelling, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, embedded_found, embedded_error) {
				return 0, false, false
			}
			return 0, false, true
		}
		missing_found, missing_error := semantic.check_offset_field_missing(spelling, field, span, state.artifact, 0, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, missing_found, missing_error) {
			return 0, false, false
		}
		return 0, false, true
	}
	prims, prims_ok := check_cast_prims(state.description)
	if !prims_ok {
		return 0, false, false
	}
	location, location_error := semantic.struct_field_location(state.artifact, probe, field, prims, state.description)
	if location_error != .None {
		return 0, false, false
	}
	spelling, spelling_ok := semantic.render_member_type(state.artifact, canonical, state.description, scratch)
	if !spelling_ok || len(spelling) == 0 {
		return 0, false, false
	}
	if location.found && location.embedded {
		embedded_found, embedded_error := semantic.check_offset_embedded(field, spelling, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, embedded_found, embedded_error) {
			return 0, false, false
		}
		return 0, false, true
	}
	if location.found {
		return location.offset, true, true
	}
	suggest: semantic.Type_ID
	if probe_info, probe_error := semantic.type_info(state.artifact, probe); probe_error == .None && probe_info.kind == .Struct {
		suggest = probe
	}
	missing_found, missing_error := semantic.check_offset_field_missing(spelling, field, span, state.artifact, suggest, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !check_reported(state, missing_found, missing_error) {
		return 0, false, false
	}
	return 0, false, true
}

// Checks one `offset_of(S, x)` or `offset_of_by_string(S, "x")`
// call: arities other than two report (the closing parenthesis
// point for `offset_of_by_string`, the reference spans for
// `offset_of`), lone named arguments report at the whole call,
// and each mixing argument reports without evaluating. Clean
// calls evaluate the type argument with void and multi-result
// calls gated, then locate the field: single-pointer crossings
// report embedded while anything unresolvable reports missing.
// Clean answers carry the builtin name so bare uses report
// result-use, while value positions take the typed `uintptr`
// constant.
@(private="package")
check_offset_of_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, name: string, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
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
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	names: [GENERIC_CALL_ARGS]string
	for i in 0..<argument_count {
		target: syntax.Node_ID
		if !generic_read_argument(state, nodes, arguments[i], &names[i], &target) {
			return {ok = false}
		}
	}
	named_count := 0
	for i in 0..<argument_count {
		if len(names[i]) != 0 {
			named_count += 1
		}
	}
	if named_count > 0 && named_count < argument_count {
		seen_named := false
		seen_positional := false
		for i in 0..<argument_count {
			arg_node, arg_ok := check_at(nodes, arguments[i])
			if !arg_ok {
				return {ok = false}
			}
			if len(names[i]) != 0 {
				if seen_positional {
					mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
					if !check_reported(state, mix_found, mix_error) {
						return {ok = false}
					}
				}
				seen_named = true
				continue
			}
			if seen_named {
				mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, mix_found, mix_error) {
					return {ok = false}
				}
			}
			seen_positional = true
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	if named_count == argument_count && argument_count == 1 {
		field_found, field_error := semantic.check_builtin_field_call(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, field_found, field_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	if name == "offset_of_by_string" {
		if argument_count != 2 {
			if node.span.end == 0 {
				return {ok = false}
			}
			point := source.Span{node.span.file, node.span.end - 1, node.span.end - 1}
			arity_found, arity_error := semantic.check_offset_by_string_arity(argument_count, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, arity_found, arity_error) {
				return {ok = false}
			}
			return Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = name}
		}
	} else if argument_count != 1 && argument_count != 2 {
		if argument_count == 0 {
			if node.span.end == 0 {
				return {ok = false}
			}
			point := source.Span{node.span.file, node.span.end - 1, node.span.end - 1}
			arity_found, arity_error := semantic.check_offset_of_arity(0, point, {}, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, arity_found, arity_error) {
				return {ok = false}
			}
		} else {
			first_node, first_ok := check_at(nodes, arguments[0])
			if !first_ok {
				return {ok = false}
			}
			arity_found, arity_error := semantic.check_offset_of_arity(argument_count, first_node.span, first_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, arity_found, arity_error) {
				return {ok = false}
			}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = name}
	}
	if name == "offset_of" && argument_count == 1 {
		return check_offset_selector(state, node, call_text, arguments[0], scratch)
	}
	return check_offset_two_arg(state, call_text, name, arguments[0], arguments[1], scratch)
}

// Checks one single-argument `offset_of(value.field)` call: the
// argument must select a single field, the base must be a value
// (gated for void and multi-result calls), and one pointer
// crossing reports embedded while anything unresolvable reports
// missing. Clean answers carry the builtin name so bare uses
// report result-use, while value positions take the typed
// `uintptr` constant.
@(private="package")
check_offset_selector :: proc(state: ^Check_State, node: syntax.Node, call_text: string, arg: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	query := Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = "offset_of"}
	arg_node, arg_ok := check_at(state.active, arg)
	if !arg_ok {
		return {ok = false}
	}
	raw_text, raw_ok := check_node_text(state, arg_node)
	if !raw_ok {
		return {ok = false}
	}
	stripped := offset_strip_parens(state, arg)
	stripped_node, stripped_ok := check_at(state.active, stripped)
	if !stripped_ok || stripped_node.kind != .Selector_Expression {
		inner_text, inner_ok := check_node_text(state, stripped_node)
		if !stripped_ok || !inner_ok {
			return {ok = false}
		}
		invalid_found, invalid_error := semantic.check_offset_invalid_expression(inner_text, arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, invalid_found, invalid_error) {
			return {ok = false}
		}
		return query
	}
	kids: [3]syntax.Node_ID
	if check_children(state.active, stripped, kids[:]) != 3 {
		return {ok = false}
	}
	field_node, field_at_ok := check_at(state.active, kids[2])
	if !field_at_ok || field_node.kind != .Name {
		return {ok = false}
	}
	field, field_ok := check_node_text(state, field_node)
	if !field_ok || len(field) == 0 {
		return {ok = false}
	}
	base := offset_strip_parens(state, kids[0])
	base_node, base_ok := check_at(state.active, base)
	if !base_ok {
		return {ok = false}
	}
	if base_node.kind == .Selector_Expression {
		chained_found, chained_error := semantic.check_offset_chained(raw_text, arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, chained_found, chained_error) {
			return {ok = false}
		}
		return query
	}
	value := check_eval(state, kids[0], scratch)
	if state.error != .None {
		return {ok = false}
	}
	if value.deferred {
		return {deferred = true, ok = true}
	}
	if base != kids[0] && value.ok && value.call_proc != 0 {
		inner_text, inner_ok := check_node_text(state, base_node)
		if !inner_ok {
			return {ok = false}
		}
		value.spelling = inner_text
	}
	if value.ok && value.call_proc != 0 && !value.gated {
		if !check_gate_call_value(state, &value, base_node.span) {
			return {ok = false}
		}
	}
	if !value.ok || value.poisoned || value.gated {
		return query
	}
	if value.is_type {
		base_text, base_text_ok := check_node_text(state, base_node)
		if !base_text_ok {
			return {ok = false}
		}
		typed_found, typed_error := semantic.check_offset_not_expression(base_text, base_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, typed_found, typed_error) {
			return {ok = false}
		}
		return query
	}
	if value.is_nil {
		missing_found, missing_error := semantic.check_offset_field_missing("untyped nil", field, arg_node.span, state.artifact, 0, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, missing_found, missing_error) {
			return {ok = false}
		}
		return query
	}
	if value.operand.type == 0 {
		return query
	}
	offset, located, lookup_ok := check_offset_lookup(state, value.operand.type, field, arg_node.span, true, scratch)
	if !lookup_ok {
		return {ok = false}
	}
	if !located {
		return query
	}
	return check_offset_answer(state, call_text, "offset_of", offset, scratch)
}

// Checks one two-argument `offset_of(T, x)` or
// `offset_of_by_string(T, "x")` call: the first argument must be a
// type while the second names the field (an identifier for
// `offset_of`, a constant string for `offset_of_by_string`).
// Pointer crossings report embedded and anything unresolvable
// reports missing. Clean answers carry the builtin name so bare
// uses report result-use, while value positions take the typed
// `uintptr` constant.
@(private="package")
check_offset_two_arg :: proc(state: ^Check_State, call_text, name: string, first, second: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	query := Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = name}
	goal, goal_status, goal_ok := check_offset_type_arg(state, first, scratch)
	if !goal_ok {
		return {ok = false}
	}
	if goal_status == .Deferred {
		return {deferred = true, ok = true}
	}
	if goal_status != .Resolved {
		return query
	}
	field := ""
	if name == "offset_of_by_string" {
		second_node, second_ok := check_at(state.active, second)
		if !second_ok {
			return {ok = false}
		}
		stripped := offset_strip_parens(state, second)
		stripped_node, stripped_ok := check_at(state.active, stripped)
		if !stripped_ok {
			return {ok = false}
		}
		value := check_eval(state, second, scratch)
		if state.error != .None {
			return {ok = false}
		}
		if value.deferred {
			return {deferred = true, ok = true}
		}
		if stripped != second && value.ok && value.call_proc != 0 {
			inner_text, inner_ok := check_node_text(state, stripped_node)
			if !inner_ok {
				return {ok = false}
			}
			value.spelling = inner_text
		}
		if value.ok && value.call_proc != 0 && !value.gated {
			if !check_gate_call_value(state, &value, stripped_node.span) {
				return {ok = false}
			}
		}
		if !value.ok || value.poisoned || value.gated {
			return query
		}
		if value.operand.constant == 0 {
			string_found, string_error := semantic.check_offset_expected_string(second_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, string_found, string_error) {
				return {ok = false}
			}
			return query
		}
		info, info_error := semantic.constant_info(state.artifact, value.operand.constant)
		if info_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		text, text_error := semantic.constant_text(state.artifact, value.operand.constant)
		if info.kind != .String || text_error != .None || len(text) == 0 {
			string_found, string_error := semantic.check_offset_expected_string(second_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, string_found, string_error) {
				return {ok = false}
			}
			return query
		}
		field = text
	} else {
		second_node, second_ok := check_at(state.active, second)
		if !second_ok {
			return {ok = false}
		}
		stripped := offset_strip_parens(state, second)
		stripped_node, stripped_ok := check_at(state.active, stripped)
		if !stripped_ok || stripped_node.kind != .Identifier_Expression {
			identifier_found, identifier_error := semantic.check_offset_expected_identifier(second_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, identifier_found, identifier_error) {
				return {ok = false}
			}
			return query
		}
		name_text, name_ok := check_node_text(state, stripped_node)
		if !name_ok {
			return {ok = false}
		}
		field = name_text
	}
	first_node, first_ok := check_at(state.active, first)
	if !first_ok {
		return {ok = false}
	}
	offset, located, lookup_ok := check_offset_lookup(state, goal, field, first_node.span, false, scratch)
	if !lookup_ok {
		return {ok = false}
	}
	if !located {
		return query
	}
	return check_offset_answer(state, call_text, name, offset, scratch)
}

// Answers one resolved `offset_of` field with a typed `uintptr`
// constant. Type resolution and constant recording failures stop
// the call silently; artifact failures latch on the state error.
@(private="package")
check_offset_answer :: proc(state: ^Check_State, call_text, name: string, offset: u64, scratch: mem.Allocator) -> Check_Value {
	resolver := Resolver{artifact = state.artifact}
	uintptr_type, uintptr_ok := resolve_builtin(&resolver, "uintptr")
	if !uintptr_ok || uintptr_type == 0 {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	digits: [20]u8
	text, text_ok := check_proc_digits(offset, digits[:])
	if !text_ok {
		return {ok = false}
	}
	constant, constant_error := semantic.artifact_constant_integer(state.artifact, uintptr_type, text)
	if constant_error != .None || constant == 0 {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	return Check_Value{operand = {type = uintptr_type, constant = constant}, spelling = call_text, folded = check_folded(state, constant), ok = true, query_builtin = name}
}

// Mints the hidden `Type_Info` answer type on first use: an
// empty struct spelling `Type_Info` with a pointer to it, cached
// in the check state. Scopes nest under the minting scope, so
// user lookup never sees the name while diagnostics still
// render it. Artifact failures latch on the state error.
@(private="package")
check_mint_type_info :: proc(state: ^Check_State) -> (semantic.Type_ID, bool) {
	if state.type_info_ptr != 0 {
		return state.type_info_ptr, true
	}
	hidden, hidden_error := semantic.artifact_scope(state.artifact, state.scope, .Block)
	if hidden_error != .None || hidden == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	members, members_error := semantic.artifact_scope(state.artifact, hidden, .Block)
	if members_error != .None || members == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	info, info_error := semantic.artifact_struct(state.artifact, members)
	if info_error != .None || info == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	name, name_error := semantic.artifact_symbol(state.artifact, "Type_Info", hidden, .Type_Name, info, false, {})
	if name_error != .None || name == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	pointed, pointed_error := semantic.artifact_pointer(state.artifact, info)
	if pointed_error != .None || pointed == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	state.type_info_ptr = pointed
	return pointed, true
}

// Mints one hidden nominal struct spelling `name` with no fields
// for opaque `Context` field types, caching nothing: the caller
// keeps the answer in the minted `Context` shape. Scopes nest
// under the given hidden scope, so user lookup never sees the
// name while diagnostics still render it. Artifact failures latch
// on the state error.
@(private="package")
check_mint_context_field :: proc(state: ^Check_State, hidden: semantic.Scope_ID, name: string) -> (semantic.Type_ID, bool) {
	members, members_error := semantic.artifact_scope(state.artifact, hidden, .Block)
	if members_error != .None || members == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	made, made_error := semantic.artifact_struct(state.artifact, members)
	if made_error != .None || made == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	if _, name_error := semantic.artifact_symbol(state.artifact, name, hidden, .Type_Name, made, false, {}); name_error != .None {
		state.error = .Artifact_Failure
		return 0, false
	}
	return made, true
}

// Mints the hidden `Context` answer type on first use: the eight
// runtime fields over hidden nominals (with `user_index` as a
// plain integer), spelling `Context`, cached in the check state.
// Scopes nest under the minting scope, so user lookup never sees
// the name while diagnostics still render it. Artifact failures
// latch on the state error.
@(private="package")
check_mint_context :: proc(state: ^Check_State) -> (semantic.Type_ID, bool) {
	if state.context_type != 0 {
		return state.context_type, true
	}
	hidden, hidden_error := semantic.artifact_scope(state.artifact, state.scope, .Block)
	if hidden_error != .None || hidden == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	members, members_error := semantic.artifact_scope(state.artifact, hidden, .Block)
	if members_error != .None || members == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	int_type, int_error := semantic.artifact_integer(state.artifact, true, 0)
	if int_error != .None || int_type == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	allocator, allocator_ok := check_mint_context_field(state, hidden, "Allocator")
	if !allocator_ok {
		return 0, false
	}
	assertion_failure_proc, assertion_failure_proc_ok := check_mint_context_field(state, hidden, "Assertion_Failure_Proc")
	if !assertion_failure_proc_ok {
		return 0, false
	}
	logger, logger_ok := check_mint_context_field(state, hidden, "Logger")
	if !logger_ok {
		return 0, false
	}
	random_generator, random_generator_ok := check_mint_context_field(state, hidden, "Random_Generator")
	if !random_generator_ok {
		return 0, false
	}
	rawptr, rawptr_ok := check_mint_context_field(state, hidden, "rawptr")
	if !rawptr_ok {
		return 0, false
	}
	fields := [8]struct {
		name: string,
		type: semantic.Type_ID,
	}{
		{"allocator", allocator},
		{"temp_allocator", allocator},
		{"assertion_failure_proc", assertion_failure_proc},
		{"logger", logger},
		{"random_generator", random_generator},
		{"user_ptr", rawptr},
		{"user_index", int_type},
		{"_internal", rawptr},
	}
	for field in fields {
		if _, symbol_error := semantic.artifact_symbol(state.artifact, field.name, members, .Variable, field.type, false, {}); symbol_error != .None {
			state.error = .Artifact_Failure
			return 0, false
		}
	}
	made, made_error := semantic.artifact_struct(state.artifact, members)
	if made_error != .None || made == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	if _, name_error := semantic.artifact_symbol(state.artifact, "Context", hidden, .Type_Name, made, false, {}); name_error != .None {
		state.error = .Artifact_Failure
		return 0, false
	}
	state.context_type = made
	return made, true
}

// Checks one `type_info_of(T)` call: arities other than one
// report at the closing parenthesis point, a lone named argument
// reports the field-value shape at the whole call, and each
// mixing argument reports without evaluating. The single
// positional argument evaluates with void and multi-result calls
// gated at its span, then types and typeid values answer while
// anything else reports the expected shape. Clean answers carry
// the builtin name so bare uses report result-use, while value
// positions take the hidden `^Type_Info` goal.
@(private="package")
check_type_info_of_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	name := "type_info_of"
	nodes := state.active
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
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	names: [GENERIC_CALL_ARGS]string
	for i in 0..<argument_count {
		target: syntax.Node_ID
		if !generic_read_argument(state, nodes, arguments[i], &names[i], &target) {
			return {ok = false}
		}
	}
	named_count := 0
	for i in 0..<argument_count {
		if len(names[i]) != 0 {
			named_count += 1
		}
	}
	if named_count > 0 && named_count < argument_count {
		seen_named := false
		seen_positional := false
		for i in 0..<argument_count {
			arg_node, arg_ok := check_at(nodes, arguments[i])
			if !arg_ok {
				return {ok = false}
			}
			if len(names[i]) != 0 {
				if seen_positional {
					mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
					if !check_reported(state, mix_found, mix_error) {
						return {ok = false}
					}
				}
				seen_named = true
				continue
			}
			if seen_named {
				mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, mix_found, mix_error) {
					return {ok = false}
				}
			}
			seen_positional = true
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	if named_count == argument_count && argument_count == 1 {
		field_found, field_error := semantic.check_builtin_field_call(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, field_found, field_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	if argument_count != 1 {
		if node.span.end == 0 {
			return {ok = false}
		}
		point := source.Span{node.span.file, node.span.end - 1, node.span.end - 1}
		arity_found, arity_error := semantic.check_type_query_arity(name, argument_count, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, arity_found, arity_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = name}
	}
	target_node, target_ok := check_at(nodes, arguments[0])
	if !target_ok {
		return {ok = false}
	}
	value := check_eval(state, arguments[0], scratch)
	if state.error != .None {
		return {ok = false}
	}
	if value.deferred {
		return {deferred = true, ok = true}
	}
	if value.ok && value.call_proc != 0 && !value.gated {
		if !check_gate_call_value(state, &value, target_node.span) {
			return {ok = false}
		}
	}
	if !value.ok || value.poisoned || value.gated {
		return Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = name}
	}
	if !value.is_type {
		goal := value.operand.type
		identified := false
		if goal != 0 {
			canonical, canonical_error := semantic.type_identity(state.artifact, goal)
			if canonical_error != .None {
				return {ok = false}
			}
			if canonical != 0 {
				info, info_error := semantic.type_info(state.artifact, canonical)
				if info_error != .None {
					return {ok = false}
				}
				if info.kind == .Poly || info.kind == .Invalid {
					return {ok = false}
				}
				identified = info.kind == .Typeid
			}
		}
		if !identified {
			expected_found, expected_error := semantic.check_type_info_expected(target_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, expected_found, expected_error) {
				return {ok = false}
			}
			return Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = name}
		}
	}
	answer, answer_ok := check_mint_type_info(state)
	if !answer_ok || answer == 0 {
		return {ok = false}
	}
	return Check_Value{operand = {type = answer}, spelling = call_text, ok = true, query_builtin = name}
}

// Reports one `len`/`cap` domain mismatch at the call span,
// suggesting `card` for bit sets. The goal selects the spelling
// the reference names; a zero goal keeps the caller's untyped
// spelling.
@(private="package")
len_report_unsupported :: proc(state: ^Check_State, name, domain: string, card: bool, span: source.Span) -> bool {
	found, found_error := semantic.check_builtin_unsupported(name, domain, card, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if found_error == .Exhausted {
		state.error = .Capacity
		return false
	}
	if found_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	return check_drain(state, found)
}

// One `len` or `cap` answer: known lengths answer untyped
// integer constants while runtime lengths take the typed int
// goal. Reported flags when the domain finding already
// drained.
Len_Answer :: struct {
	known:    bool,
	count:    u64,
	reported: bool,
}

// Checks one `len(x)` or `cap(x)` call: arities other than one
// report at the closing parenthesis point, lone named arguments
// report at the whole call, and each mixing argument reports
// without evaluating. The single positional argument evaluates
// with void and multi-result calls gated at its span, then the
// domain answers. Clean answers carry the builtin name so bare
// uses report result-use, while value positions ignore it.
@(private="package")
check_len_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, name: string, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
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
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	names: [GENERIC_CALL_ARGS]string
	for i in 0..<argument_count {
		target: syntax.Node_ID
		if !generic_read_argument(state, nodes, arguments[i], &names[i], &target) {
			return {ok = false}
		}
	}
	named_count := 0
	for i in 0..<argument_count {
		if len(names[i]) != 0 {
			named_count += 1
		}
	}
	if named_count > 0 && named_count < argument_count {
		seen_named := false
		seen_positional := false
		for i in 0..<argument_count {
			arg_node, arg_ok := check_at(nodes, arguments[i])
			if !arg_ok {
				return {ok = false}
			}
			if len(names[i]) != 0 {
				if seen_positional {
					mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
					if !check_reported(state, mix_found, mix_error) {
						return {ok = false}
					}
				}
				seen_named = true
				continue
			}
			if seen_named {
				mix_found, mix_error := semantic.check_builtin_field_mixture(arg_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, mix_found, mix_error) {
					return {ok = false}
				}
			}
			seen_positional = true
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	if named_count == argument_count && argument_count == 1 {
		field_found, field_error := semantic.check_builtin_field_call(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, field_found, field_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true}
	}
	if argument_count != 1 {
		if node.span.end == 0 {
			return {ok = false}
		}
		point := source.Span{node.span.file, node.span.end - 1, node.span.end - 1}
		arity_found, arity_error := semantic.check_type_query_arity(name, argument_count, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, arity_found, arity_error) {
			return {ok = false}
		}
		return Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = name}
	}
	target_node, target_ok := check_at(nodes, arguments[0])
	if !target_ok {
		return {ok = false}
	}
	value := check_eval(state, arguments[0], scratch)
	if state.error != .None {
		return {ok = false}
	}
	if value.deferred {
		return {deferred = true, ok = true}
	}
	if value.ok && value.call_proc != 0 && !value.gated {
		if !check_gate_call_value(state, &value, target_node.span) {
			return {ok = false}
		}
	}
	if !value.ok || value.poisoned || value.gated {
		return Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = name}
	}
	answer, answer_ok := check_len_answer(state, name, value, node.span, scratch)
	if !answer_ok {
		return {ok = false}
	}
	if answer.reported {
		return Check_Value{spelling = call_text, poisoned = true, ok = true, query_builtin = name}
	}
	if !answer.known {
		resolver := Resolver{artifact = state.artifact}
		int_type, int_ok := resolve_builtin(&resolver, "int")
		if !int_ok || int_type == 0 {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		return Check_Value{operand = {type = int_type}, spelling = call_text, ok = true, query_builtin = name}
	}
	digits: [20]u8
	text, text_ok := check_proc_digits(answer.count, digits[:])
	if !text_ok {
		return {ok = false}
	}
	constant, constant_error := semantic.artifact_constant_integer(state.artifact, 0, text)
	if constant_error != .None || constant == 0 {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	return Check_Value{operand = {constant = constant}, spelling = call_text, folded = check_folded(state, constant), ok = true, query_builtin = name}
}

// Answers one `len`/`cap` argument: fixed arrays answer their
// count and constant strings their decoded byte length, both
// untyped; sized values of dynamic extent answer runtime. Anything
// outside the domain reports at the argument span and answers
// reported. Evaluation failures stop the call silently; artifact
// failures latch on the state error.
@(private="package")
check_len_answer :: proc(state: ^Check_State, name: string, value: Check_Value, span: source.Span, scratch: mem.Allocator) -> (Len_Answer, bool) {
	goal := value.operand.type
	if goal == 0 {
		if value.is_nil {
			if !len_report_unsupported(state, name, "untyped nil", false, span) {
				return {}, false
			}
			return Len_Answer{reported = true}, true
		}
		if value.operand.constant == 0 {
			expected_found, expected_error := semantic.check_type_query_expected(name, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, expected_found, expected_error) {
				return {}, false
			}
			return Len_Answer{reported = true}, true
		}
		if value.rune_literal {
			if !len_report_unsupported(state, name, "untyped rune", false, span) {
				return {}, false
			}
			return Len_Answer{reported = true}, true
		}
		info, info_error := semantic.constant_info(state.artifact, value.operand.constant)
		if info_error != .None {
			state.error = .Artifact_Failure
			return {}, false
		}
		switch info.kind {
		case .Integer, .Rational, .Float_Bits, .Boolean:
			domain, domain_ok := check_untyped_name(state, value.operand.constant, false)
			if !domain_ok {
				state.error = .Artifact_Failure
				return {}, false
			}
			if !len_report_unsupported(state, name, domain, false, span) {
				return {}, false
			}
			return Len_Answer{reported = true}, true
		case .String:
			if name != "len" {
				if !len_report_unsupported(state, name, "untyped string", false, span) {
					return {}, false
				}
				return Len_Answer{reported = true}, true
			}
			text, text_error := semantic.constant_text(state.artifact, value.operand.constant)
			if text_error != .None {
				state.error = .Artifact_Failure
				return {}, false
			}
			return Len_Answer{known = true, count = u64(len(text))}, true
		case .Empty, .Array, .Nil:
			if !len_report_unsupported(state, name, "untyped nil", false, span) {
				return {}, false
			}
			return Len_Answer{reported = true}, true
		}
		state.error = .Artifact_Failure
		return {}, false
	}
	canonical, canonical_error := semantic.type_identity(state.artifact, goal)
	if canonical_error != .None || canonical == 0 {
		return {}, false
	}
	domain, domain_card, domain_ok := semantic.render_len_domain(state.artifact, canonical, state.description, scratch)
	if !domain_ok {
		return {}, false
	}
	probe := canonical
	for _ in 0..<8 {
		info, info_error := semantic.type_info(state.artifact, probe)
		if info_error != .None {
			return {}, false
		}
		if info.kind == .Distinct && info.elem_a != 0 {
			next, next_error := semantic.type_identity(state.artifact, info.elem_a)
			if next_error != .None || next == 0 {
				return {}, false
			}
			probe = next
			continue
		}
		if (info.kind == .Pointer || info.kind == .Multi_Pointer) && info.elem_a != 0 {
			next, next_error := semantic.type_identity(state.artifact, info.elem_a)
			if next_error != .None || next == 0 {
				return {}, false
			}
			probe = next
			continue
		}
		break
	}
	probe_info, probe_error := semantic.type_info(state.artifact, probe)
	if probe_error != .None {
		return {}, false
	}
	// Polymorphic placeholders and invalid types keep the
	// unchecked path for the owning generic and declaration
	// boxes.
	if probe_info.kind == .Poly || probe_info.kind == .Invalid {
		return {}, false
	}
	if probe_info.kind == .String {
		if name != "len" {
			if !len_report_unsupported(state, name, domain, domain_card, span) {
				return {}, false
			}
			return Len_Answer{reported = true}, true
		}
		if value.operand.constant != 0 {
			text, text_error := semantic.constant_text(state.artifact, value.operand.constant)
			if text_error != .None {
				state.error = .Artifact_Failure
				return {}, false
			}
			return Len_Answer{known = true, count = u64(len(text))}, true
		}
		return Len_Answer{}, true
	}
	if probe_info.kind == .CString {
		if name != "len" {
			if !len_report_unsupported(state, name, domain, domain_card, span) {
				return {}, false
			}
			return Len_Answer{reported = true}, true
		}
		return Len_Answer{}, true
	}
	if probe_info.kind == .Array {
		return Len_Answer{known = true, count = probe_info.count}, true
	}
	if probe_info.kind == .Slice && name == "len" {
		return Len_Answer{}, true
	}
	if probe_info.kind == .Map {
		return Len_Answer{}, true
	}
	if !len_report_unsupported(state, name, domain, domain_card, span) {
		return {}, false
	}
	return Len_Answer{reported = true}, true
}

// Gates one indirect call's callee expression: void and
// multi-result callees report at the callee span, and the outer
// call never runs. Non-procedure callees report the callee shape
// there too; procedures, type values, and otherwise uncountable
// callees keep the unchecked path.
@(private="package")
check_indirect_call :: proc(state: ^Check_State, node: syntax.Node, callee: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	nodes := state.active
	callee_node, callee_ok := check_at(nodes, callee)
	if !callee_ok {
		return {ok = false}
	}
	// A `->` selector directly under a call checks like `.`;
	// every other `->` selector reports the outside-a-call
	// shape. Flag the callee so the selector entry allows it.
	arrow := false
	if callee_node.kind == .Selector_Expression {
		inner: [3]syntax.Node_ID
		if check_children(nodes, callee, inner[:]) == 3 {
			if op_node, op_ok := check_at(nodes, inner[1]); op_ok && op_node.kind == .Operator {
				if op_text, text_ok := check_node_text(state, op_node); text_ok && op_text == "->" {
					arrow = true
				}
			}
		}
	}
	saved := state.arrow_callee
	if arrow {
		state.arrow_callee = callee
	}
	value := check_eval(state, callee, scratch)
	if arrow {
		state.arrow_callee = saved
	}
	if state.error != .None {
		return {ok = false}
	}
	// A deferred callee retries through the ordinary protocol;
	// a poisoned one already reported, so the call stays
	// poisoned without findings instead of failing silently
	// (which callers would retry and re-report). Anything else
	// unevaluated keeps the unchecked path.
	if value.deferred {
		return {deferred = true, ok = true}
	}
	if value.invalid_nil_operand || value.invalid_cast_type || check_untyped_nil_constant(state, value.operand) {
		return check_invalid_indirect_call(state, node, callee_node.parent, value, scratch)
	}
	if value.poisoned {
		text, text_ok := check_node_text(state, node)
		if !text_ok {
			return {ok = false}
		}
		return {spelling = text, poisoned = true, ok = true}
	}
	if !value.ok {
		return {ok = false}
	}
	if !check_gate_call_value(state, &value, callee_node.span) {
		return {ok = false}
	}
	operand := value.operand
	if len(value.invalid_text) > 0 || (operand.type == 0 && operand.constant == 0) {
		return {ok = false}
	}
	if operand.type != 0 {
		_, count_error := semantic.proc_result_count(state.artifact, operand.type)
		if count_error != .Invalid_Kind {
			return {ok = false}
		}
	}
	callee_text := value.spelling
	if text, text_ok := check_node_text(state, callee_node); text_ok && len(text) > 0 {
		callee_text = text
	}
	if len(callee_text) == 0 {
		return {ok = false}
	}
	call_text, call_ok := check_node_text(state, node)
	if !call_ok {
		return {ok = false}
	}
	reported, call_error := semantic.check_call_callee(state.artifact, callee_text, operand.type, operand.constant, callee_node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if call_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	if call_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if !check_drain(state, reported) {
		return {ok = false}
	}
	return {spelling = call_text, poisoned = true, ok = true}
}

// Reports an uncontextualized direct implicit selector, including grouping.
@(private="package")
check_uncontextualized_selector :: proc(state: ^Check_State, id: syntax.Node_ID) -> (handled, ok: bool) {
	inner := offset_strip_parens(state, id)
	node, node_ok := check_at(state.active, inner)
	if !node_ok {return false, false}
	if node.kind != .Implicit_Selector_Expression {return false, true}
	parts: [2]syntax.Node_ID
	if check_children(state.active, inner, parts[:]) != 2 {return true, false}
	name, name_ok := check_at(state.active, parts[1])
	text, text_ok := check_node_text(state, name)
	if !name_ok || !text_ok {return true, false}
	before, after := "Cannot determine type for implicit selector expression '.", "'"
	buffer: [1024]u8
	need := len(before) + len(text) + len(after)
	if need > len(buffer) {state.error = .Capacity; return true, false}
	at := copy(buffer[:], before)
	at += copy(buffer[at:], text)
	at += copy(buffer[at:], after)
	return true, check_report(state, name.span, "SEM010", string(buffer[:at]))
}

// An invalid callee still checks argument expressions, unless mixed named and
// positional arguments take precedence. It cannot bind or convert arguments.
@(private="package")
check_invalid_indirect_call :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, value: Check_Value, scratch: mem.Allocator) -> Check_Value {
	kids: [2]syntax.Node_ID
	count := check_children(state.active, id, kids[:])
	if count < 1 || count > 2 {return {ok = false}}
	args: [GENERIC_CALL_ARGS]syntax.Node_ID
	n := 0
	if count == 2 {
		list, list_ok := check_at(state.active, kids[1])
		if !list_ok || list.kind != .Argument_List {return {ok = false}}
		n = check_children(state.active, kids[1], args[:])
		if n < 0 {return {ok = false}}
	}
	targets: [GENERIC_CALL_ARGS]syntax.Node_ID
	named := false
	for i in 0..<n {
		name := ""
		arg, arg_ok := check_at(state.active, args[i])
		if !arg_ok {return {ok = false}}
		if arg.kind == .Spread_Argument {
			spread: [2]syntax.Node_ID
			if check_children(state.active, args[i], spread[:]) != 2 {return {ok = false}}
			targets[i] = spread[1]
		} else if !generic_read_argument(state, state.active, args[i], &name, &targets[i]) {
			return {ok = false}
		}
		if i == 0 {named = len(name) > 0; continue}
		if named != (len(name) > 0) {
			span := arg.span
			if arg.kind == .Spread_Argument {
				if target, target_ok := check_at(state.active, targets[i]); target_ok {span = target.span}
			}
			if !check_report(state, span, "SEM010", "Mixture of 'field = value' and value elements in a procedure call is not allowed") {return {ok = false}}
			text, text_ok := check_node_text(state, node)
			if !text_ok {return {ok = false}}
			return {spelling = text, poisoned = true, invalid_nil_operand = value.invalid_nil_operand || check_untyped_nil_constant(state, value.operand), invalid_cast_type = value.invalid_cast_type, ok = true}
		}
	}
	for target in targets[:n] {
		handled, selector_ok := check_uncontextualized_selector(state, target)
		if !selector_ok {return {ok = false}}
		if handled {continue}
		argument := check_eval(state, target, scratch)
		if state.error != .None {return {ok = false}}
		if argument.deferred {return {deferred = true, ok = true}}
	}
	text, text_ok := check_node_text(state, node)
	if !text_ok {return {ok = false}}
	return {spelling = text, poisoned = true, invalid_nil_operand = value.invalid_nil_operand || check_untyped_nil_constant(state, value.operand), invalid_cast_type = value.invalid_cast_type, ok = true}
}
