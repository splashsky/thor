package semantic

import "../diagnostic"
import "../source"
import "core:mem"

// Declaration collection and name lookup over one artifact. Lookup walks
// the scope chain from the inside out with forward references working
// naturally: the tables scan whole, so declaration order never matters.
// Blank `_` never resolves and never collides. A direct member always wins
// its own scope; `using` edges contribute their target's direct members
// one level deep, in edge order, with no transitive walk. Members arriving
// through an edge that names an import symbol are foreign: private members
// stay invisible there, matching the reference's `Undeclared name` for
// `@(private)` through `using`. Collisions are never silent shadowing —
// direct duplicates, direct-against-using, and using-against-using all
// report — so lookup itself resolves only valid programs: direct first,
// then edges in order, then the parent scope. Using lookup is non-recursive
// even when target scopes are recorded later.
// Identical edges repeat idempotently and never collide with
// themselves. Declaration dependency cycles through values need evaluation
// and belong to checking, not to name resolution.

Using_Edge :: struct {
	scope:  Scope_ID,
	target: Scope_ID,
	symbol: Symbol_ID,
	span:   source.Span,
}

@(require_results)
artifact_using :: proc(artifact: Artifact, scope, target: Scope_ID, symbol: Symbol_ID, span: source.Span) -> Error {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return data_error
	}
	if scope == 0 || u64(scope) > u64(len(data.scopes)) {
		return .Invalid_Scope
	}
	if target == 0 || u64(target) > u64(len(data.scopes)) || target == scope {
		return .Invalid_Scope
	}
	if symbol != 0 && u64(symbol) > u64(len(data.symbols)) {
		return .Invalid_Symbol
	}
	if u64(len(data.usings)) >= u64(max(u32)) {
		return .Too_Large
	}
	if reserve(&data.usings, len(data.usings) + 1) != nil {
		return .Allocation_Failed
	}
	append(&data.usings, Using_Edge{scope, target, symbol, span})
	return .None
}

// Resolves a name from a scope outward. Returns the winning symbol or
// Unresolved; ambiguity and redeclaration never resolve silently and are
// reported by validate_names instead.
@(require_results)
lookup_name :: proc "contextless" (artifact: Artifact, scope: Scope_ID, name: string) -> (Symbol_ID, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if is_blank(name) {
		return 0, .Unresolved
	}
	current := scope
	outside := false
	for current != 0 {
		if u64(current) > u64(len(data.scopes)) {
			return 0, .Invalid_Scope
		}
		if direct := scope_member(data, current, name, false); direct != 0 {
			if !outside || lookup_visible(data, direct) {
				return direct, .None
			}
		}
		for edge in data.usings {
			if edge.scope != current {
				continue
			}
			if imported := scope_member(data, edge.target, name, edge.symbol != 0); imported != 0 {
				if !outside || lookup_visible(data, imported) {
					return imported, .None
				}
			}
		}
		if data.scopes[int(current) - 1].kind == .Nested {
			outside = true
		}
		current = data.scopes[int(current) - 1].parent
	}
	return 0, .Unresolved
}

// Procedure boundaries hide outer variables: a variable bound
// outside the innermost nested body stays undeclared past it,
// while constants, procedures, and package names keep resolving.
@(private="package", require_results)
lookup_visible :: proc "contextless" (data: ^Artifact_Data, id: Symbol_ID) -> bool {
	if u64(id) == 0 || u64(id) > u64(len(data.symbols)) {
		return false
	}
	symbol := data.symbols[int(id) - 1]
	if symbol.kind == .Label {
		return false
	}
	if symbol.kind != .Variable {
		return true
	}
	if u64(symbol.scope) == 0 || u64(symbol.scope) > u64(len(data.scopes)) {
		return false
	}
	return data.scopes[int(symbol.scope) - 1].kind == .Package || data.scopes[int(symbol.scope) - 1].kind == .File
}

@(require_results)
lookup_package_member :: proc "contextless" (artifact: Artifact, scope: Scope_ID, name: string) -> (symbol: Symbol_ID, exported: bool, error: Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {return 0, false, data_error}
	if scope == 0 || u64(scope) > u64(len(data.scopes)) || data.scopes[int(scope) - 1].kind != .Package {
		return 0, false, .Invalid_Scope
	}
	if is_blank(name) {return 0, false, .Unresolved}
	symbol = scope_member(data, scope, name, false)
	if symbol == 0 {return 0, false, .Unresolved}
	return symbol, !data.symbols[int(symbol) - 1].private, .None
}

// Reports SEM001 direct redeclarations, SEM002 direct-against-using
// collisions, and SEM003 using-against-using collisions in scope and source
// order. File-scope import aliases participate; legacy package-scope aliases
// remain owned by assembly's PKG002 and PKG003. Message text composes into
// the caller text pool and previous locations ride along as labels. Exhausted caller buffers stop the pass
// with the recorded count and Exhausted rather than dropping findings.
@(require_results)
validate_names :: proc(artifact: Artifact, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	state := name_check_state{messages = messages, labels = labels, text = text}
	for scope_id in 1..=len(data.scopes) {
		if state.exhausted {
			break
		}
		check_scope_names(data, &state, Scope_ID(scope_id))
		if state.exhausted {
			break
		}
		check_scope_usings(data, &state, Scope_ID(scope_id))
	}
	if state.exhausted {
		return state.diagnostics, .Exhausted
	}
	return state.diagnostics, .None
}

// Resolves one value use in a scope. Blank `_` is never a value and
// anything lookup cannot resolve reports SEM025 instead of answering
// a symbol, so callers never fabricate operands for unknown names.
// Construction failures return Errors; exhausted caller buffers stop
// with the recorded count and Exhausted.
@(require_results)
check_use :: proc(artifact: Artifact, scope: Scope_ID, name: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (symbol: Symbol_ID, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if is_blank(name) {
		message, message_ok := compose_message(&state, "'", name, "' cannot be used as a value")
		if !message_ok {
			return 0, state.diagnostics, .Exhausted
		}
		append_message(&state, diagnostic.Message{"SEM025", .Error, span, message, nil, nil, "Name a declared value instead of '_'."})
		if state.exhausted {
			return 0, state.diagnostics, .Exhausted
		}
		return 0, state.diagnostics, .None
	}
	found, lookup_error := lookup_name(artifact, scope, name)
	if lookup_error == .Unresolved || (lookup_error == .None && found == 0) {
		message, message_ok := compose_message(&state, "Undeclared name: ", name, "")
		if !message_ok {
			return 0, state.diagnostics, .Exhausted
		}
		append_message(&state, diagnostic.Message{"SEM025", .Error, span, message, nil, nil, "Declare the name before using it."})
		if state.exhausted {
			return 0, state.diagnostics, .Exhausted
		}
		return 0, state.diagnostics, .None
	}
	if lookup_error != .None {
		return 0, state.diagnostics, lookup_error
	}
	return found, state.diagnostics, .None
}

// Answers whether a drained batch reports only undeclared names
// starting at the value's own position, so constant declarations
// can skip a follow-on that would double-report the same failure:
// a leading undeclared name means the value never got off the
// ground, while anything else means the composition itself ran
// and stays invalid. Empty batches answer false: silence keeps
// the existing invalid-declaration shape.
@(require_results)
reported_only_undeclared :: proc(messages: []diagnostic.Message, start: u64) -> bool {
	if len(messages) == 0 {
		return false
	}
	if messages[0].code != "SEM025" || messages[0].primary.start != start {
		return false
	}
	for message in messages {
		if message.code != "SEM025" {
			return false
		}
	}
	return true
}

// Reports one direct shadowing of a named procedure result: the
// rejected declaration's point span carries SEM030 with the result's
// declaration riding along as the label, so later uses keep seeing
// the original binding. The caller owns the shadowing decision;
// construction failures return Errors and exhausted caller buffers
// stop with the recorded count and Exhausted.
@(require_results)
check_result_shadow :: proc(artifact: Artifact, result: Symbol_ID, name: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if result == 0 || u64(result) > u64(len(data.symbols)) {
		return 0, .Invalid_Symbol
	}
	message, message_ok := compose_message(&state, "Direct shadowing of the named return value '", name, "' in this scope")
	if !message_ok {
		return 0, .Exhausted
	}
	label, label_ok := reserve_label(&state)
	if !label_ok {
		state.exhausted = true
		return state.diagnostics, .Exhausted
	}
	state.labels[label] = diagnostic.Label{data.symbols[int(result) - 1].span, ""}
	append_message(&state, diagnostic.Message{"SEM030", .Error, span, message, state.labels[label:label + 1], nil, ""})
	if state.exhausted {
		return state.diagnostics, .Exhausted
	}
	return state.diagnostics, .None
}

@(private="package", require_results)
is_blank :: proc "contextless" (name: string) -> bool {
	return name == "_"
}

// First non-blank member of one scope in table order. Foreign collection
// skips private members; same-artifact collection keeps them.
@(private="package", require_results)
scope_member :: proc "contextless" (data: ^Artifact_Data, scope: Scope_ID, name: string, external: bool) -> Symbol_ID {
	for symbol, i in data.symbols {
		if symbol.scope != scope {
			continue
		}
		member := member_name(data, symbol)
		if member == "" || member != name {
			continue
		}
		if external && symbol.private {
			continue
		}
		return Symbol_ID(i + 1)
	}
	return 0
}

@(private="package")
name_check_state :: struct {
	messages:    []diagnostic.Message,
	labels:      []diagnostic.Label,
	text:        []u8,
	diagnostics: int,
	labels_used: int,
	text_used:   int,
	exhausted:   bool,
}

@(private="package")
check_scope_names :: proc(data: ^Artifact_Data, state: ^name_check_state, scope: Scope_ID) {
	file_scope := data.scopes[int(scope) - 1].kind == .File
	for symbol, i in data.symbols {
		if state.exhausted {
			return
		}
		if symbol.scope != scope || symbol.kind == .Import_Name && !file_scope {
			continue
		}
		name := member_name(data, symbol)
		if name == "" {
			continue
		}
		for j in 0..<i {
			previous := data.symbols[j]
			if previous.scope != scope || previous.kind == .Import_Name && !file_scope {
				continue
			}
			if member_name(data, previous) == name && !(symbol.soa_metadata && previous.soa_metadata) {
				later, earlier := symbol.span, previous.span
				if later.file != 0 && later.file == earlier.file && later.start < earlier.start {
					later, earlier = earlier, later
				}
				point := source.Span{later.file, later.start, later.start}
				emit_redeclaration(state, "SEM001", point, earlier, "", name, "Give each declaration in a scope a distinct name.")
				break
			}
		}
	}
}

@(private="package")
check_scope_usings :: proc(data: ^Artifact_Data, state: ^name_check_state, scope: Scope_ID) {
	for symbol, i in data.symbols {
		if state.exhausted {
			return
		}
		if symbol.scope != scope || symbol.kind == .Import_Name {
			continue
		}
		name := member_name(data, symbol)
		if name == "" || !is_first_named(data, scope, name, i, false) {
			continue
		}
		for edge in data.usings {
			if edge.scope != scope {
				continue
			}
			provided := using_member(data, edge, name)
			if provided == 0 {
				continue
			}
			emit_redeclaration(state, "SEM002", symbol.span, data.symbols[int(provided) - 1].span, "Provided by 'using' here.", name, "Remove the local declaration or drop the 'using' import.")
			break
		}
	}
	for ei in 0..<len(data.usings) {
		if state.exhausted {
			return
		}
		edge := data.usings[ei]
		if edge.scope != scope {
			continue
		}
		for si in 0..<len(data.symbols) {
			member := data.symbols[si]
			if member.scope != edge.target {
				continue
			}
			name := member_name(data, member)
			if name == "" || !is_first_named(data, edge.target, name, si, true) {
				continue
			}
			if edge.symbol != 0 && member.private {
				continue
			}
			if direct_named(data, scope, name) {
				continue
			}
			for fi in 0..<ei {
				other := data.usings[fi]
				if other.scope != scope {
					continue
				}
				if other.target == edge.target && other.symbol == edge.symbol {
					continue
				}
				first := using_member(data, other, name)
				if first == 0 {
					continue
				}
				emit_namespace_collision(data, state, edge, first, Symbol_ID(si + 1), name)
				break
			}
		}
	}
}

// Whether index i is the first symbol in its scope carrying this name.
// Foreign collection sees only public members; direct scans see all.
@(private="package", require_results)
is_first_named :: proc "contextless" (data: ^Artifact_Data, scope: Scope_ID, name: string, index: int, external: bool) -> bool {
	for j in 0..<index {
		previous := data.symbols[j]
		if previous.scope != scope {
			continue
		}
		if external && previous.private {
			continue
		}
		if member_name(data, previous) == name {
			return false
		}
	}
	return true
}

// Whether any non-import direct member carries this name.
@(private="package", require_results)
direct_named :: proc "contextless" (data: ^Artifact_Data, scope: Scope_ID, name: string) -> bool {
	for symbol in data.symbols {
		if symbol.scope != scope || symbol.kind == .Import_Name {
			continue
		}
		if member_name(data, symbol) == name {
			return true
		}
	}
	return false
}

// First visible member of a using target in table order. Edges that name
// an import symbol see only public members.
@(private="package", require_results)
using_member :: proc "contextless" (data: ^Artifact_Data, edge: Using_Edge, name: string) -> Symbol_ID {
	return scope_member(data, edge.target, name, edge.symbol != 0)
}

@(private="package", require_results)
member_name :: proc "contextless" (data: ^Artifact_Data, symbol: Symbol) -> string {
	if u64(symbol.name_off) + u64(symbol.name_len) > u64(len(data.pool)) {
		return ""
	}
	name := string(data.pool[symbol.name_off:symbol.name_off + symbol.name_len])
	if is_blank(name) {
		return ""
	}
	return name
}

@(private="package")
emit_redeclaration :: proc(state: ^name_check_state, code: string, primary, previous: source.Span, label_text, name, help: string) {
	message, message_ok := compose_message(state, "Redeclaration of '", name, "' in this scope")
	label, label_ok := reserve_label(state)
	if !message_ok || !label_ok {
		state.exhausted = true
		return
	}
	state.labels[label] = diagnostic.Label{previous, label_text}
	append_message(state, diagnostic.Message{code, .Error, primary, message, state.labels[label:label + 1], nil, help})
}

@(private="package")
emit_namespace_collision :: proc(data: ^Artifact_Data, state: ^name_check_state, later: Using_Edge, first, second: Symbol_ID, name: string) {
	using_name := ""
	if later.symbol != 0 {
		using_name, _ = symbol_name_raw(data, later.symbol)
	}
	message, message_ok := compose_collision(state, name, using_name)
	first_label, first_ok := reserve_label(state)
	second_label, second_ok := reserve_label(state)
	if !message_ok || !first_ok || !second_ok {
		state.exhausted = true
		return
	}
	state.labels[first_label] = diagnostic.Label{data.symbols[int(first) - 1].span, "First provided here."}
	state.labels[second_label] = diagnostic.Label{data.symbols[int(second) - 1].span, "Then provided here."}
	append_message(state, diagnostic.Message{"SEM003", .Error, later.span, message, state.labels[first_label:second_label + 1], nil, "Qualify one side or drop a 'using' import."})
}

@(private="package", require_results)
compose_message :: proc(state: ^name_check_state, before, name, after: string) -> (string, bool) {
	need := len(before) + len(name) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package", require_results)
compose_collision :: proc(state: ^name_check_state, name, using_name: string) -> (string, bool) {
	before := "Namespace collision for '"
	middle := "' while 'using' '"
	after := "'."
	need := len(before) + len(name) + len(middle) + len(using_name) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], using_name)
	at += len(using_name)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package", require_results)
reserve_label :: proc(state: ^name_check_state) -> (int, bool) {
	if state.labels_used >= len(state.labels) {
		return 0, false
	}
	slot := state.labels_used
	state.labels_used += 1
	return slot, true
}

@(private="package")
append_message :: proc(state: ^name_check_state, message: diagnostic.Message) {
	if state.diagnostics >= len(state.messages) {
		state.exhausted = true
		return
	}
	state.messages[state.diagnostics] = message
	state.diagnostics += 1
}

// Copies one note into scratch-owned storage so the escaping slice
// stays valid as long as the caller's diagnostics, like composed
// text. A stack-backed note slice dangles after return and fails
// rendering validation, so every single-note emitter goes through
// here instead of slicing a local array.
@(private="package", require_results)
own_note :: proc(note: string, scratch: mem.Allocator) -> (notes: []string, ok: bool) {
	owned := make([dynamic]string, 0, 1, scratch)
	if owned == nil {
		return nil, false
	}
	append(&owned, note)
	return owned[:], true
}

// Copies two notes into scratch-owned storage under the same
// contract as `own_note`, so two-line details stay valid as
// long as the caller's diagnostics.
@(private="package", require_results)
own_notes :: proc(first, second: string, scratch: mem.Allocator) -> (notes: []string, ok: bool) {
	owned := make([dynamic]string, 0, 2, scratch)
	if owned == nil {
		return nil, false
	}
	append(&owned, first)
	append(&owned, second)
	return owned[:], true
}

// One recorded expansion-sibling failure: values sharing one source
// span expand from one multi-result expression, so a failure
// suppresses only the later siblings of that same expansion.
// Expanded siblings stay contiguous in evaluation order, so one slot
// suffices; unrelated values never share a span.
Sibling_Failure :: struct {
	span:  source.Span,
	index: int,
	set:   bool,
}

// Answers whether one value is a later sibling of a recorded
// expansion failure. Empty spans carry no source identity, so they
// never group.
@(private="package", require_results)
sibling_suppressed :: proc(failure: Sibling_Failure, span: source.Span, index: int) -> bool {
	if !failure.set {
		return false
	}
	if span.start == 0 && span.end == 0 {
		return false
	}
	return span == failure.span && index > failure.index
}

// Records one expansion-sibling failure for later positions.
@(private="package")
note_sibling_failure :: proc(failure: ^Sibling_Failure, span: source.Span, index: int) {
	failure^ = Sibling_Failure{span = span, index = index, set = true}
}

@(private="package", require_results)
symbol_name_raw :: proc "contextless" (data: ^Artifact_Data, id: Symbol_ID) -> (string, bool) {
	if id == 0 || u64(id) > u64(len(data.symbols)) {
		return "", false
	}
	symbol := data.symbols[int(id) - 1]
	if u64(symbol.name_off) + u64(symbol.name_len) > u64(len(data.pool)) {
		return "", false
	}
	return string(data.pool[symbol.name_off:symbol.name_off + symbol.name_len]), true
}

// Records a default value for one procedure parameter. The declaration
// checker records the constant; calls fill missing arguments from it.
// A zero value marks an invalid default callers skip silently; only
// the symbol must name a recorded variable. The written spelling is
// stored as pool text for candidate signatures; an empty spelling
// records the constant with no text.
@(require_results)
artifact_param_default :: proc(artifact: Artifact, symbol: Symbol_ID, value: Constant_ID, text: string) -> Error {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return data_error
	}
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {
		return .Invalid_Symbol
	}
	if data.symbols[int(symbol) - 1].kind != .Variable {
		return .Invalid_Symbol
	}
	if value != 0 && u64(value) > u64(len(data.constants)) {
		return .Invalid_Constant
	}
	if u64(len(data.defaults)) >= u64(max(u32)) || u64(len(data.pool)) + u64(len(text)) > u64(max(u32)) {
		return .Too_Large
	}
	if reserve(&data.pool, len(data.pool) + len(text)) != nil || reserve(&data.defaults, len(data.defaults) + 1) != nil {
		return .Allocation_Failed
	}
	off := u32(len(data.pool))
	append(&data.pool, text)
	append(&data.defaults, Symbol_Default{symbol = symbol, value = value, text_off = off, text_len = u32(len(text))})
	return .None
}

// Records a typed nil default separately from a failed-default tombstone.
@(require_results)
artifact_param_default_nil :: proc(artifact: Artifact, symbol: Symbol_ID, text: string) -> Error {
	data, data_error := artifact_writable(artifact)
	if data_error != .None { return data_error }
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) { return .Invalid_Symbol }
	entry := data.symbols[int(symbol) - 1]
	if entry.kind != .Variable { return .Invalid_Symbol }
	if entry.type == 0 || !goal_is_nilable(artifact, entry.type) { return .Invalid_Type }
	if error := artifact_param_default(artifact, symbol, 0, text); error != .None { return error }
	data.defaults[len(data.defaults) - 1].is_nil = true
	return .None
}

// Queries the first recorded parameter default without exposing its storage.
@(require_results)
parameter_default_value :: proc(artifact: Artifact, symbol: Symbol_ID) -> (value: Constant_ID, is_nil, found: bool, error: Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None { return 0, false, false, data_error }
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) { return 0, false, false, .Invalid_Symbol }
	for item in data.defaults {
		if item.symbol == symbol { return item.value, item.is_nil, true, .None }
	}
	return 0, false, false, .None
}

// Adds one member to a procedure group for overload resolution.
// Members reference procedures or nested groups; duplicate signatures
// are a declaration error reported elsewhere.
@(require_results)
artifact_proc_group_member :: proc(artifact: Artifact, group, member: Symbol_ID) -> Error {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return data_error
	}
	if group == 0 || u64(group) > u64(len(data.symbols)) {
		return .Invalid_Symbol
	}
	if data.symbols[int(group) - 1].kind != .Procedure_Group {
		return .Invalid_Symbol
	}
	if member == 0 || u64(member) > u64(len(data.symbols)) {
		return .Invalid_Symbol
	}
	member_kind := data.symbols[int(member) - 1].kind
	if member_kind != .Procedure && member_kind != .Procedure_Group {
		return .Invalid_Symbol
	}
	if u64(len(data.group_members)) >= u64(max(u32)) {
		return .Too_Large
	}
	if reserve(&data.group_members, len(data.group_members) + 1) != nil {
		return .Allocation_Failed
	}
	append(&data.group_members, Proc_Group_Member{group, member})
	return .None
}

@(private="package", require_results)
validate_usings :: proc "contextless" (data: ^Artifact_Data) -> Error {
	if u64(len(data.usings)) > u64(max(u32)) {
		return .Too_Large
	}
	for edge in data.usings {
		if edge.scope == 0 || u64(edge.scope) > u64(len(data.scopes)) {
			return .Dangling_Reference
		}
		if edge.target == 0 || u64(edge.target) > u64(len(data.scopes)) || edge.target == edge.scope {
			return .Dangling_Reference
		}
		if edge.symbol != 0 && u64(edge.symbol) > u64(len(data.symbols)) {
			return .Dangling_Reference
		}
	}
	for given in data.defaults {
		if given.symbol == 0 || u64(given.symbol) > u64(len(data.symbols)) {
			return .Dangling_Reference
		}
		if given.value != 0 && u64(given.value) > u64(len(data.constants)) {
			return .Dangling_Reference
		}
		if given.is_nil && (given.value != 0 || data.symbols[int(given.symbol) - 1].kind != .Variable || data.symbols[int(given.symbol) - 1].type == 0) { return .Dangling_Reference }
	}
	for member in data.group_members {
		if member.group == 0 || u64(member.group) > u64(len(data.symbols)) {
			return .Dangling_Reference
		}
		if member.member == 0 || u64(member.member) > u64(len(data.symbols)) {
			return .Dangling_Reference
		}
	}
	return .None
}
