package driver

import "core:mem"

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "../semantic"
import "../target"

// Declaration checking over retained outline structure: the driver walks
// file-level value declarations, resolves declared types with the Slice A
// resolver, evaluates single-value initializers into semantic operands,
// and checks them with `check_declare`. Identifiers resolve through
// `check_use`, so undeclared names and blank uses report SEM025 at the
// use site. Findings merge in source order per the diagnostics contract.
// Anything outside single-name, single-value, literal/identifier/binary/
// unary shapes stays unchecked with no findings: calls, selectors, and
// composite values belong to later slices, and multi-value declarations
// still fail the discharge gate on grammar. The nil initializer is
// driver-composed at the declaration site because semantic models no
// nil operand; it reuses SEM025, the value-use family code.

// How the check pass failed. Findings always carry the intended
// language diagnostic; only these abort the pass as tool failures.
Check_Error :: enum {
	None,
	// Caller buffers or the outline copy cannot back the pass.
	Bad_Input,
	// The semantic artifact or a construction step broke.
	Artifact_Failure,
	// A wire or caller buffer ran out; findings stay partial.
	Capacity,
}

// Scratch budget for one declaration's constant folding. A single
// small rational fold needs several kilobytes of `big` temporaries,
// so this covers roughly ten chained folds; exhaustion fails the
// declaration as .Capacity, never as corruption.
CHECK_SCRATCH_BYTES :: 65536

// Outcome of one check pass: declarations collected, fully checked, and
// left unchecked, with findings appended to the caller messages and the
// tool error when the pass itself broke.
Check_Result :: struct {
	declarations: int,
	checked:      int,
	skipped:      int,
	diagnostics:  int,
	error:        Check_Error,
	package_scope: semantic.Scope_ID,
}

// Per-call wire buffers. One declaration or validation call composes at
// most these findings before they copy out to the caller pools, so one
// pathological shape aborts loudly instead of truncating silently.
CHECK_WIRE_MESSAGES :: 32
CHECK_WIRE_LABELS   :: 32
CHECK_WIRE_TEXT     :: 8192

// Declaration operator forms. Assignment without a colon is not a
// declaration; anything unrecognized fails closed.
Check_Form :: enum {
	Unsupported,
	Infer,    // `:=`
	Constant, // `::`, or `:` type `:` value for a typed constant
	Typed,    // `:` with a type and a value
	Zero,     // `:` with a type and no value
}

// One collected file-level value declaration in outline order, with
// its classified shape and region ranges resolved once at collection.
Check_Decl :: struct {
	node:         syntax.Node_ID,
	name:         string,
	name_span:    source.Span,
	decl_span:    source.Span,
	form:         Check_Form,
	type_range:   syntax.Token_Range,
	value_range:  syntax.Token_Range,
	value_span:   source.Span,
	has_type:     bool,
	has_value:    bool,
	symbol:       semantic.Symbol_ID,
	// Attribute attachment: the outline wrapper holding the
	// Attribute_List, or zero for a bare declaration. Policy
	// checks run against the wrapper once the shape is known.
	attr_wrapper: syntax.Node_ID,
	// Attribute tree for the wrapper: the outline slice by
	// default, or the foreign region nodes for foreign
	// declarations, whose outline holds no wrapper. Nil answers
	// the outline.
	attr_nodes:   []syntax.Node,
	// Validated attribute policy for this declaration. Set by
	// check_one after the attribute pass; call sites read the
	// require/deprecated entries through the state maps.
	attr_flags:   Attr_Flags,
	has_attr:     bool,
	// Foreign-block provenance: the classified value shape for
	// foreign declarations (`.None` for ordinary declarations)
	// plus the rejected procedure body span. Variables share the
	// ordinary zero-value path; every other shape reports its
	// reference wording and concludes.
	foreign_kind: Foreign_Kind,
	foreign_body: source.Span,
	// One-based declaration index for the owner of a shared foreign type.
	foreign_group: int,
}

// Proves that no other identifier token spells this declaration's name.
// Conservatively counts shadowed names and unrelated selectors as uses.
@(private="package")
check_decl_name_unreferenced :: proc(state: ^Check_State, decl: Check_Decl) -> bool {
	if decl.name == "" || decl.name == "_" {return false}
	view, err := source.view(state.snapshot)
	if err != .None {return false}
	found := false
	for token in state.tokens {
		if token.kind != .Identifier {continue}
		if token.span.start > token.span.end || token.span.end > u64(len(view.text)) {return false}
		if token.span == decl.name_span {
			if view.text[token.span.start:token.span.end] != decl.name || found {return false}
			found = true
		} else if view.text[token.span.start:token.span.end] == decl.name {return false}
	}
	return found
}

// Recognizes an empty bare composite, optionally surrounded by parentheses.
@(private="package")
check_decl_empty_composite :: proc(state: ^Check_State, decl: Check_Decl) -> bool {
	if !decl.has_value {return false}
	start, end := int(decl.value_range.start), int(decl.value_range.end)
	if start < 0 || end > len(state.tokens) || start >= end {return false}
	for end - start >= 2 && state.tokens[start].kind == .Open_Paren && state.tokens[end - 1].kind == .Close_Paren {
		start += 1
		end -= 1
	}
	return end - start == 2 && state.tokens[start].kind == .Open_Brace && state.tokens[start + 1].kind == .Close_Brace
}

// One evaluated initializer: the operand with driver-rendered source
// spelling and folded constant. Deferred values name a declared but
// not yet typed symbol and retry on a later pass; poisoned values
// already reported and conclude the declaration; nil values take the
// driver-composed shape; anything else unsupported stays silent.
// Direct procedure-call results carry their callee type so value
// lists can fan multi-result calls out per result; gated marks
// values a single-slot finding already reported, which suppresses
// re-reports while still counting for arity.
Check_Value :: struct {
	operand:   semantic.Operand,
	spelling:  string,
	folded:    string,
	name:      string,
	poisoned:  bool,
	structural_failure: bool,
	structural_only: bool,
	contains_value_failure: bool,
	invalid_nil_operand: bool,
	invalid_zero_divisor: bool,
	invalid_cast_type: bool,
	invalid_or_fallback: bool,
	single_or_statement: bool,
	or_statement_failed: bool,
	// An already-reported leading value failure at this source start.
	// Local constants suppress their follow-on only when it leads the value.
	leading_value_failure: bool,
	leading_value_start: u64,
	deferred:  bool,
	is_nil:    bool,
	ok:        bool,
	call_proc: semantic.Type_ID,
	gated:     bool,
	// A type assertion `v.(T)` answering `asserted`: single-value
	// positions take the asserted type while multi-value positions
	// fan out to the asserted value plus this boolean `ok`
	// result, matching `x, ok := v.(T)`. Zero means no assertion.
	assert_second: semantic.Type_ID,
	// Addressability summary for `&` operands: Pointer when a
	// pointer, slice, map, or dereference hop makes the chain
	// addressable regardless of its root, String when a string
	// index makes it unaddressable, None otherwise. Selectors,
	// indexes, dereferences, and parentheses propagate it;
	// every other shape resets it.
	addr_hop:     Address_Hop,
	// The constant came from a rune literal, which diagnostics
	// name `untyped rune` rather than `untyped integer`.
	rune_literal: bool,
	// A `^` misuse already reported on this value: an enclosing
	// `^` propagates an invalid type instead of reporting again.
	caret_misuse: bool,
	// A dereference of a type name already reported on this
	// value: an enclosing `^` reifies it to a `^`-prefixed
	// invalid type using the inner operand spelling. Every
	// other position treats the value as plain poisoned.
	deref_typename: bool,
	// The value is an invalid type with this rendering (such as
	// `^invalid type`): declarations, assignments, and call
	// arguments report the assign-a-type shape instead of
	// converting. Always rides with poisoned.
	invalid_text: string,
	// A constant-leading string concatenation already reported
	// at the whole binary: constant declarations skip the
	// invalid-declaration follow-on that would double-report
	// it. Always rides with poisoned.
	trailing_concat: bool,
	// The value evaluated from a type name: only declarations
	// consume it as an assign-a-type shape while every other
	// position keeps the established operand behavior.
	is_type: bool,
	// A clean `panic` or `unreachable` builtin call: statement
	// position marks divergence and `Diverge` completion from
	// it, while every value position ignores it and takes the
	// ordinary void-use path instead.
	diverging: bool,
	// A `size_of`, `align_of`, `len`, `cap`, `offset_of`,
	// `offset_of_by_string`, or `type_info_of` call naming this
	// builtin: bare statement and deferred uses report
	// result-use, while value positions ignore it and take the
	// constant or typed answer instead. Set on every
	// builtin-path answer except the `field = value` mixture
	// shape, which preempts it.
	query_builtin: string,
	// A failed call with binding failures (missing, unknown, or
	// duplicate arguments; overflows collapse separately to
	// undetermined): outer select checks stay silent while index,
	// unary, binary, and address positions still check against
	// the kept result type, and void uses stay silent while `&`
	// keeps its taken shape. Always rides with poisoned.
	call_binding_failed: bool,
}

// One addressability hop recorded while evaluating selectors,
// indexes, and dereferences for later `&` decisions.
Address_Hop :: enum {
	None,
	Pointer,
	String,
}

// Why one declared name cannot be addressed with `&`: procedure
// parameters live outside addressable memory, loop variables are
// per-iteration copies with opt-in pointer iteration notes, and
// anything unmarked is addressable. Missing marks answer None.
Address_Mark :: enum {
	None,
	Parameter,
	Loop_Plain,
	Loop_Iterable,
	Loop_Map,
	Loop_String,
}

// Generic procedure records align with declarations by index; unset
// entries keep today's unchecked call behavior.
@(private="package")
Check_State :: struct {
	artifact:    semantic.Artifact,
	retain_semantics: bool,
	scope:       semantic.Scope_ID,
	snapshot:    source.Snapshot,
	text:        string,
	tokens:      []parser.Input_Token,
	raw:         []lexer.Token,
	outline:     []syntax.Node,
	node_count:  int,
	workspace:   parser.Expression_Workspace,
	parsed:      Parsed_Unit,
	description: target.Description,
	allocator:   mem.Allocator,
	nodes:       []syntax.Node,
	active:      []syntax.Node,
	messages:    []diagnostic.Message,
	labels:      []diagnostic.Label,
	notes:       []string,
	pool:        []u8,
	msg_used:    int,
	lab_used:    int,
	note_used:   int,
	pool_used:   int,
	digits:      []u8,
	strings:     []u8,
	bool_type:   semantic.Type_ID,
	decls:       []Check_Decl,
	symbols:     []semantic.Symbol_ID,
	done:        []bool,
	map_key_settling: bool,
	foreign_headers_ready: bool,
	generics:    []Generic_Sig,
	groups:      []Group_Sig,
	// Effective `#bounds_check` policy for index, slice, and
	// range bounds: true unless an enclosing `#no_bounds_check`
	// wrapper disabled it. Saved and restored around each wrapper
	// walk, so siblings and outer scopes keep their own policy.
	bounds_checks: bool,
	// The current out-of-bounds array entry's first byte, scoped to
	// evaluation of that entry. A zero file disables precedence.
	array_extra_site: source.Span,
	array_extra_merge_notes: bool,
	dynamic_literals: bool,
	// Walk context: true while a called generic's body walks, so
	// `$N` placeholders skip instantiation-dependent findings.
	// Saved and restored around the walk like scope and active.
	generic_body: bool,
	// Const-value context: true while a `::` value evaluates, so
	// same-scope variables stay invisible like the reference
	// (constants evaluate before block variables) and lookup
	// falls through to outer scopes. Saved and restored around
	// the evaluation like scope and active.
	const_eval: bool,
	// Span filter: while an instantiated generic body walks, this
	// points at its record, whose reported spans suppress repeat
	// findings at already-reported spans. Nil outside those walks.
	// Saved and restored around nested walks.
	generic_record: ^Generic_Sig,
	const_values: map[semantic.Symbol_ID]semantic.Operand,
	// Checked library aliases are checker-owned until a semantic handoff
	// can preserve their dependencies.
	foreign_library_aliases: [dynamic]semantic.Symbol_ID,
	// Declared names `&` must reject: procedure parameters and
	// loop iteration variables by symbol, so shadowing locals
	// stay addressable. Nil until the first mark.
	unaddressable: map[semantic.Symbol_ID]Address_Mark,
	// Type-0 symbols whose absent type already reported: uses
	// conclude invalid instead of deferring, since no retry can
	// resolve them. Nil until the first mark.
	stubbed: map[semantic.Symbol_ID]bool,
	// Procedure types carrying an optional-result suffix tag.
	// Single-value uses take the first result instead of the
	// multi-result shapes; multi-value positions fan out
	// normally. Nil until the first mark.
	optional_procs: map[semantic.Type_ID]bool,
	// Optional-exit walk context: non-inline loop/switch/defer
	// depths maintained alongside the walker counts, inline-loop
	// depth for `#unroll` containment, the enclosing procedure's
	// result shape for `or_return`, and the active walker for
	// label resolution. Depths reset at nested-procedure
	// boundaries while results snapshot per procedure, mirroring
	// lookup past the nested members scope.
	or_loops:    int,
	or_switches: int,
	or_defers:   int,
	or_inline:   int,
	or_results:  Body_Results,
	or_walker:   ^Body_Walker,
	// Result-use policy: procedure symbols carrying
	// @(require_results), so bare/deferred calls report at the
	// call. Nil until the first mark.
	require_results: map[semantic.Symbol_ID]bool,
	// Minted `assert`, `panic`, `unreachable`, `ensure`, and
	// `unimplemented` procedure types for builtin-call checking:
	// void results with recorded defaults for the optional
	// parameters. Zero until the first builtin call mints them;
	// minted types live in the artifact with hidden parameter
	// scopes, so user lookup never sees them.
	assert_builtin:        semantic.Type_ID,
	panic_builtin:         semantic.Type_ID,
	unreachable_builtin:   semantic.Type_ID,
	ensure_builtin:        semantic.Type_ID,
	unimplemented_builtin: semantic.Type_ID,
	// Minted `^Type_Info` answer for `type_info_of` calls: a
	// hidden empty struct spelling `Type_Info` with a pointer to
	// it. Zero until the first call mints it; the struct lives
	// in a hidden scope, so user lookup never sees the name
	// while diagnostics still render it.
	type_info_ptr: semantic.Type_ID,
	// Minted `Context` answer for the implicit `context` value: a
	// hidden struct spelling `Context` with the runtime fields
	// (`allocator`, `temp_allocator`, `assertion_failure_proc`,
	// `logger`, `random_generator`, `user_ptr`, `user_index`,
	// `_internal`). Zero until the first in-procedure use mints
	// it; hidden nominals back the opaque field types while
	// diagnostics render their names. Scopes nest under the
	// minting scope, so user lookup never sees any of them.
	context_type: semantic.Type_ID,
	// Procedure-nesting depth for the implicit `context` value:
	// zero at file scope, pushed around every procedure body and
	// signature-default walk. `context_available` names whether
	// the innermost procedure carries one (only the default and
	// `odin` conventions do); saved and restored with the depth
	// so nested literals see their own convention.
	proc_depth:        int,
	context_available: bool,
	// Deprecation messages by procedure symbol for call-site
	// warnings. Nil until the first mark.
	deprecated: map[semantic.Symbol_ID]string,
	// Pending declaration inference note for `^` misuses: the
	// name and full value span stashed by an inferring
	// declaration before evaluating its value. Misuse findings
	// whose span matches attach the note; anything else ignores
	// the stash. Zero file means inactive.
	infer_name: string,
	infer_span: source.Span,
	// Direct `->` selector callee of the call currently
	// evaluating: that one selector checks like `.` while every
	// other `->` selector reports the outside-a-call shape.
	// Saved and restored around nested calls; zero means none.
	arrow_callee: syntax.Node_ID,
	// Contextual goal for one bare composite literal: the
	// enclosing declaration, assignment, return, call argument,
	// or composite entry sets the goal type around evaluating
	// that exact node; check_composite_expr consumes it for
	// typeless literals, nested entries restore the outer goal
	// around their own values, and anything else keeps the
	// missing-type shape. Zero goal or id means none.
	composite_goal: semantic.Type_ID,
	composite_goal_id: syntax.Node_ID,
	// The direct compound default being evaluated, if any. Empty fixed-array
	// defaults use their zero value; other literal positions keep their own rules.
	default_zero_span: source.Span,
	// A bare composite elaborating against an invalid left side
	// (another bare literal): the literal reports the invalid
	// shape instead of the missing-type shape. Binds the same
	// exact node as the goal id.
	composite_invalid_goal: bool,
	// Walk-validated matrix dimensions by matrix type span, letting
	// resolution stay pure while non-decimal dimensions evaluate
	// with diagnostics. Nil until the first matrix type; entries
	// live for one check_unit run. Freed with the pass.
	matrix_dims: Matrix_Dim_Cache,
	// File-scope conditional selection and foreign-region
	// collection: pending whens, foreign imports and blocks,
	// retained foreign parses, and names that may still be
	// selected. See file_select.odin.
	select: Select_State,
	error:       Check_Error,
	wire_messages: [CHECK_WIRE_MESSAGES]diagnostic.Message,
	wire_labels:   [CHECK_WIRE_LABELS]diagnostic.Label,
	wire_text:     [CHECK_WIRE_TEXT]u8,
}

// The provisional check-only target: 64-bit little-endian, matching the
// only reference behavior probed so far. This is an explicit default,
// never inferred from the host; target flags ride with later driver work.
@(require_results)
default_check_description :: proc() -> target.Description {
	return target.Description{pointer_bits = 64, byte_order = .Little}
}

// Completes the default description with explicit operating-system
// and architecture words for tool callers that resolved them from
// configuration. The driver never infers these itself; empty words
// keep the default, and unknown words mint no configuration names.
@(require_results)
check_description_for_host :: proc(operating_system, architecture: string) -> target.Description {
	description := default_check_description()
	description.operating_system = operating_system
	description.architecture = architecture
	return description
}

// Answers one outline node by id. Id 0 and out-of-range ids fail.
@(private="package", require_results)
check_at :: proc(nodes: []syntax.Node, id: syntax.Node_ID) -> (syntax.Node, bool) {
	if id == 0 || u64(id) > u64(len(nodes)) {
		return {}, false
	}
	return nodes[int(id) - 1], true
}

// Collects direct children in document order, answering a negative
// count when more children exist than fit.
@(private="package", require_results)
check_children :: proc(nodes: []syntax.Node, id: syntax.Node_ID, out: []syntax.Node_ID) -> int {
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

// Answers the source text of one node. Out-of-range spans fail.
@(private="package", require_results)
check_node_text :: proc(state: ^Check_State, node: syntax.Node) -> (string, bool) {
	if u64(node.span.end) > u64(len(state.text)) || node.span.start > node.span.end {
		return "", false
	}
	return state.text[node.span.start:node.span.end], true
}

// Classifies one file-level declaration: its operator form plus the
// single name and optional region children. Names and regions come
// from outline children; the form comes from the tokens between the
// last name and the declaration end.
@(private="package")
check_form :: proc(state: ^Check_State, id: syntax.Node_ID) -> (decl: Check_Decl, ok: bool) {
	return check_form_in(state, state.outline, id)
}

// Classifies one value declaration in an explicit tree (the outline
// or a taken `when` branch walk over it). Selection shares this so
// taken-branch declarations classify exactly like file-level ones.
@(private="package")
check_form_in :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> (decl: Check_Decl, ok: bool) {
	decl.node = id
	outline, outline_ok := check_at(nodes, id)
	if !outline_ok || outline.kind != .Value_Declaration {
		return {}, false
	}
	decl.decl_span = outline.span
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 {
		return {}, false
	}
	found_name := false
	name: syntax.Node
	type_region, value_region: syntax.Node
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return {}, false
		}
		#partial switch child.kind {
		case .Name:
			if found_name || decl.has_type || decl.has_value {
				return {}, false
			}
			name, found_name = child, true
		case .Type_Region:
			if decl.has_type || decl.has_value {
				return {}, false
			}
			type_region, decl.has_type = child, true
		case .Value_Region:
			if decl.has_value {
				return {}, false
			}
			value_region, decl.has_value = child, true
		case:
			return {}, false
		}
	}
	if !found_name {
		return {}, false
	}
	decl.name_span = name.span
	form := check_operator(state, outline, name)
	if form == .Unsupported {
		return {}, false
	}
	if (form == .Infer || form == .Constant) && (decl.has_type || !decl.has_value) {
		return {}, false
	}
	if form == .Typed {
		if !decl.has_type {
			return {}, false
		}
		if !decl.has_value {
			form = .Zero
		} else if check_const_colon(state, type_region.tokens, value_region.tokens) {
			form = .Constant
		}
	}
	name_text, name_ok := check_node_text(state, name)
	if !name_ok {
		return {}, false
	}
	decl.name = name_text
	decl.form = form
	decl.type_range = type_region.tokens
	decl.value_range = value_region.tokens
	decl.value_span = value_region.span
	return decl, true
}

// Records one concluded constant's value for later uses: the
// declared type for typed constants, zero for untyped ones (which
// stay untyped at every use, matching the reference). Symbols are
// unique per declaration, so shadowing needs no invalidation: lookup
// always returns the innermost symbol with its own entry. Records
// only when the declaration itself reported nothing.
@(private="package")
check_record_const :: proc(state: ^Check_State, symbol: semantic.Symbol_ID, type: semantic.Type_ID, constant: semantic.Constant_ID) {
	if symbol == 0 || constant == 0 {
		return
	}
	if state.const_values == nil {
		state.const_values = make(map[semantic.Symbol_ID]semantic.Operand, 64, state.allocator)
		if state.const_values == nil {
			state.error = .Capacity
			return
		}
	}
	recorded_type := type
	if recorded_type == 0 {
		info, info_error := semantic.constant_info(state.artifact, constant)
		if info_error != .None { state.error = .Artifact_Failure; return }
		if info.kind == .Array { recorded_type = info.type }
	}
	state.const_values[symbol] = semantic.Operand{type = recorded_type, constant = constant}
}

// Answers the named procedure when a value root is a bare identifier
// resolving to one in scope.
@(private="package", require_results)
check_proc_symbol :: proc(state: ^Check_State, root: syntax.Node_ID, local_constant := false) -> (symbol: semantic.Symbol_ID, ok: bool) {
	node, node_ok := check_at(state.active, root)
	if !node_ok || node.kind != .Identifier_Expression {
		return 0, false
	}
	name, text_ok := check_node_text(state, node)
	if !text_ok || len(name) == 0 {
		return 0, false
	}
	found, lookup_error := semantic.lookup_name(state.artifact, state.scope, name)
	if lookup_error != .None || found == 0 {
		return 0, false
	}
	if local_constant {
		saved_const := state.const_eval
		state.const_eval = true
		skipped, _, skip_ok := check_skip_block_var(state, found, name)
		state.const_eval = saved_const
		if !skip_ok {state.error = .Artifact_Failure; return 0, false}
		found = skipped
		if found == 0 {return 0, false}
	}
	kind, kind_error := semantic.symbol_kind(state.artifact, found)
	if kind_error != .None {
		return 0, false
	}
	if kind != .Procedure {
		return 0, false
	}
	return found, true
}

// Reports whether a colon token separates a typed declaration's type
// and value regions: `X: T : V` binds a typed constant, while
// `x: T = v` binds a variable. Only the gap between the regions is
// scanned, so colons inside compound types never match.
@(private="package", require_results)
check_const_colon :: proc(state: ^Check_State, type_range, value_range: syntax.Token_Range) -> bool {
	start := int(type_range.end)
	end := int(value_range.start)
	if start < 0 || end > len(state.tokens) || start >= end {
		return false
	}
	for i in start..<end {
		if state.tokens[i].kind == .Colon {
			return true
		}
	}
	return false
}

// Reads the declaration operator from the tokens after the last name:
// adjacent `Colon Assign` infers, adjacent `Colon Colon` fixes a
// constant, and a bare leading `Colon` takes an explicit type (with or
// without a value; the regions decide, promoting a type/value
// separating colon to a typed constant). A leading `Assign` is an
// assignment, not a declaration.
@(private="package", require_results)
check_operator :: proc(state: ^Check_State, decl, name: syntax.Node) -> Check_Form {
	at := int(name.tokens.end)
	end := int(decl.tokens.end)
	if at >= end || end > len(state.tokens) {
		return .Unsupported
	}
	#partial switch state.tokens[at].kind {
	case .Colon:
		if at + 1 >= end {
			return .Unsupported
		}
		#partial switch state.tokens[at + 1].kind {
		case .Assign:
			return .Infer
		case .Colon:
			return .Constant
		}
		return .Typed
	case .Assign:
		return .Unsupported
	}
	return .Unsupported
}

// Maps written operator text to a binary operation. Anything else,
// including ranges and dereferences, stays unsupported.
@(private="package", require_results)
check_binary_op :: proc(text: string) -> (semantic.Binary_Op, bool) {
	switch text {
	case "+":
		return .Add, true
	case "-":
		return .Sub, true
	case "*":
		return .Mul, true
	case "/":
		return .Quo, true
	case "%":
		return .Rem, true
	case "&":
		return .Bit_And, true
	case "|":
		return .Bit_Or, true
	case "~":
		return .Bit_Xor, true
	case "&~":
		return .And_Not, true
	case "<<":
		return .Shl, true
	case ">>":
		return .Shr, true
	case "&&":
		return .And, true
	case "||":
		return .Or, true
	case "==":
		return .Eq, true
	case "!=":
		return .Ne, true
	case "<":
		return .Lt, true
	case "<=":
		return .Le, true
	case ">":
		return .Gt, true
	case ">=":
		return .Ge, true
	}
	return .Invalid, false
}

// Answers one constant-zero integer operand for an already-reported
// slice bound, so order checking still sees the reference recovery
// value. Answers false when the artifact cannot mint the constant.
@(private="package")
check_zero_bound :: proc(state: ^Check_State) -> (semantic.Operand, bool) {
	index, index_error := semantic.artifact_integer(state.artifact, true, 0)
	if index_error != .None || index == 0 {
		return {}, false
	}
	id, constant_error := semantic.artifact_constant_integer(state.artifact, 0, "0")
	if constant_error != .None || id == 0 {
		return {}, false
	}
	return semantic.Operand{type = index, constant = id}, true
}

// Answers whether one binary operation compares its sides, which
// take the call shape, rather than combining them, which takes
// the compound value-use shape.
@(private="package", require_results)
check_binary_is_comparison :: proc(op: semantic.Binary_Op) -> bool {
	#partial switch op {
	case .Eq, .Ne, .Lt, .Le, .Gt, .Ge:
		return true
	case:
		return false
	}
}

// Maps written operator text to a unary operation. Dereference keeps
// its selection meaning and stays unsupported.
@(private="package", require_results)
check_unary_op :: proc(text: string) -> (semantic.Unary_Op, bool) {
	switch text {
	case "+":
		return .Pos, true
	case "-":
		return .Neg, true
	case "!":
		return .Not, true
	case "~":
		return .Complement, true
	}
	return .Invalid, false
}

// Renders the folded constant the way diagnostics name it: numbers
// through the shared truncation rendering, booleans verbatim, strings
// quoted. Anything else reuses the source spelling by answering empty.
@(private="package")
check_folded :: proc(state: ^Check_State, id: semantic.Constant_ID) -> string {
	info, info_error := semantic.constant_info(state.artifact, id)
	if info_error != .None {
		return ""
	}
	text, text_error := semantic.constant_text(state.artifact, id)
	if text_error != .None {
		return ""
	}
	// Numbers render into the string buffer and quoted strings into
	// the digit buffer: each direction leaves the other's scratch
	// untouched, and only one folded spelling is live at a time.
	switch info.kind {
	case .Integer, .Rational:
		rendered, render_error := semantic.const_render_truncation(text, state.strings)
		if render_error != .None {
			return ""
		}
		return rendered
	case .Boolean:
		return text
	case .String:
		if u64(len(text)) + 2 > u64(len(state.digits)) {
			return ""
		}
		state.digits[0] = '"'
		copy(state.digits[1:], text)
		state.digits[len(text) + 1] = '"'
		return string(state.digits[:len(text) + 2])
	case .Empty, .Float_Bits, .Array, .Nil:
		return ""
	}
	return ""
}

// Copies one wire finding batch into the caller pools. Counts consumed
// labels from the messages themselves; any pool shortfall aborts the
// pass instead of truncating a finding.
@(private="package")
check_drain :: proc(state: ^Check_State, count: int) -> bool {
	for i in 0..<count {
		wire := state.wire_messages[i]
		if wire.severity == .Error && check_array_extra_same_start(state, wire.primary) {
			if state.array_extra_merge_notes && !check_array_extra_append_notes(state, wire.notes) {return false}
			continue
		}
		if state.generic_record != nil && generic_span_reported(state.generic_record, wire.primary) {
			continue
		}
		if state.msg_used >= len(state.messages) {
			state.error = .Capacity
			return false
		}
		text, text_ok := check_pool_copy(state, wire.message)
		if !text_ok {
			state.error = .Capacity
			return false
		}
		if state.lab_used + len(wire.labels) > len(state.labels) {
			state.error = .Capacity
			return false
		}
		first := state.lab_used
		for label in wire.labels {
			label_text, label_ok := check_pool_copy(state, label.message)
			if !label_ok {
				state.error = .Capacity
				return false
			}
			state.labels[state.lab_used] = diagnostic.Label{label.span, label_text}
			state.lab_used += 1
		}
		if state.note_used + len(wire.notes) > len(state.notes) {
			state.error = .Capacity
			return false
		}
		first_note := state.note_used
		for note in wire.notes {
			note_text, note_ok := check_pool_copy(state, note)
			if !note_ok {
				state.error = .Capacity
				return false
			}
			state.notes[state.note_used] = note_text
			state.note_used += 1
		}
		help_text, help_ok := check_pool_copy(state, wire.help)
		if !help_ok {
			state.error = .Capacity
			return false
		}
		state.messages[state.msg_used] = diagnostic.Message{wire.code, wire.severity, wire.primary, text, state.labels[first:state.lab_used], state.notes[first_note:state.note_used], help_text}
		state.msg_used += 1
	}
	return true
}

// Reports whether a checker batch carries an error finding or a
// construction failure. Warnings drain through while keeping the
// evaluated value; errors poison it so cascades never double-report.
@(private="package")
check_error_reported :: proc(state: ^Check_State, count: int) -> bool {
	for i in 0..<count {
		if state.wire_messages[i].severity == .Error {
			return true
		}
	}
	return false
}

// Copies one string into the caller text pool. Empty strings answer
// without consuming pool space.
@(private="package", require_results)
check_pool_copy :: proc(state: ^Check_State, text: string) -> (string, bool) {
	if len(text) == 0 {
		return "", true
	}
	if u64(state.pool_used) + u64(len(text)) > u64(len(state.pool)) {
		return "", false
	}
	at := state.pool_used
	copy(state.pool[at:], text)
	state.pool_used += len(text)
	return string(state.pool[at:state.pool_used]), true
}

// Renders one rune value as canonical decimal digits.
@(private="package", require_results)
check_rune_digits :: proc(value: rune, out: []u8) -> (string, bool) {
	if value < 0 {
		return "", false
	}
	width := 1
	scaled := u64(value)
	for scaled >= 10 {
		width += 1
		scaled /= 10
	}
	if width > len(out) {
		return "", false
	}
	rest := u64(value)
	for i := width - 1; i >= 0; i -= 1 {
		out[i] = '0' + u8(rest % 10)
		rest /= 10
	}
	return string(out[:width]), true
}

// Evaluates one integer or float leaf into an untyped constant. The
// canonical text renders into the string buffer, which the artifact
// copies into its own pool before anything else reuses the scratch.
@(private="package")
check_number :: proc(state: ^Check_State, token: lexer.Token, integer: bool, spelling: string, scratch: mem.Allocator) -> Check_Value {
	decoded, decode_error := literal.decode_number(state.snapshot, token, state.digits)
	if decode_error != .None || decoded.has_errors {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if decoded.number.imaginary != .None {
		return {ok = false}
	}
	canonical := ""
	if integer {
		if decoded.number.kind != .Integer {
			return {ok = false}
		}
		text, text_error := semantic.const_integer_from_parts(decoded.number.base, decoded.number.digits, false, state.strings, scratch)
		if text_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		canonical = text
	} else {
		if decoded.number.kind != .Decimal {
			return {ok = false}
		}
		text, text_error := semantic.const_rational_from_parts(decoded.number.digits, decoded.number.fraction_digits, decoded.number.exponent_negative, decoded.number.exponent_digits, false, state.strings, scratch)
		if text_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		if len(text) > 0 && decoded.number.fraction_digits > 0 && semantic.const_is_integer(text) {
			// A whole-valued decimal literal (`3.0`, `1.5e3`) keeps its
			// float domain with a unit denominator; dotless forms
			// (`1e3`) stay integers, matching the reference domains.
			paired, paired_ok := semantic.const_unit_pair(text, scratch)
			if !paired_ok {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			text = paired
		}
		canonical = text
	}
	id: semantic.Constant_ID
	constant_error: semantic.Error
	if integer || semantic.const_is_integer(canonical) {
		id, constant_error = semantic.artifact_constant_integer(state.artifact, 0, canonical)
	} else {
		id, constant_error = semantic.artifact_constant_rational(state.artifact, 0, canonical)
	}
	if constant_error != .None || id == 0 {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	folded := check_folded(state, id)
	return Check_Value{operand = {constant = id}, spelling = spelling, folded = folded, ok = true}
}

// Evaluates one string or rune leaf. Strings keep decoded bytes with a
// quoted folded spelling; runes name their codepoint as an integer.
@(private="package")
check_text_leaf :: proc(state: ^Check_State, token: lexer.Token, is_rune: bool, spelling: string) -> Check_Value {
	decoded, decode_error := literal.decode_text(state.snapshot, token, state.strings)
	if decode_error != .None || decoded.has_errors {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if is_rune {
		digits, digits_ok := check_rune_digits(decoded.rune_value, state.digits)
		if !digits_ok {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		id, constant_error := semantic.artifact_constant_integer(state.artifact, 0, digits)
		if constant_error != .None || id == 0 {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		return Check_Value{operand = {constant = id}, spelling = spelling, folded = spelling, ok = true, rune_literal = true}
	}
	id, constant_error := semantic.artifact_constant_string(state.artifact, 0, string(state.strings[:decoded.byte_count]))
	if constant_error != .None || id == 0 {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	return Check_Value{operand = {constant = id}, spelling = spelling, folded = check_folded(state, id), ok = true}
}

// Skips one same-scope variable while a constant value evaluates:
// the reference evaluates constants before block variables, so a
// typed variable bound in the starting scope stays invisible and
// lookup falls through to outer scopes. Concluded constants,
// hoisted-but-untyped names, and outer declarations resolve
// normally. Answers the visible symbol with the scope whose chain
// produced it (zero symbol with the parent scope when nothing
// binds outward); failure answers false so the caller fails
// the evaluation.
@(private="package", require_results)
check_skip_block_var :: proc(state: ^Check_State, found: semantic.Symbol_ID, name: string) -> (semantic.Symbol_ID, semantic.Scope_ID, bool) {
	if !state.const_eval || found == 0 {
		return found, state.scope, true
	}
	own, scope_error := semantic.symbol_scope(state.artifact, found)
	if scope_error != .None {
		return 0, 0, false
	}
	if own != state.scope {
		return found, state.scope, true
	}
	kind, kind_error := semantic.symbol_kind(state.artifact, found)
	if kind_error != .None {
		return 0, 0, false
	}
	if kind != .Variable {
		return found, state.scope, true
	}
	type, type_error := semantic.symbol_type(state.artifact, found)
	if type_error != .None {
		return 0, 0, false
	}
	if type == 0 {
		return found, state.scope, true
	}
	parent, parent_error := semantic.scope_parent(state.artifact, state.scope)
	if parent_error != .None || parent == 0 {
		return 0, 0, false
	}
	next, lookup_error := semantic.lookup_name(state.artifact, parent, name)
	if lookup_error == .Unresolved || (lookup_error == .None && next == 0) {
		return 0, parent, true
	}
	if lookup_error != .None {
		return 0, 0, false
	}
	return next, parent, true
}

// Evaluates one identifier: visible names resolve before the builtin
// boolean constants and the nil value.
// Unresolvable names report and poison
// the value; declared-but-untyped names defer to a later pass without
// emitting, so retries never duplicate findings.
@(private="package")
check_ident :: proc(state: ^Check_State, node: syntax.Node, spelling: string) -> Check_Value {
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	// The implicit `context` value never declares: procedures with
	// the default or `odin` convention answer the hidden `Context`
	// type, while file scope and every other convention report.
	// Selectors, calls, and conversions flow through the ordinary
	// entries from the answered operand.
	if text == "context" {
		if state.proc_depth == 0 || !state.context_available {
			if !check_report_context(state, node.span, false) {
				return {ok = false}
			}
			return Check_Value{spelling = spelling, name = text, poisoned = true, ok = true}
		}
		context_type, context_ok := check_mint_context(state)
		if !context_ok {
			return {ok = false}
		}
		return Check_Value{operand = {type = context_type}, spelling = spelling, name = text, ok = true}
	}
	found, lookup_error := semantic.lookup_name(state.artifact, state.scope, text)
	use_scope := state.scope
	if lookup_error == .None && found != 0 {
		skipped, skip_scope, skip_ok := check_skip_block_var(state, found, text)
		if !skip_ok {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		found, use_scope = skipped, skip_scope
	}
	if lookup_error != .None && lookup_error != .Unresolved {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if check_foreign_library_use(state, use_scope, text, node.span, found) {
		if state.error != .None {return {ok = false}}
		return Check_Value{spelling = spelling, name = text, poisoned = true, ok = true}
	}
	if lookup_error == .Unresolved || (lookup_error == .None && found == 0) {
		// Names that conditional selection may still declare
		// defer instead of reporting: the settled pass reports
		// the survivors. Declared names never reach here, so
		// user shadowing keeps working.
		if check_select_pending(state, text) {
			return Check_Value{spelling = spelling, name = text, deferred = true, ok = true}
		}
		if text == "nil" {
			return Check_Value{spelling = spelling, is_nil = true, ok = true}
		}
		if text == "true" || text == "false" {
			id, constant_error := semantic.artifact_constant_boolean(state.artifact, 0, text)
			if constant_error != .None || id == 0 {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			return Check_Value{operand = {constant = id}, spelling = spelling, folded = text, ok = true}
		}
		// Configuration names resolve through the injected
		// target description when no declaration shadows them.
		if config, config_ok := check_config_value(state, text, spelling); config_ok {
			return config
		}
		// Builtin type names in value position behave like
		// declared type names: they answer the type marked
		// `is_type` so type positions (composite heads and
		// annotations resolved elsewhere) proceed while
		// declarations report the assign-a-type shape. The
		// lookup already failed, so this runs on error paths
		// only; anything else keeps the undeclared path below.
		builtin_resolver := Resolver{artifact = state.artifact}
		if builtin, builtin_ok := resolve_builtin(&builtin_resolver, text); builtin_ok {
			return Check_Value{operand = {type = builtin}, spelling = spelling, name = text, ok = true, is_type = true}
		}
		used, use_diagnostics, use_error := semantic.check_use(state.artifact, use_scope, text, node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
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
		return Check_Value{spelling = spelling, name = text, poisoned = true, ok = true}
	}
	if lookup_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if stored, stored_ok := state.const_values[found]; stored_ok {
		return Check_Value{operand = stored, spelling = spelling, folded = check_folded(state, stored.constant), name = text, ok = true}
	}
	type, type_error := semantic.symbol_type(state.artifact, found)
	if type_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	// A type name in value position stays a usable operand for
	// type positions (composite types, annotations resolved
	// elsewhere) but marks itself, so declarations can report
	// the assign-a-type shape while aliases resolve earlier.
	if type != 0 {
		kind, kind_error := semantic.symbol_kind(state.artifact, found)
		if kind_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		if kind == .Type_Name {
			return Check_Value{operand = {type = type}, spelling = spelling, name = text, ok = true, is_type = true}
		}
	}
	if type == 0 {
		if state.stubbed != nil {
			if _, marked := state.stubbed[found]; marked {
				return Check_Value{spelling = spelling, name = text, poisoned = true, ok = true}
			}
		}
		// A constant value using a concluded-but-invalid constant
		// concludes invalid instead of deferring: no retry can
		// repair it, and the declaration checker reports the
		// invalid-declaration shape at the use. Hoisted-but-
		// unevaluated names stay untyped variables and keep
		// deferring for retry.
		if state.const_eval {
			kind, kind_error := semantic.symbol_kind(state.artifact, found)
			if kind_error != .None {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			if kind == .Constant {
				if _, recorded := state.const_values[found]; !recorded {
					if (text == "true" || text == "false" || text == "nil") && body_forward_constant_use(state, found, text, node.span) {
						return Check_Value{spelling = spelling, name = text, deferred = true, ok = true}
					}
					return Check_Value{spelling = spelling, name = text, poisoned = true, ok = true}
				}
			}
		}
		return Check_Value{spelling = spelling, name = text, deferred = true, ok = true}
	}
	return Check_Value{operand = {type = type}, spelling = spelling, name = text, ok = true}
}

// Collects the non-operator children of one expression node, failing
// shapes that carry more than fit.
@(private="package")
check_operands :: proc(state: ^Check_State, id: syntax.Node_ID, out: []syntax.Node_ID) -> int {
	count := 0
	for node, i in state.active {
		if node.parent != id {
			continue
		}
		if node.kind == .Operator {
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

// Answers the single operator child of one expression node.
@(private="package")
check_operator_child :: proc(state: ^Check_State, id: syntax.Node_ID) -> (syntax.Node, bool) {
	for node in state.active {
		if node.parent != id || node.kind != .Operator {
			continue
		}
		return node, true
	}
	return {}, false
}

// Answers one callee's result count for value-list expansion.
// Query failures stay silent with no count.
@(private="package", require_results)
check_call_result_count :: proc(state: ^Check_State, callee: semantic.Type_ID) -> (results: int, ok: bool) {
	made, count_error := semantic.proc_result_count(state.artifact, callee)
	if count_error != .None {
		return 0, false
	}
	return made, true
}

// Reports one fresh void call used where a value is required.
@(private="package")
check_report_void_use :: proc(state: ^Check_State, span: source.Span, spelling: string) -> bool {
	found, call_error := semantic.check_call_result_use(state.artifact, span, spelling, 0, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if call_error == .Exhausted {
		state.error = .Capacity
		return false
	}
	if call_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	return check_drain(state, found)
}

// Reports one fresh void call used as a compound-assignment value
// or an index.
@(private="package")
check_report_compound_use :: proc(state: ^Check_State, span: source.Span, spelling: string) -> bool {
	found, call_error := semantic.check_void_compound_use(state.artifact, span, spelling, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if call_error == .Exhausted {
		state.error = .Capacity
		return false
	}
	if call_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	return check_drain(state, found)
}

// Reports one fresh multi-result call used where one value is
// required.
@(private="package")
check_report_multi_use :: proc(state: ^Check_State, span: source.Span, spelling: string, count: int) -> bool {
	found, call_error := semantic.check_call_result_use(state.artifact, span, spelling, count, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if call_error == .Exhausted {
		state.error = .Capacity
		return false
	}
	if call_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	return check_drain(state, found)
}

// One fanned-out list entry: the operand with its source spelling
// and already-reported state. Spans stay per source value with the
// caller so expansion siblings share one span.
Expanded_Entry :: struct {
	operand:  semantic.Operand,
	spelling: string,
	folded:   string,
	name:     string,
	poisoned: bool,
	structural_failure: bool,
	is_nil:   bool,
	// Invalid-type rendering carried toward declarations,
	// assignments, and call arguments. Empty for valid values.
	invalid_text: string,
	// The entry evaluated from a type name: declarations
	// report the assign-a-type shape while every other
	// position keeps the established behavior.
	is_type: bool,
	addressable: bool,
}

// Answers one evaluated value's list width: multi-result calls fan
// out per result, everything else takes one position.
@(private="package", require_results)
check_expansion_width :: proc(state: ^Check_State, value: Check_Value) -> int {
	if value.call_proc == 0 && value.assert_second == 0 {
		return 1
	}
	if value.assert_second != 0 {
		return 2
	}
	count, count_ok := check_call_result_count(state, value.call_proc)
	if !count_ok || count <= 1 {
		return 1
	}
	return count
}

// Fills one evaluated value's list entries, reporting fresh void
// uses. Multi-result calls fan out to one entry per result type in
// order; voids collapse to one already-reported dummy; anything
// else passes through unchanged, including unevaluated values,
// which count as already reported. Site-poisoned entries (return
// and call-argument positions) arrive already reported when their
// call failed; declaration positions check first uses. Answers the
// filled count with false only on tool failure.
@(private="package")
check_expand_value :: proc(state: ^Check_State, value: Check_Value, span: source.Span, site_poison: bool, scratch: mem.Allocator, out: []Expanded_Entry) -> (filled: int, ok: bool) {
	if !value.ok {
		if len(out) < 1 {
			return 0, false
		}
		out[0] = Expanded_Entry{spelling = value.spelling, poisoned = true}
		return 1, true
	}
	// Folded spellings alias the volatile digit/string buffers, so
	// later literal decoding would clobber them; callers trial and
	// recheck after expansion, so entries own a scratch copy like
	// the named-argument path.
	live := value.folded
	if len(live) > 0 {
		held := make([]u8, len(live), scratch)
		if held == nil {
			state.error = .Capacity
			return 0, false
		}
		copy(held, live)
		live = string(held)
	}
	if value.call_proc == 0 && value.assert_second == 0 {
		if len(out) < 1 {
			return 0, false
		}
		out[0] = Expanded_Entry{operand = value.operand, spelling = value.spelling, folded = live, name = value.name, poisoned = value.poisoned, structural_failure = value.structural_failure, is_nil = value.is_nil, invalid_text = value.invalid_text, is_type = value.is_type}
		return 1, true
	}
	if value.assert_second != 0 && value.call_proc == 0 {
		if len(out) < 2 {
			return 0, false
		}
		out[0] = Expanded_Entry{operand = value.operand, spelling = value.spelling, folded = live, name = value.name, poisoned = value.poisoned, structural_failure = value.structural_failure, is_nil = value.is_nil, invalid_text = value.invalid_text, is_type = value.is_type}
		out[1] = Expanded_Entry{operand = semantic.Operand{type = value.assert_second}, spelling = value.spelling}
		return 2, true
	}
	count, count_ok := check_call_result_count(state, value.call_proc)
	if !count_ok {
		return 0, false
	}
	if count <= 1 {
		if len(out) < 1 {
			return 0, false
		}
		if count == 0 {
			if !value.gated && !value.call_binding_failed {
				if !check_report_void_use(state, span, value.spelling) {
					return 0, false
				}
			}
			out[0] = Expanded_Entry{spelling = value.spelling, poisoned = true}
			return 1, true
		}
		out[0] = Expanded_Entry{operand = value.operand, spelling = value.spelling, folded = live, name = value.name, poisoned = value.poisoned, structural_failure = value.structural_failure, is_nil = value.is_nil}
		return 1, true
	}
	if len(out) < count {
		return 0, false
	}
	types := make([]semantic.Type_ID, count, scratch)
	if types == nil {
		state.error = .Capacity
		return 0, false
	}
	filled_count, fill_error := semantic.proc_result_types(state.artifact, value.call_proc, types)
	if fill_error != .None || filled_count != count {
		return 0, false
	}
	for i in 0..<count {
		out[i] = Expanded_Entry{operand = semantic.Operand{type = types[i]}, spelling = value.spelling, poisoned = value.gated || (site_poison && value.poisoned)}
	}
	return count, true
}

// Gates one call value in a single-value position: fresh voids and
// multi-result calls report, and the value arrives gated so later
// positions never re-report. Optional-result calls take their
// first result instead. Anything else passes through.
// Answers false only on tool failure.
@(private="package")
check_gate_call_value :: proc(state: ^Check_State, value: ^Check_Value, span: source.Span) -> bool {
	if value.call_proc == 0 || value.gated || len(value.spelling) == 0 {
		return true
	}
	if check_optional_call(state, value^) {
		if first, first_ok := check_optional_first(state, value^); first_ok {
			value.operand = first
			value.call_proc = 0
			return true
		}
		return true
	}
	count, count_ok := check_call_result_count(state, value.call_proc)
	if !count_ok {
		return true
	}
	// Binding-failed calls keep their call shape but stay silent
	// in value positions: the binding error stands alone while
	// `&` and assignment counting still see the call. Mark gated
	// so later positions never re-report.
	if count == 0 {
		if !value.call_binding_failed {
			if !check_report_void_use(state, span, value.spelling) {
				return false
			}
		}
	} else if count > 1 {
		if !value.call_binding_failed {
			if !check_report_multi_use(state, span, value.spelling, count) {
				return false
			}
		}
	} else {
		return true
	}
	value.gated = true
	return true
}

// Answers whether one value is a multi-result call. Query
// failures answer single to keep lists moving silently.
@(private="package", require_results)
check_is_multi_call :: proc(state: ^Check_State, value: Check_Value) -> bool {
	if value.call_proc == 0 {
		return false
	}
	count, count_ok := check_call_result_count(state, value.call_proc)
	return count_ok && count > 1
}

// Answers one operator application whose side already reported:
// a left multi-result call keeps its arity so later positions
// still count, and anything else answers one poisoned position
// so already-reported sides stay silent downstream. The answer
// carries no operand: side types describe the failed operands,
// never the abandoned application.
@(private="package")
check_propagate_gated :: proc(state: ^Check_State, left, right: Check_Value, spelling: string) -> Check_Value {
	if check_is_multi_call(state, left) {
		return Check_Value{spelling = spelling, ok = true, call_proc = left.call_proc, gated = true}
	}
	return Check_Value{spelling = spelling, poisoned = true, ok = true}
}

// Folds one semantic reporter outcome into control flow: capacity
// and artifact failures latch tool state, and anything else drains
// reported findings.
@(private="package")
check_reported :: proc(state: ^Check_State, found: int, call_error: semantic.Error) -> bool {
	if call_error == .Exhausted {
		state.error = .Capacity
		return false
	}
	if call_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	return check_drain(state, found)
}

// Gates one call value in a compound-style single-value position
// (indices, slice bounds, range bounds): fresh voids take the
// value-use shape and fresh multi-result calls the N-valued shape.
// Optional-result calls take their first result instead.
// Anything else passes through. Answers false only on tool
// failure.
@(private="package")
check_gate_compound_value :: proc(state: ^Check_State, value: ^Check_Value, span: source.Span) -> bool {
	if value.call_proc == 0 || value.gated || len(value.spelling) == 0 {
		return true
	}
	if check_optional_call(state, value^) {
		if first, first_ok := check_optional_first(state, value^); first_ok {
			value.operand = first
			value.call_proc = 0
			return true
		}
		return true
	}
	count, count_ok := check_call_result_count(state, value.call_proc)
	if !count_ok {
		return true
	}
	// Binding-failed calls stay silent in compound positions too.
	if count == 0 {
		if !value.call_binding_failed {
			found, call_error := semantic.check_void_compound_use(state.artifact, span, value.spelling, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, found, call_error) {
				return false
			}
		}
	} else if count > 1 {
		if !value.call_binding_failed {
			if !check_report_multi_use(state, span, value.spelling, count) {
				return false
			}
		}
	} else {
		return true
	}
	value.gated = true
	return true
}

// Reports one fresh void call used as a unary operand.
@(private="package")
check_report_void_unary :: proc(state: ^Check_State, span: source.Span, spelling: string) -> bool {
	found, call_error := semantic.check_void_unary_use(state.artifact, span, spelling, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if call_error == .Exhausted {
		state.error = .Capacity
		return false
	}
	if call_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	return check_drain(state, found)
}

// Reports one fresh multi-result call used as a unary operand,
// spelling the operator and the call.
@(private="package")
check_report_unary_call :: proc(state: ^Check_State, op, spelling: string, span: source.Span) -> bool {
	found, call_error := semantic.check_unary_call_operand(op, spelling, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if call_error == .Exhausted {
		state.error = .Capacity
		return false
	}
	if call_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	return check_drain(state, found)
}

// Reports whether one diagnosed binary failure is a
// constant-leading string concatenation: a string constant on
// the left with a non-constant string on the right, which the
// reference locates at the whole binary with no follow-on.
// Anything else (including query failures) answers false, so
// callers keep the established shapes.
@(private="package", require_results)
check_trailing_concat :: proc(state: ^Check_State, op: semantic.Binary_Op, lhs, rhs: Check_Value, diagnostics: int) -> bool {
	if op != .Add || diagnostics <= 0 {
		return false
	}
	if lhs.operand.constant == 0 || rhs.operand.constant != 0 || rhs.operand.type == 0 {
		return false
	}
	const_info, const_error := semantic.constant_info(state.artifact, lhs.operand.constant)
	if const_error != .None || const_info.kind != .String {
		return false
	}
	type_info, type_error := semantic.type_info(state.artifact, rhs.operand.type)
	if type_error != .None || type_info.kind != .String {
		return false
	}
	return true
}

// Evaluates one binary expression. Deferred or poisoned sides propagate
// without invoking the checker, so retries stay silent and poisoned
// cascades never double-report. Other checker failures poison the
// result after draining what they reported.
@(private="package")
check_apply_binary :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, spelling: string, scratch: mem.Allocator) -> Check_Value {
	sides: [2]syntax.Node_ID
	if check_operands(state, id, sides[:]) != 2 {
		return {ok = false}
	}
	operator, operator_ok := check_operator_child(state, id)
	if !operator_ok {
		return {ok = false}
	}
	op_text, op_ok := check_node_text(state, operator)
	if !op_ok {
		return {ok = false}
	}
	op, op_mapped := check_binary_op(op_text)
	constant_modulo := op_text == "%%"
	if !op_mapped {
		if !constant_modulo || !body_pure_integer_expression(state, state.active, sides[0], 0) || !body_pure_integer_expression(state, state.active, sides[1], 0) {return {ok = false}}
		op = .Rem
	}
	// A bare composite on the right elaborates against the left
	// side's typed value (`x == {1, 2, 3}` checks the literal
	// toward `x`), while untyped left sides keep the missing-type
	// shape; a bare left side never takes the right side's type.
	// Sides evaluate in written order. A bare right side after a
	// bare left takes the invalid-type shape, matching the
	// reference's positional elaboration.
	_, lhs_bare := composite_bare_list(state.active, sides[0])
	_, rhs_bare := composite_bare_list(state.active, sides[1])
	lhs := check_eval(state, sides[0], scratch)
	if state.error != .None {
		return {ok = false}
	}
	rhs := Check_Value{}
	if rhs_bare {
		if lhs.ok && !lhs.deferred && !lhs.poisoned && lhs.operand.type != 0 {
			rhs = check_eval_goal(state, state.active, sides[1], lhs.operand.type, scratch)
		} else if lhs_bare && lhs.ok && !lhs.deferred {
			saved_goal, saved_id := state.composite_goal, state.composite_goal_id
			saved_invalid := state.composite_invalid_goal
			state.composite_goal, state.composite_goal_id = 0, sides[1]
			state.composite_invalid_goal = true
			rhs = check_eval(state, sides[1], scratch)
			state.composite_goal, state.composite_goal_id = saved_goal, saved_id
			state.composite_invalid_goal = saved_invalid
		} else {
			rhs = check_eval(state, sides[1], scratch)
		}
	} else {
		rhs = check_eval(state, sides[1], scratch)
	}
	if state.error != .None {
		return {ok = false}
	}
	if !lhs.ok || !rhs.ok {
		return {ok = false}
	}
	if lhs.deferred || rhs.deferred {
		return Check_Value{spelling = spelling, deferred = true, ok = true}
	}
	left_node, left_ok := check_at(state.active, sides[0])
	right_node, right_ok := check_at(state.active, sides[1])
	if !left_ok || !right_ok {
		return {ok = false}
	}
	// A `^`-invalid operand makes the operation ambiguous: the
	// reference reports the operand's own spelling where it stands
	// and never applies the operator. Equality keeps the short
	// form; every other operator keeps the ambiguous tail. The
	// outlet stays plain poisoned so declarations conclude
	// silently, matching the reference.
	if len(lhs.invalid_text) > 0 || len(rhs.invalid_text) > 0 {
		if !check_report_binary_invalid(state, op, left_node, right_node, lhs, rhs) {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	if check_binary_is_comparison(op) {
		if !check_gate_call_value(state, &lhs, left_node.span) {
			return {ok = false}
		}
		if !check_gate_call_value(state, &rhs, right_node.span) {
			return {ok = false}
		}
	} else {
		if !check_gate_compound_value(state, &lhs, left_node.span) {
			return {ok = false}
		}
		if !check_gate_compound_value(state, &rhs, right_node.span) {
			return {ok = false}
		}
	}
	if lhs.gated || rhs.gated {
		return check_propagate_gated(state, lhs, rhs, spelling)
	}
	if lhs.poisoned || rhs.poisoned {
		invalid_nil := lhs.invalid_nil_operand || (!lhs.poisoned && rhs.invalid_nil_operand)
		invalid_zero := lhs.invalid_zero_divisor || (!lhs.poisoned && rhs.invalid_zero_divisor)
		invalid_cast := lhs.invalid_cast_type || (!lhs.poisoned && rhs.invalid_cast_type)
		invalid_or := lhs.invalid_or_fallback || (!lhs.poisoned && rhs.invalid_or_fallback)
		return Check_Value{spelling = spelling, poisoned = true, invalid_nil_operand = invalid_nil, invalid_zero_divisor = invalid_zero, invalid_cast_type = invalid_cast, invalid_or_fallback = invalid_or, leading_value_failure = lhs.leading_value_failure, leading_value_start = lhs.leading_value_start, ok = true}
	}
	if state.bool_type == 0 {
		boolean, boolean_error := semantic.artifact_type(state.artifact, .Boolean)
		if boolean_error != .None || boolean == 0 {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		state.bool_type = boolean
	}
	// A `nil` side in a comparison checks in the nil comparator,
	// which reports byte-exact reference diagnostics or answers
	// the boolean type; every other operator checks in the nil
	// arithmetic entry, which reports the convert, mismatch,
	// numeric-only, or shift-count shape.
	if lhs.is_nil || rhs.is_nil {
		if check_binary_is_comparison(op) {
			return check_compare_nil(state, op, spelling, scratch, operator.span, node.span, left_node.span, right_node.span, lhs, rhs)
		}
		return check_nil_binary(state, op, spelling, scratch, operator.span, left_node.span, right_node.span, lhs, rhs)
	}
	right_span, right_spelling := right_node.span, rhs.spelling
	if check_binary_is_comparison(op) && rhs.operand.boolean_result && check_union_operand_type(state, lhs.operand.type) {
		inner_id := offset_strip_parens(state, sides[1])
		if inner_node, inner_ok := check_at(state.active, inner_id); inner_ok {
			if inner_spelling, text_ok := check_node_text(state, inner_node); text_ok {
				right_span, right_spelling = inner_node.span, inner_spelling
			}
		}
	}
	result: semantic.Operand
	check_diagnostics: int
	check_error: semantic.Error
	if constant_modulo {
		handled: bool
		result, handled, check_diagnostics, check_error = semantic.check_constant_modulo(state.artifact, lhs.operand, rhs.operand, right_span, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !handled && check_error == .None {return {ok = false}}
		if check_error != .None && check_error != .Exhausted {state.error = .Artifact_Failure; return {ok = false}}
	} else {
		result, check_diagnostics, check_error = semantic.check_binary_wide(state.artifact, op, lhs.operand, rhs.operand, state.bool_type, operator.span, node.span, left_node.span, right_span, lhs.spelling, right_spelling, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	}
	if check_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	// Diagnosed failures answer no operand, so the value poisons
	// exactly like construction failures instead of flowing empty
	// into declarations.
	failed := check_error != .None || check_error_reported(state, check_diagnostics)
	invalid_zero := semantic.reported_zero_divisor(state.wire_messages[:check_diagnostics])
	if !check_drain(state, check_diagnostics) {
		return {ok = false}
	}
	if failed {
		invalid_nil := (check_error == .Invalid_Value || check_error == .Invalid_Kind) && (check_untyped_nil_constant(state, lhs.operand) || check_untyped_nil_constant(state, rhs.operand))
		return Check_Value{spelling = spelling, poisoned = true, invalid_nil_operand = invalid_nil, invalid_zero_divisor = invalid_zero, trailing_concat = check_trailing_concat(state, op, lhs, rhs, check_diagnostics), ok = true}
	}
	folded := ""
	if result.constant != 0 {
		folded = check_folded(state, result.constant)
	}
	return Check_Value{operand = result, spelling = spelling, folded = folded, ok = true}
}

@(private="package", require_results)
check_untyped_nil_constant :: proc(state: ^Check_State, operand: semantic.Operand) -> bool {
	if operand.type != 0 || operand.constant == 0 {return false}
	info, err := semantic.constant_info(state.artifact, operand.constant)
	return err == .None && info.kind == .Nil
}

@(private="package", require_results)
check_union_operand_type :: proc(state: ^Check_State, id: semantic.Type_ID) -> bool {
	if id == 0 {return false}
	current, identity_error := semantic.type_identity(state.artifact, id)
	if identity_error != .None {return false}
	for _ in 0..=64 {
		info, info_error := semantic.type_info(state.artifact, current)
		if info_error != .None {return false}
		if info.kind == .Union {return true}
		if info.kind != .Distinct || info.elem_a == 0 {return false}
		current = info.elem_a
	}
	return false
}

// One `&` operand root decision: accept the address, reject it
// with the plain shape, or reject it with a constant, parameter,
// or loop tail. Anything unexpected fails closed as a plain
// rejection.
Address_Verdict :: enum {
	Accept,
	Plain,
	Constant,
	Parameter,
	Loop,
}

// Walks one `&` operand to its root designator through selectors,
// indexes, parentheses, and dereferences. Identifiers resolve
// through the unaddressable marks and symbol kinds; calls,
// operators, literals, and every other shape answer a plain
// rejection. The root name rides along for loop-iteration notes.
@(private="package")
check_address_walk :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> (verdict: Address_Verdict, mark: Address_Mark, root: string) {
	current := id
	descended := false
	for _ in 0..=32 {
		node, node_ok := check_at(nodes, current)
		if !node_ok {
			return .Plain, .None, ""
		}
		#partial switch node.kind {
		case .Selector_Expression:
			kids: [3]syntax.Node_ID
			if check_children(nodes, current, kids[:]) != 3 {
				return .Plain, .None, ""
			}
			current = kids[0]
			descended = true
		case .Index_Expression, .Dereference_Expression, .Matrix_Index_Expression:
			kids: [2]syntax.Node_ID
			if check_children(nodes, current, kids[:]) != 2 {
				return .Plain, .None, ""
			}
			current = kids[0]
			descended = true
		case .Parenthesized_Expression:
			kids: [1]syntax.Node_ID
			if check_children(nodes, current, kids[:]) != 1 {
				return .Plain, .None, ""
			}
			current = kids[0]
			descended = true
		case .Identifier_Expression:
			text, text_ok := check_node_text(state, node)
			if !text_ok || len(text) == 0 {
				return .Plain, .None, ""
			}
			found, lookup_error := semantic.lookup_name(state.artifact, state.scope, text)
			if lookup_error != .None || found == 0 {
				return .Plain, .None, ""
			}
			if found_mark, marked := state.unaddressable[found]; marked && found_mark != .None {
				// Chains over parameters and loop variables lose
				// the special tails: only bare names name the
				// parameter or the iteration.
				if !descended {
					if found_mark == .Parameter {
						return .Parameter, found_mark, text
					}
					return .Loop, found_mark, text
				}
				return .Plain, .None, text
			}
			kind, kind_error := semantic.symbol_kind(state.artifact, found)
			if kind_error != .None {
				return .Plain, .None, ""
			}
			#partial switch kind {
			case .Constant:
				return .Constant, .None, text
			case .Procedure, .Procedure_Group, .Type_Name:
				return .Plain, .None, text
			case:
				return .Accept, .None, text
			}
		case .Composite_Expression:
			return .Accept, .None, ""
		case:
			return .Plain, .None, ""
		}
	}
	return .Plain, .None, ""
}

// Answers whether a declaration/assignment value earns an `&` hint using
// its evaluated hop and the same designator walk as address-of.
// Composite literal roots do not hint. No evaluation, allocation,
// or diagnostic emission occurs here.
@(private="package", require_results)
check_declare_addressable :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, value: Check_Value) -> bool {
	if !value.ok || value.poisoned || value.deferred || value.gated || value.is_type || value.is_nil || value.operand.type == 0 || value.operand.constant != 0 || value.call_proc != 0 {
		return false
	}
	if value.addr_hop == .Pointer {
		return true
	}
	if value.addr_hop == .String {
		return false
	}
	verdict, _, root := check_address_walk(state, nodes, id)
	return verdict == .Accept && len(root) > 0
}

// Reports one `Cannot take the pointer address` finding at the
// operator point, composing the spelling with the given tail.
@(private="package")
check_report_taken :: proc(state: ^Check_State, point: source.Span, spelling, tail: string) -> bool {
	buffer: [1024]u8
	text, text_ok := check_compose_addr_taken(buffer[:], spelling, tail)
	if !text_ok {
		state.error = .Capacity
		return false
	}
	return check_report(state, point, "SEM010", text)
}

// Reports one `Cannot address value` finding over the whole
// address expression for operands without a usable type.
@(private="package")
check_report_addr_value :: proc(state: ^Check_State, span: source.Span, spelling: string) -> bool {
	buffer: [1024]u8
	text, text_ok := check_compose_addr_value(buffer[:], spelling)
	if !text_ok {
		state.error = .Capacity
		return false
	}
	return check_report(state, span, "SEM010", text)
}

// Answers the accepted address-of value: a pointer to the operand
// type with the full spelling. Construction failures latch an
// artifact failure instead of flowing empty downstream.
@(private="package")
check_address_accept :: proc(state: ^Check_State, side: Check_Value, spelling: string) -> Check_Value {
	pointer, pointer_error := semantic.artifact_pointer(state.artifact, side.operand.type)
	if pointer_error != .None || pointer == 0 {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	return Check_Value{operand = {type = pointer}, spelling = spelling, ok = true}
}

// Evaluates one `&` address-of expression. Nil, constants,
// procedures, calls, operators, parameters, loop variables, and
// string contents report the reference shapes; variables,
// pointer/slice/map/index hops, and dereferences answer a pointer
// to the operand type. Failed operands report the undetermined
// type shape and poison. Void and multi-result calls never fan
// out here: voids report with no value to point at while
// multi-result calls keep the value for the declaration count
// check.
@(private="package")
check_address_operand :: proc(state: ^Check_State, node: syntax.Node, operand_id: syntax.Node_ID, operator: syntax.Node, side: Check_Value, spelling: string, scratch: mem.Allocator) -> Check_Value {
	_ = scratch
	point := source.Span{operator.span.file, operator.span.start, operator.span.start}
	operand_node, operand_ok := check_at(state.active, operand_id)
	if !operand_ok {
		return {ok = false}
	}
	operand_text, text_ok := check_node_text(state, operand_node)
	if !text_ok {
		return {ok = false}
	}
	if side.call_proc != 0 && !side.gated {
		count, count_ok := check_call_result_count(state, side.call_proc)
		if !count_ok {
			return {ok = false}
		}
		if count != 1 {
			if !check_report_taken(state, point, operand_text, "") {
				return {ok = false}
			}
			if count == 0 {
				return Check_Value{spelling = spelling, poisoned = true, ok = true}
			}
			return side
		}
	}
	if side.gated {
		if side.call_proc != 0 {
			if !check_report_taken(state, point, operand_text, "") {
				return {ok = false}
			}
			return Check_Value{spelling = spelling, poisoned = true, ok = true}
		}
		if !check_report_addr_value(state, node.span, operand_text) {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	if side.is_nil {
		if !check_report_taken(state, point, operand_text, "") {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	// A `^`-invalid or misused operand takes the pointer-address
	// shape at the operator point quoting the operand's own text;
	// the inner misuse or undeclared finding already reported, so
	// only the outlet stays poisoned.
	if len(side.invalid_text) > 0 || side.caret_misuse {
		if !check_report_taken(state, point, operand_text, "") {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	// Operands without a usable type name the undetermined shape
	// at the whole expression; typed failures fall through to the
	// addressability checks below.
	if side.poisoned && side.operand.type == 0 && side.operand.constant == 0 && side.call_proc == 0 && !side.is_nil && !side.is_type {
		if !check_report_addr_value(state, node.span, operand_text) {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, leading_value_failure = side.invalid_nil_operand || side.invalid_cast_type || side.leading_value_failure, leading_value_start = node.span.start, ok = true}
	}
	if side.operand.constant != 0 {
		if !check_report_taken(state, point, operand_text, " which is a constant") {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	if side.addr_hop == .Pointer {
		return check_address_accept(state, side, spelling)
	}
	if side.addr_hop == .String {
		if !check_report_taken(state, point, operand_text, "") {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	if side.operand.type == 0 {
		if !check_report_taken(state, point, operand_text, "") {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	verdict, mark, root := check_address_walk(state, state.active, operand_id)
	switch verdict {
	case .Accept:
		return check_address_accept(state, side, spelling)
	case .Constant:
		if !check_report_taken(state, point, operand_text, " which is a constant") {
			return {ok = false}
		}
	case .Parameter:
		if !check_report_taken(state, point, operand_text, " which is a procedure parameter") {
			return {ok = false}
		}
	case .Loop:
		buffer: [1024]u8
		message, message_ok := check_compose_addr_taken(buffer[:], operand_text, "")
		if !message_ok {
			state.error = .Capacity
			return {ok = false}
		}
		if !check_report_loop_notes(state, point, "SEM010", message, root, mark) {
			return {ok = false}
		}
	case .Plain:
		if !check_report_taken(state, point, operand_text, "") {
			return {ok = false}
		}
	}
	return Check_Value{spelling = spelling, poisoned = true, ok = true}
}

// Pools one `^`-prefixed invalid-type rendering for declarations,
// assignments, and call arguments to report later.
@(private="package")
check_pool_invalid :: proc(state: ^Check_State, inner: string) -> (string, bool) {
	buffer: [256]u8
	need := 1 + len(inner)
	if need > len(buffer) {
		return "", false
	}
	buffer[0] = '^'
	copy(buffer[1:], inner)
	return check_pool_copy(state, string(buffer[:need]))
}

// Renders one multi-result call's `^`-prefixed invalid type from
// its result types, answering false when any result refuses to
// render so the caller keeps the poisoned shape instead.
@(private="package")
check_caret_multi_render :: proc(state: ^Check_State, callee: semantic.Type_ID, scratch: mem.Allocator) -> (string, bool) {
	count, count_ok := check_call_result_count(state, callee)
	if !count_ok || count < 2 || count > 8 {
		return "", false
	}
	types: [8]semantic.Type_ID
	filled, fill_error := semantic.proc_result_types(state.artifact, callee, types[:count])
	if fill_error != .None || filled != count {
		return "", false
	}
	showing: [8]string
	need := 1
	for i in 0..<count {
		rendered, rendered_ok := semantic.render_member_type(state.artifact, types[i], state.description, scratch)
		if !rendered_ok || len(rendered) == 0 {
			return "", false
		}
		showing[i] = rendered
		need += len(rendered) + 2
	}
	if need > 512 {
		return "", false
	}
	buffer: [512]u8
	buffer[0] = '^'
	at := 1
	for i in 0..<count {
		if i > 0 {
			at += copy(buffer[at:], ", ")
		}
		at += copy(buffer[at:], showing[i])
	}
	return check_pool_copy(state, string(buffer[:at]))
}

// Evaluates one pointer type in value position: the element
// evaluates as a value and takes the prefix-`^` shapes below. A
// bare `^` operator never reaches here; it parses as this node.
@(private="package")
check_caret_type_expr :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, spelling: string, scratch: mem.Allocator) -> Check_Value {
	kids: [2]syntax.Node_ID
	if check_children(state.active, id, kids[:]) != 2 {
		return {ok = false}
	}
	// An operand resolving cleanly as a type makes the whole
	// `^T` a type used as a value, never a misuse: positions
	// downstream render their assign-a-type shapes with the true
	// spelling. Anything else evaluates as a value below, so
	// undeclared names still report through the use entry and
	// genuine values still reach the misuse shape.
	if !resolve_has_poly(state.active, kids[1], 0) {
		check_type_conventions(state, state.active, kids[1])
		resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, state.active, kids[1], state.description, scratch, &state.matrix_dims)
		if resolve_error == .None && resolved.spec == 0 && resolved.pattern != 0 {
			pooled, pooled_ok := check_pool_copy(state, spelling)
			if !pooled_ok {
				state.error = .Capacity
				return {ok = false}
			}
			return Check_Value{spelling = spelling, poisoned = true, ok = true, invalid_text = pooled}
		}
	}
	side := check_eval(state, kids[1], scratch)
	if state.error != .None {
		return {ok = false}
	}
	if !side.ok {
		return {ok = false}
	}
	if side.deferred {
		return Check_Value{spelling = spelling, deferred = true, ok = true}
	}
	return check_caret_operand(state, node, kids[1], side, spelling, scratch)
}

// Recognizes pointer chains ending in a bare type-name expression.
@(private="package", require_results)
check_pointer_type_name_chain :: proc(state: ^Check_State, id: syntax.Node_ID, allow_literal := false) -> (syntax.Node_ID, int) {
	current := id
	for depth in 0..<32 {
		if bare := signature_bare_type_name(state.active, current); bare != 0 { return bare, depth }
		current = offset_strip_parens(state, current)
		node, ok := check_at(state.active, current)
		if ok && allow_literal && node.kind == .Literal_Expression { return current, depth }
		if !ok || node.kind != .Pointer_Type { return 0, 0 }
		kids: [2]syntax.Node_ID
		if check_children(state.active, current, kids[:]) != 2 { return 0, 0 }
		current = kids[1]
	}
	return 0, 0
}

// Renders pointer and parenthesized name syntax without source trivia.
@(private="package", require_results)
check_render_pointer_name :: proc(state: ^Check_State, id: syntax.Node_ID, out: []u8, used: ^int, depth: int) -> bool {
	if depth > 32 { return false }
	node, ok := check_at(state.active, id)
	if !ok { return false }
	if node.kind == .Identifier_Expression || node.kind == .Literal_Expression {
		name, name_ok := check_node_text(state, node)
		if !name_ok || len(name) > len(out) - used^ { return false }
		used^ += copy(out[used^:], name)
		return true
	}
	if node.kind == .Parenthesized_Expression {
		// Walk one pair at a time to retain each written grouping.
		kids: [4]syntax.Node_ID
		count := check_children(state.active, id, kids[:])
		child: syntax.Node_ID
		for i in 0..<count {
			part, part_ok := check_at(state.active, kids[i])
			if !part_ok { return false }
			if part.kind == .Operator { continue }
			if child != 0 { return false }
			child = kids[i]
		}
		if child == 0 || used^ >= len(out) { return false }
		out[used^] = '('; used^ += 1
		if !check_render_pointer_name(state, child, out, used, depth + 1) || used^ >= len(out) { return false }
		out[used^] = ')'; used^ += 1
		return true
	}
	if node.kind != .Pointer_Type || used^ >= len(out) { return false }
	kids: [2]syntax.Node_ID
	if check_children(state.active, id, kids[:]) != 2 { return false }
	out[used^] = '^'; used^ += 1
	return check_render_pointer_name(state, kids[1], out, used, depth + 1)
}

// Checks a literal at the end of a pointer initializer chain.
@(private="package", require_results)
check_invalid_pointer_literal :: proc(state: ^Check_State, root: syntax.Node_ID, is_const: bool, scratch: mem.Allocator) -> bool {
	inner := offset_strip_parens(state, root)
	node, node_ok := check_at(state.active, inner)
	if !node_ok || node.kind != .Pointer_Type { return false }
	leaf, depth := check_pointer_type_name_chain(state, inner, true)
	literal_node, leaf_ok := check_at(state.active, leaf)
	if !leaf_ok || literal_node.kind != .Literal_Expression || depth < 1 { return false }
	text, text_ok := check_node_text(state, literal_node)
	if !text_ok || len(text) == 0 { return false }
	if int(literal_node.tokens.start) >= len(state.tokens) { return false }
	token := state.tokens[int(literal_node.tokens.start)]
	#partial switch token.kind {
	case .Integer, .String, .Raw_String, .Rune:
		if len(text) > 128 { return false }
	case .Float, .Imaginary:
		if len(text) > 18 { return false }
	case: return false
	}
	if token.kind == .Imaginary {
		if u64(token.origin) >= u64(len(state.raw)) { state.error = .Artifact_Failure; return true }
		decoded, decode_error := literal.decode_number(state.snapshot, state.raw[int(token.origin)], state.digits)
		if decode_error != .None { state.error = .Artifact_Failure; return true }
		if decoded.has_errors { return false }
	} else {
		value := check_eval(state, leaf, scratch)
		if state.error != .None { return true }
		if !value.ok || value.deferred { state.error = .Artifact_Failure; return true }
		if value.poisoned { return true }
	}
	spelling: [2048]u8
	found: int
	err: semantic.Error
	if is_const {
		for i in 0..<depth { spelling[i] = '^' }
		end := depth + copy(spelling[depth:], "invalid type")
		found, err = semantic.check_constant_type_value(string(spelling[:end]), node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	} else {
		root_node, root_ok := check_at(state.active, root)
		used := 0
		if !root_ok || !check_render_pointer_name(state, root, spelling[:], &used, 0) { return false }
		found, err = semantic.check_ambiguous_type_value(string(spelling[:used]), root_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	}
	if !check_reported(state, found, err) { return true }
	found, err = semantic.check_literal_not_type(text, literal_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	_ = check_reported(state, found, err)
	return true
}

// Reports a resolved value name used as a pointer type in an initializer.
@(private="package", require_results)
check_invalid_pointer_value_name :: proc(state: ^Check_State, root: syntax.Node_ID, is_const: bool) -> bool {
	inner := offset_strip_parens(state, root)
	node, ok := check_at(state.active, inner)
	if !ok || node.kind != .Pointer_Type { return false }
	leaf, depth := check_pointer_type_name_chain(state, inner)
	name_node, name_ok := check_at(state.active, leaf)
	if !name_ok || depth < 1 { return false }
	name, text_ok := check_node_text(state, name_node)
	if !text_ok || name == "context" || name == "nil" || name == "_" { return false }
	symbol, lookup_error := semantic.lookup_name(state.artifact, state.scope, name)
	if lookup_error == .Unresolved || (lookup_error == .None && symbol == 0) {
		if (name != "true" && name != "false") || check_select_pending(state, name) { return false }
	} else {
		if lookup_error != .None { state.error = .Artifact_Failure; return true }
		kind, kind_error := semantic.symbol_kind(state.artifact, symbol)
		type, type_error := semantic.symbol_type(state.artifact, symbol)
		if kind_error != .None || type_error != .None { state.error = .Artifact_Failure; return true }
		if type == 0 || (kind != .Constant && kind != .Procedure) { return false }
		if recovery_failed_symbol(state, name) { return false }
	}
	spelling: [2048]u8
	found: int
	err: semantic.Error
	if is_const {
		for i in 0..<depth { spelling[i] = '^' }
		end := depth + copy(spelling[depth:], "invalid type")
		found, err = semantic.check_constant_type_value(string(spelling[:end]), node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	} else {
		root_node, root_ok := check_at(state.active, root)
		used := 0
		if !root_ok || !check_render_pointer_name(state, root, spelling[:], &used, 0) { return false }
		found, err = semantic.check_ambiguous_type_value(string(spelling[:used]), root_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	}
	if !check_reported(state, found, err) { return true }
	found, err = semantic.check_parameter_value_type(name, name_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	_ = check_reported(state, found, err)
	return true
}

// Evaluates one prefix-`^` expression. Values report the misuse
// shape suggesting `&`; nil reports the used-as-a-type shape;
// failed operands propagate an invalid type silently for later
// assign-a-type positions. Void calls report at the operand with
// a `^<no type>` invalid type, multi-result calls fan their result
// types into the invalid rendering, and anything else keeps the
// poisoned shape.
@(private="package")
check_caret_operand :: proc(state: ^Check_State, node: syntax.Node, operand_id: syntax.Node_ID, side: Check_Value, spelling: string, scratch: mem.Allocator) -> Check_Value {
	operand_node, operand_ok := check_at(state.active, operand_id)
	if !operand_ok {
		return {ok = false}
	}
	operand_text, text_ok := check_node_text(state, operand_node)
	if !text_ok {
		return {ok = false}
	}
	if side.call_proc != 0 && !side.gated {
		count, count_ok := check_call_result_count(state, side.call_proc)
		if !count_ok {
			return {ok = false}
		}
		if count == 0 {
			found, call_error := semantic.check_call_result_use(state.artifact, operand_node.span, side.spelling, 0, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if call_error == .Exhausted {
				state.error = .Capacity
				return {ok = false}
			}
			if call_error != .None {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			if !check_drain(state, found) {
				return {ok = false}
			}
			return Check_Value{spelling = spelling, poisoned = true, ok = true, invalid_text = "^<no type>"}
		}
		if count > 1 {
			found, call_error := semantic.check_call_result_use(state.artifact, operand_node.span, side.spelling, count, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if call_error == .Exhausted {
				state.error = .Capacity
				return {ok = false}
			}
			if call_error != .None {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			if !check_drain(state, found) {
				return {ok = false}
			}
			rendered, rendered_ok := check_caret_multi_render(state, side.call_proc, scratch)
			if !rendered_ok {
				return Check_Value{operand = side.operand, spelling = spelling, ok = true, call_proc = side.call_proc, gated = true}
			}
			return Check_Value{spelling = spelling, poisoned = true, ok = true, invalid_text = rendered}
		}
	}
	if side.gated {
		return Check_Value{operand = side.operand, spelling = spelling, ok = true, call_proc = side.call_proc, gated = true}
	}
	if side.is_nil {
		span := operand_node.span
		bare := signature_bare_type_name(state.active, operand_id)
		if name_node, name_ok := check_at(state.active, bare); name_ok {
			if name, name_text_ok := check_node_text(state, name_node); name_text_ok && name == "nil" { span = name_node.span }
		}
		if !check_report(state, span, "SEM025", "'nil' used as a type when not a type") {
			return {ok = false}
		}
		pooled, pooled_ok := check_pool_copy(state, "^invalid type")
		if !pooled_ok {
			state.error = .Capacity
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true, invalid_text = pooled}
	}
	if side.poisoned {
		inner := ""
		if len(side.invalid_text) > 0 {
			inner = side.invalid_text
		} else if side.caret_misuse {
			inner = "^invalid type"
		} else if side.deref_typename {
			// A dereference of a type reifies to the pointer
			// of the inner operand spelling, already prefixed,
			// so it pools directly; anything unreadable falls
			// through to the generic invalid type below.
			deref_kids: [2]syntax.Node_ID
			if check_children(state.active, operand_id, deref_kids[:]) == 2 {
				if base_node, base_ok := check_at(state.active, deref_kids[0]); base_ok {
					if base_text, base_text_ok := check_node_text(state, base_node); base_text_ok {
						pointer: [256]u8
						need := 1 + len(base_text)
						if need <= len(pointer) {
							pointer[0] = '^'
							copy(pointer[1:], base_text)
							pooled, pooled_ok := check_pool_copy(state, string(pointer[:need]))
							if !pooled_ok {
								state.error = .Capacity
								return {ok = false}
							}
							return Check_Value{spelling = spelling, poisoned = true, ok = true, invalid_text = pooled}
						}
					}
				}
			}
			inner = "^invalid type"
		}
		if len(inner) > 0 {
			pooled, pooled_ok := check_pool_invalid(state, inner)
			if !pooled_ok {
				state.error = .Capacity
				return {ok = false}
			}
			return Check_Value{spelling = spelling, poisoned = true, ok = true, invalid_text = pooled}
		}
		pooled, pooled_ok := check_pool_copy(state, "^invalid type")
		if !pooled_ok {
			state.error = .Capacity
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true, invalid_text = pooled}
	}
	buffer: [1024]u8
	message, message_ok := check_compose_caret(buffer[:], operand_text)
	if !message_ok {
		state.error = .Capacity
		return {ok = false}
	}
	// A bare misuse stays a poisoned value so declarations infer
	// instead of assigning; only an enclosing `^` or parentheses
	// reify it to an invalid type. The inference note attaches
	// when the declaration stash names this exact span.
	note := ""
	if state.infer_span == node.span && state.infer_span.file != 0 && len(state.infer_name) > 0 {
		note_buffer: [256]u8
		note_text, note_ok := check_compose_infer_note(note_buffer[:], state.infer_name)
		if !note_ok {
			state.error = .Capacity
			return {ok = false}
		}
		note = note_text
	}
	if !check_report_notes(state, node.span, "SEM010", message, note, "") {
		return {ok = false}
	}
	return Check_Value{spelling = spelling, poisoned = true, ok = true, caret_misuse = true}
}

// Names one untyped constant the way dereference diagnostics do:
// integers, floats, booleans, strings, and runes each keep their
// reference spelling. Anything else fails so callers stay silent
// instead of inventing a type name.
@(private="package", require_results)
check_untyped_name :: proc(state: ^Check_State, constant: semantic.Constant_ID, rune_literal: bool) -> (string, bool) {
	info, info_error := semantic.constant_info(state.artifact, constant)
	if info_error != .None {
		return "", false
	}
	switch info.kind {
	case .Integer:
		if rune_literal {
			return "untyped rune", true
		}
		return "untyped integer", true
	case .Rational, .Float_Bits:
		return "untyped float", true
	case .Boolean:
		return "untyped bool", true
	case .String:
		return "untyped string", true
	case .Empty, .Array, .Nil:
		return "", false
	}
	return "", false
}

// Evaluates one postfix `^` dereference. Pointers answer their
// pointee; nil, untyped constants, and other types report the
// reference shapes; failed operands stay silent on their own
// findings. Polymorphic bases defer to instantiation. Void and
// multi-result calls report at the whole expression and gate like
// other unary call operands.
@(private="package")
check_deref_expr :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, spelling: string, scratch: mem.Allocator) -> Check_Value {
	_ = scratch
	kids: [2]syntax.Node_ID
	if check_children(state.active, id, kids[:]) != 2 {
		return {ok = false}
	}
	operand_node, operand_ok := check_at(state.active, kids[0])
	if !operand_ok {
		return {ok = false}
	}
	// An operand resolving cleanly as a type is never a value:
	// dereferencing it reports the type shape at the operand
	// instead of failing name lookup.
	if !resolve_has_poly(state.active, kids[0], 0) {
		check_type_conventions(state, state.active, kids[0])
		resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, state.active, kids[0], state.description, scratch, &state.matrix_dims)
		if resolve_error == .None && resolved.spec == 0 && resolved.pattern != 0 {
			operand_text, text_ok := check_node_text(state, operand_node)
			if !text_ok {
				return {ok = false}
			}
			buffer: [1024]u8
			message, message_ok := check_compose_deref_typename(buffer[:], operand_text)
			if !message_ok {
				state.error = .Capacity
				return {ok = false}
			}
			if !check_report(state, operand_node.span, "SEM010", message) {
				return {ok = false}
			}
			return Check_Value{spelling = spelling, poisoned = true, ok = true, deref_typename = true}
		}
	}
	side := check_eval(state, kids[0], scratch)
	if state.error != .None {
		return {ok = false}
	}
	if !side.ok {
		return {ok = false}
	}
	if side.deferred {
		return Check_Value{spelling = spelling, deferred = true, ok = true}
	}
	if side.call_proc != 0 && !side.gated {
		count, count_ok := check_call_result_count(state, side.call_proc)
		if !count_ok {
			return {ok = false}
		}
		if count != 1 {
			// Void and multi-result calls report at the call, not
			// the dereference: the reference spans the call
			// expression exactly.
			found, call_error := semantic.check_call_result_use(state.artifact, operand_node.span, side.spelling, count, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if call_error == .Exhausted {
				state.error = .Capacity
				return {ok = false}
			}
			if call_error != .None {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			if !check_drain(state, found) {
				return {ok = false}
			}
			if count == 0 {
				return Check_Value{spelling = spelling, poisoned = true, ok = true}
			}
			return Check_Value{operand = side.operand, spelling = spelling, ok = true, call_proc = side.call_proc, gated = true}
		}
	}
	if side.gated {
		return Check_Value{operand = side.operand, spelling = spelling, ok = true, call_proc = side.call_proc, gated = true}
	}
	if side.invalid_nil_operand || check_untyped_nil_constant(state, side.operand) {
		return Check_Value{spelling = spelling, poisoned = true, invalid_nil_operand = true, ok = true}
	}
	if side.invalid_cast_type {
		return Check_Value{spelling = spelling, poisoned = true, invalid_cast_type = true, ok = true}
	}
	if side.is_nil {
		operand_text, text_ok := check_node_text(state, operand_node)
		if !text_ok {return {ok = false}}
		buffer: [1024]u8
		message, message_ok := check_compose_deref(buffer[:], operand_text, "untyped nil")
		if !message_ok {
			state.error = .Capacity
			return {ok = false}
		}
		if !check_report(state, operand_node.span, "SEM010", message) {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, invalid_nil_operand = true, ok = true}
	}
	if side.poisoned {
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	if side.operand.type == 0 {
		if side.operand.constant == 0 {
			return Check_Value{spelling = spelling, poisoned = true, ok = true}
		}
		type_text, type_ok := check_untyped_name(state, side.operand.constant, side.rune_literal)
		if !type_ok {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		operand_text, text_ok := check_node_text(state, operand_node)
		if !text_ok {
			return {ok = false}
		}
		buffer: [1024]u8
		message, message_ok := check_compose_deref(buffer[:], operand_text, type_text)
		if !message_ok {
			state.error = .Capacity
			return {ok = false}
		}
		if !check_report(state, operand_node.span, "SEM010", message) {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	current, identity_error := semantic.type_identity(state.artifact, side.operand.type)
	if identity_error != .None || current == 0 {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	for _ in 0..=64 {
		info, info_error := semantic.type_info(state.artifact, current)
		if info_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		#partial switch info.kind {
		case .Pointer:
			if info.elem_a == 0 {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			return Check_Value{operand = {type = info.elem_a}, spelling = spelling, ok = true, addr_hop = .Pointer}
		case .Multi_Pointer:
			// Multi-pointers index instead of dereferencing: the
			// reference reports the type with a `[0]` suggestion
			// at the operand.
			rendered, rendered_ok := semantic.render_member_type(state.artifact, current, state.description, scratch)
			if !rendered_ok {
				return Check_Value{spelling = spelling, poisoned = true, ok = true}
			}
			operand_text, text_ok := check_node_text(state, operand_node)
			if !text_ok {
				return {ok = false}
			}
			buffer: [1024]u8
			message, message_ok := check_compose_deref(buffer[:], operand_text, rendered)
			if !message_ok {
				state.error = .Capacity
				return {ok = false}
			}
			suggest: [256]u8
			note, note_ok := check_compose_deref_index(suggest[:], operand_text)
			if !note_ok {
				state.error = .Capacity
				return {ok = false}
			}
			if !check_report_notes(state, operand_node.span, "SEM010", message, note, "") {
				return {ok = false}
			}
			return Check_Value{spelling = spelling, poisoned = true, ok = true}
		case .Poly:
			return Check_Value{spelling = spelling, deferred = true, ok = true}
		case .Distinct:
			if info.elem_a == 0 {
				break
			}
			current = info.elem_a
		case:
			break
		}
	}
	// Nominal types keep their name (unions would otherwise
	// expand), procedures render their signature, and bit sets
	// render as `bit_set[Elem]`; anything unrenderable stays
	// silent instead of guessing.
	rendered, rendered_ok := semantic.render_deref_type(state.artifact, current, state.description, scratch)
	if !rendered_ok {
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	operand_text, text_ok := check_node_text(state, operand_node)
	if !text_ok {
		return {ok = false}
	}
	buffer: [1024]u8
	message, message_ok := check_compose_deref(buffer[:], operand_text, rendered)
	if !message_ok {
		state.error = .Capacity
		return {ok = false}
	}
	if !check_report(state, operand_node.span, "SEM010", message) {
		return {ok = false}
	}
	return Check_Value{spelling = spelling, poisoned = true, ok = true}
}

// Evaluates one unary expression with the same propagation rules as
// binary operators.
@(private="package")
check_apply_unary :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, spelling: string, scratch: mem.Allocator) -> Check_Value {
	sides: [1]syntax.Node_ID
	if check_operands(state, id, sides[:]) != 1 {
		return {ok = false}
	}
	operator, operator_ok := check_operator_child(state, id)
	if !operator_ok {
		return {ok = false}
	}
	op_text, op_ok := check_node_text(state, operator)
	if !op_ok {
		return {ok = false}
	}
	// Address-of and prefix-`^` never reach the semantic unary
	// operators: the driver evaluates them directly because
	// addressability lives in scope knowledge. Other spellings
	// still gate on the mapped operators below.
	if op_text == "&" || op_text == "^" {
		// An operand resolving cleanly as a type never evaluates
		// as a value: `&T` takes the pointer-address shape at the
		// operator point, and `^T` takes the type-value shapes in
		// check_caret_type_expr. Anything else evaluates below so
		// undeclared names still report through the use entry.
		if op_text == "&" && !resolve_has_poly(state.active, sides[0], 0) {
			check_type_conventions(state, state.active, sides[0])
			resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, state.active, sides[0], state.description, scratch, &state.matrix_dims)
			if resolve_error == .None && resolved.spec == 0 && resolved.pattern != 0 {
				if operand_node, operand_ok := check_at(state.active, sides[0]); operand_ok {
					if operand_text, text_ok := check_node_text(state, operand_node); text_ok {
						point := source.Span{operator.span.file, operator.span.start, operator.span.start}
						if !check_report_taken(state, point, operand_text, "") {
							return {ok = false}
						}
						return Check_Value{spelling = spelling, poisoned = true, ok = true}
					}
				}
				return {ok = false}
			}
		}
		side := check_eval(state, sides[0], scratch)
		if state.error != .None {
			return {ok = false}
		}
		if !side.ok {
			// A failed address operand still takes the
			// undetermined-type shape over the whole
			// expression: inner errors already reported, and
			// the address has no type to point at. Other
			// operators stay silent on failed sides.
			if op_text == "&" {
				if operand_node, operand_ok := check_at(state.active, sides[0]); operand_ok {
					if operand_text, text_ok := check_node_text(state, operand_node); text_ok {
						if !check_report_addr_value(state, node.span, operand_text) {
							return {ok = false}
						}
						return Check_Value{spelling = spelling, poisoned = true, ok = true}
					}
				}
			}
			return {ok = false}
		}
		if side.deferred {
			return Check_Value{spelling = spelling, deferred = true, ok = true}
		}
		if op_text == "&" {
			if check_untyped_nil_constant(state, side.operand) {
				if !check_report_addr_value(state, node.span, side.spelling) {return {ok = false}}
				return Check_Value{spelling = spelling, poisoned = true, leading_value_failure = true, leading_value_start = node.span.start, ok = true}
			}
			return check_address_operand(state, node, sides[0], operator, side, spelling, scratch)
		}
		return check_caret_operand(state, node, sides[0], side, spelling, scratch)
	}
	op, op_mapped := check_unary_op(op_text)
	if !op_mapped {
		return {ok = false}
	}
	before := state.msg_used
	side := check_eval(state, sides[0], scratch)
	if state.error != .None {
		return {ok = false}
	}
	if !side.ok {
		return {ok = false}
	}
	if side.deferred {
		return Check_Value{spelling = spelling, deferred = true, ok = true}
	}
	if side.call_proc != 0 && !side.gated {
		side_node, side_ok := check_at(state.active, sides[0])
		if !side_ok {
			return {ok = false}
		}
		count, count_ok := check_call_result_count(state, side.call_proc)
		if !count_ok {
			return {ok = false}
		}
		if count == 0 {
			// Binding-failed void calls stay silent: the binding
			// error stands alone.
			if side.call_binding_failed {
				return Check_Value{spelling = spelling, poisoned = true, ok = true}
			}
			if !check_report_void_unary(state, side_node.span, side.spelling) {
				return {ok = false}
			}
			return Check_Value{spelling = spelling, ok = true, call_proc = side.call_proc, gated = true}
		}
		if count > 1 {
			if !check_report_unary_call(state, op_text, side.spelling, source.Span{operator.span.file, operator.span.start, operator.span.start}) {
				return {ok = false}
			}
			return Check_Value{operand = side.operand, spelling = spelling, ok = true, call_proc = side.call_proc, gated = true}
		}
	}
	if side.gated {
		return Check_Value{operand = side.operand, spelling = spelling, ok = true, call_proc = side.call_proc, gated = true}
	}
	if side.is_nil {
		return check_nil_unary(state, op, spelling, scratch, operator.span, side)
	}
	if check_untyped_nil_constant(state, side.operand) {
		if !check_report_addr_value(state, node.span, side.spelling) {return {ok = false}}
		return Check_Value{spelling = spelling, poisoned = true, leading_value_failure = true, leading_value_start = node.span.start, ok = true}
	}
	// Operands without a usable type name the undetermined shape
	// at the whole expression: the operand already reported, so
	// only its typelessness reports here. Anything typed keeps
	// the silent poisoned path below.
	if side.poisoned && side.operand.type == 0 && side.operand.constant == 0 && side.call_proc == 0 && !side.is_nil && !side.is_type && len(side.invalid_text) == 0 && !side.caret_misuse {
		zero_divisor := semantic.reported_zero_divisor(state.messages[before:state.msg_used])
		operand_spelling := side.spelling
		if zero_divisor {
			if rendered, rendered_ok := default_expression_spelling(state, state.active, sides[0], scratch); rendered_ok {operand_spelling = rendered}
			if state.error != .None {return {ok = false}}
		}
		if !check_report_addr_value(state, node.span, operand_spelling) {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, leading_value_failure = zero_divisor || side.invalid_nil_operand || side.invalid_cast_type || side.leading_value_failure, leading_value_start = node.span.start, ok = true}
	}
	if side.poisoned {
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	unary_span := node.span
	if op_text == "!" && state.default_zero_span.file == 0 && state.array_extra_site.file == 0 && check_unary_point_context(state.active, node) {
		if side_node, side_ok := check_at(state.active, sides[0]); side_ok && side_node.kind == .Literal_Expression && int(side_node.tokens.start) < len(state.tokens) {
			#partial switch state.tokens[int(side_node.tokens.start)].kind {
			case .Integer, .Rune: unary_span.end = unary_span.start
			}
		}
	}
	result, check_diagnostics, check_error := semantic.check_unary(state.artifact, op, side.operand, unary_span, side.spelling, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if check_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	// Diagnosed failures answer no operand, so the value poisons
	// exactly like construction failures instead of flowing empty
	// into declarations.
	failed := check_error != .None || check_error_reported(state, check_diagnostics)
	if !check_drain(state, check_diagnostics) {
		return {ok = false}
	}
	if failed {
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	folded := ""
	if result.constant != 0 {
		folded = check_folded(state, result.constant)
	}
	return Check_Value{operand = result, spelling = spelling, folded = folded, ok = true}
}

// Finds nested expression contexts that require their own diagnostic recovery.
@(private="package")
check_unary_point_context :: proc(nodes: []syntax.Node, node: syntax.Node) -> bool {
	parent := node.parent
	for _ in 0..<64 {
		if parent == 0 {return true}
		ancestor, ok := check_at(nodes, parent)
		if !ok {return false}
		#partial switch ancestor.kind {
		case .Unary_Expression, .Binary_Expression, .Parenthesized_Expression, .Call_Expression, .Composite_Expression:
			return false
		}
		parent = ancestor.parent
	}
	return false
}

// Composes one addressability diagnostic line from fixed text and
// quoted source spellings into the caller buffer, answering false
// when it does not fit so callers fail closed on capacity.
@(private="package", require_results)
check_compose_addr_taken :: proc(out: []u8, spelling, tail: string) -> (string, bool) {
	before := "Cannot take the pointer address of '"
	after := "'"
	need := len(before) + len(spelling) + len(after) + len(tail)
	if need > len(out) {
		return "", false
	}
	at := copy(out, before)
	at += copy(out[at:], spelling)
	at += copy(out[at:], after)
	at += copy(out[at:], tail)
	return string(out[:at]), true
}

// Composes the undetermined-type address diagnostic for operands
// without a usable type such as blanks and undeclared names.
@(private="package", require_results)
check_compose_addr_value :: proc(out: []u8, spelling: string) -> (string, bool) {
	before := "Cannot address value '"
	after := "' as it has not got a determined type yet"
	need := len(before) + len(spelling) + len(after)
	if need > len(out) {
		return "", false
	}
	at := copy(out, before)
	at += copy(out[at:], spelling)
	at += copy(out[at:], after)
	return string(out[:at]), true
}

// Composes the dereference diagnostic for a non-pointer operand.
@(private="package", require_results)
check_compose_deref :: proc(out: []u8, spelling, type_text: string) -> (string, bool) {
	before := "Cannot dereference '"
	middle := "' of type '"
	after := "'"
	need := len(before) + len(spelling) + len(middle) + len(type_text) + len(after)
	if need > len(out) {
		return "", false
	}
	at := copy(out, before)
	at += copy(out[at:], spelling)
	at += copy(out[at:], middle)
	at += copy(out[at:], type_text)
	at += copy(out[at:], after)
	return string(out[:at]), true
}

// Composes the dereference-of-a-type diagnostic naming the
// operand, which resolves as a type rather than a value.
@(private="package", require_results)
check_compose_deref_typename :: proc(out: []u8, spelling: string) -> (string, bool) {
	before := "Cannot dereference '"
	after := "' because it is a type"
	need := len(before) + len(spelling) + len(after)
	if need > len(out) {
		return "", false
	}
	at := copy(out, before)
	at += copy(out[at:], spelling)
	at += copy(out[at:], after)
	return string(out[:at]), true
}

// Composes the multi-pointer index suggestion naming the
// operand with a `[0]` subscript.
@(private="package", require_results)
check_compose_deref_index :: proc(out: []u8, spelling: string) -> (string, bool) {
	before := "\tDid you mean '"
	after := "[0]'?"
	need := len(before) + len(spelling) + len(after)
	if need > len(out) {
		return "", false
	}
	at := copy(out, before)
	at += copy(out[at:], spelling)
	at += copy(out[at:], after)
	return string(out[:at]), true
}

// Composes the prefix-`^` misuse diagnostic suggesting `&`.
@(private="package", require_results)
check_compose_caret :: proc(out: []u8, spelling: string) -> (string, bool) {
	before := "^ is used for pointer types, did you mean '&"
	after := "'?"
	need := len(before) + len(spelling) + len(after)
	if need > len(out) {
		return "", false
	}
	at := copy(out, before)
	at += copy(out[at:], spelling)
	at += copy(out[at:], after)
	return string(out[:at]), true
}

// Composes the file-level ambiguity diagnostic for a type used
// as a value, quoting the whole pointer spelling.
@(private="package", require_results)
check_compose_ambiguous :: proc(out: []u8, spelling: string) -> (string, bool) {
	after := "' is not an expression but a type, in this context it is ambiguous"
	need := 1 + len(spelling) + len(after)
	if need > len(out) {
		return "", false
	}
	at := copy(out, "'")
	at += copy(out[at:], spelling)
	at += copy(out[at:], after)
	return string(out[:at]), true
}

// Composes the short type-operand diagnostic for equality
// comparisons, quoting the operand spelling without the
// ambiguous tail.
@(private="package", require_results)
check_compose_not_expression :: proc(out: []u8, spelling: string) -> (string, bool) {
	after := "' is not an expression but a type"
	need := 1 + len(spelling) + len(after)
	if need > len(out) {
		return "", false
	}
	at := copy(out, "'")
	at += copy(out[at:], spelling)
	at += copy(out[at:], after)
	return string(out[:at]), true
}

// Reports one invalid `^` operand on each side carrying one: the
// operand's own source text at its own span, with the short form
// for equality and the ambiguous form otherwise. Either side
// failing to spell fails the operation closed.
@(private="package")
check_report_binary_invalid :: proc(state: ^Check_State, op: semantic.Binary_Op, left_node, right_node: syntax.Node, lhs, rhs: Check_Value) -> bool {
	equality := op == .Eq || op == .Ne
	nodes := [2]syntax.Node{left_node, right_node}
	sides := [2]Check_Value{lhs, rhs}
	for i in 0..<2 {
		if len(sides[i].invalid_text) == 0 {
			continue
		}
		text, text_ok := check_node_text(state, nodes[i])
		if !text_ok {
			return false
		}
		buffer: [1024]u8
		message := ""
		message_ok := false
		if equality {
			message, message_ok = check_compose_not_expression(buffer[:], text)
		} else {
			message, message_ok = check_compose_ambiguous(buffer[:], text)
		}
		if !message_ok {
			state.error = .Capacity
			return false
		}
		if !check_report(state, nodes[i].span, "SEM010", message) {
			return false
		}
	}
	return true
}

// Routes one comparison with a `nil` side to the nil
// comparator: both-`nil` reports at the whole span while a live
// side classifies in the checker and clean equality answers the
// boolean type. Diagnosed failures poison exactly like other
// binary failures instead of flowing empty into declarations.
@(private="package")
check_compare_nil :: proc(state: ^Check_State, op: semantic.Binary_Op, spelling: string, scratch: mem.Allocator, operator_span, whole_span, left_span, right_span: source.Span, lhs, rhs: Check_Value) -> Check_Value {
	both := lhs.is_nil && rhs.is_nil
	nil_first := lhs.is_nil
	live, live_spelling, live_span := rhs.operand, rhs.spelling, right_span
	nil_spelling, nil_span := lhs.spelling, left_span
	if !nil_first {
		live, live_spelling, live_span = lhs.operand, lhs.spelling, left_span
		nil_spelling, nil_span = rhs.spelling, right_span
	}
	result, check_diagnostics, check_error := semantic.check_nil_comparison(state.artifact, op, live, live_spelling, nil_spelling, state.bool_type, operator_span, whole_span, live_span, nil_span, nil_first, both, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if check_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	failed := check_error != .None || check_error_reported(state, check_diagnostics)
	if !check_drain(state, check_diagnostics) {
		return {ok = false}
	}
	if failed {
		invalid_nil := (check_error == .Invalid_Value || check_error == .Invalid_Kind) && check_untyped_nil_constant(state, live)
		return Check_Value{spelling = spelling, poisoned = true, invalid_nil_operand = invalid_nil, ok = true}
	}
	folded := ""
	if result.constant != 0 {
		folded = check_folded(state, result.constant)
	}
	return Check_Value{operand = result, spelling = spelling, folded = folded, ok = true}
}

// A `nil` side in a non-comparison binary checks in the nil
// arithmetic entry, which reports byte-exact reference
// diagnostics; every path diagnoses, so the value always
// poisons exactly like construction failures instead of
// flowing empty into declarations.
@(private="package")
check_nil_binary :: proc(state: ^Check_State, op: semantic.Binary_Op, spelling: string, scratch: mem.Allocator, operator_span, left_span, right_span: source.Span, lhs, rhs: Check_Value) -> Check_Value {
	both := lhs.is_nil && rhs.is_nil
	nil_first := lhs.is_nil
	live, live_spelling, live_span := rhs.operand, rhs.spelling, right_span
	nil_spelling, nil_span := lhs.spelling, left_span
	if !nil_first {
		live, live_spelling, live_span = lhs.operand, lhs.spelling, left_span
		nil_spelling, nil_span = rhs.spelling, right_span
	}
	if both {
		nil_spelling, nil_span = rhs.spelling, right_span
	}
	check_diagnostics, check_error := semantic.check_nil_binary(state.artifact, op, live, live_spelling, nil_spelling, operator_span, live_span, nil_span, nil_first, both, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if check_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	if check_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if !check_drain(state, check_diagnostics) {
		return {ok = false}
	}
	return Check_Value{spelling = spelling, poisoned = true, ok = true}
}

// A `nil` side in a unary expression checks in the nil unary
// entry, which reports the reference shape for sign, logical
// not, and complement; the value always poisons exactly like
// construction failures instead of flowing empty into
// declarations.
@(private="package")
check_nil_unary :: proc(state: ^Check_State, op: semantic.Unary_Op, spelling: string, scratch: mem.Allocator, operator_span: source.Span, side: Check_Value) -> Check_Value {
	check_diagnostics, check_error := semantic.check_nil_unary(op, side.spelling, operator_span, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if check_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	if check_error != .None {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	if !check_drain(state, check_diagnostics) {
		return {ok = false}
	}
	return Check_Value{spelling = spelling, poisoned = true, ok = true}
}

// Composes the declaration inference note naming the variable
// whose type cannot be inferred after a `^` misuse.
@(private="package", require_results)
check_compose_infer_note :: proc(out: []u8, name: string) -> (string, bool) {
	before := "\tThe type of the variable '"
	after := "' cannot be inferred as a type and does not have a default type"
	need := len(before) + len(name) + len(after)
	if need > len(out) {
		return "", false
	}
	at := copy(out, before)
	at += copy(out[at:], name)
	at += copy(out[at:], after)
	return string(out[:at]), true
}

// Composes the second loop-iteration note naming the variable for
// `for &<name> in ...`, with the `key, ` prefix for map loops.
@(private="package", require_results)
check_compose_for_note :: proc(out: []u8, name: string, keyed: bool) -> (string, bool) {
	before := "\t            Prefer doing 'for "
	key := "key, "
	middle := "&"
	after := " in ...'"
	need := len(before) + len(after) + len(name) + len(middle)
	if keyed {
		need += len(key)
	}
	if need > len(out) {
		return "", false
	}
	at := copy(out, before)
	if keyed {
		at += copy(out[at:], key)
	}
	at += copy(out[at:], middle)
	at += copy(out[at:], name)
	at += copy(out[at:], after)
	return string(out[:at]), true
}

// Reports the loop-iteration notes for an unaddressable loop
// variable: the shared suggestion plus the `for &<name> in ...`
// follow-up, with the map and string wordings where they apply.
@(private="package")
check_report_loop_notes :: proc(state: ^Check_State, span: source.Span, code, message, name: string, mark: Address_Mark) -> bool {
	note_a := "\tSuggestion: Did you want to pass the iterable value to the for statement by pointer to get addressable semantics?"
	note_b := ""
	second: [256]u8
	if mark == .Loop_String {
		note_a = "\tSuggestion: Iterating over a string produces an intermediate 'rune' value which cannot be addressed."
		made, made_ok := check_compose_for_note(second[:], name, false)
		if !made_ok {
			state.error = .Capacity
			return false
		}
		return check_report_notes(state, span, code, message, note_a, made)
	}
	if mark == .Loop_Plain {
		return check_report(state, span, code, message)
	}
	if mark == .Loop_Iterable || mark == .Loop_Map {
		made, made_ok := check_compose_for_note(second[:], name, mark == .Loop_Map)
		if !made_ok {
			state.error = .Capacity
			return false
		}
		note_b = made
	}
	return check_report_notes(state, span, code, message, note_a, note_b)
}

// Evaluates one parsed value expression into a checking operand.
// Parentheses descend; anything outside literals, identifiers, and
// both operator forms stays unsupported for later slices.
@(private="package")
check_eval :: proc(state: ^Check_State, id: syntax.Node_ID, scratch: mem.Allocator) -> Check_Value {
	node, node_ok := check_at(state.active, id)
	if !node_ok {
		return {ok = false}
	}
	spelling, spelling_ok := check_node_text(state, node)
	if !spelling_ok {
		return {ok = false}
	}
	#partial switch node.kind {
	case .Procedure_Expression:
		if state.const_eval {return {ok = false}}
		proc_type, _, bodyless, _ := body_proc_parts(state, state.active, id)
		if !bodyless {return {ok = false}}
		before := state.msg_used
		if !check_proc_convention(state, state.active, proc_type, true) {return {ok = false}}
		if state.msg_used == before {
			span, tags, span_ok := body_bodyless_literal_span(state, state.active, proc_type)
			message := "A procedure literal must have a body"
			if tags {message = "A procedure literal cannot have tags"}
			if !span_ok || !check_report(state, span, TAG_SEM, message) {return {ok = false}}
			if !resolve_has_poly(state.active, proc_type, 0) {
				_, _ = check_proc_type(state, "", state.scope, state.active, proc_type, "", scratch)
				if state.error != .None {return {ok = false}}
			}
		}
		return {spelling = spelling, poisoned = true, ok = true}
	case .Basic_Directive:
		kids: [2]syntax.Node_ID
		if check_children(state.active, id, kids[:]) != 2 {return {ok = false}}
		name, name_ok := check_at(state.active, kids[1])
		hash, hash_ok := check_at(state.active, kids[0])
		if !name_ok || !hash_ok || name.kind != .Name {return {ok = false}}
		text, text_ok := check_node_text(state, name)
		if !text_ok || text != "assert" {return {ok = false}}
		if !check_report(state, hash.span, "SEM038", "'#assert' must be used as a call") {return {ok = false}}
		return {spelling = spelling, poisoned = true, ok = true}
	case .Literal_Expression:
		if int(node.tokens.start) >= len(state.tokens) {
			return {ok = false}
		}
		token := state.tokens[int(node.tokens.start)]
		if u64(token.origin) >= u64(len(state.raw)) {
			return {ok = false}
		}
		raw := state.raw[int(token.origin)]
		#partial switch token.kind {
		case .Integer:
			return check_number(state, raw, true, spelling, scratch)
		case .Float:
			return check_number(state, raw, false, spelling, scratch)
		case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String:
			return check_text_leaf(state, raw, false, spelling)
		case .Rune:
			return check_text_leaf(state, raw, true, spelling)
		case:
			return {ok = false}
		}
	case .Identifier_Expression:
		return check_ident(state, node, spelling)
	case .Binary_Expression:
		before := state.msg_used
		value := check_apply_binary(state, node, id, spelling, scratch)
		if state.error != .None {
			return value
		}
		// Configuration enum comparisons against implicit
		// `.Member` selectors fold here so both conditions and
		// ordinary values see them. Anything reported keeps the
		// failure; silent failures retry the selector shape.
		if !value.ok && !value.deferred && state.msg_used == before {
			folded, deferred, folded_ok := check_fold_selector_compare(state, id, spelling, scratch)
			if state.error != .None {
				return {ok = false}
			}
			if deferred {
				return Check_Value{spelling = spelling, deferred = true, ok = true}
			}
			if folded_ok {
				return folded
			}
		}
		return value
	case .Unary_Expression:
		return check_apply_unary(state, node, id, spelling, scratch)
	case .Parenthesized_Expression:
		sides: [1]syntax.Node_ID
		if check_operands(state, id, sides[:]) != 1 {
			return {ok = false}
		}
		inner := check_eval(state, sides[0], scratch)
		// A parenthesized `^` misuse reifies to an invalid type:
		// the misuse already reported inside, and positions
		// outside treat the whole as a type, not a poisoned value.
		if inner.ok && !inner.deferred && inner.caret_misuse && len(inner.invalid_text) == 0 {
			pooled, pooled_ok := check_pool_copy(state, "^invalid type")
			if !pooled_ok {
				state.error = .Capacity
				return {ok = false}
			}
			inner.caret_misuse = false
			inner.invalid_text = pooled
		}
		// Values spell as written, parentheses included: the
		// folded form stays canonical while diagnostics quote the
		// source shape, matching the reference.
		inner.spelling = spelling
		return inner
	case .Call_Expression:
		return check_generic_call(state, node, id, scratch)
	case .Procedure_Group:
		// Groups outside untyped constant declarations are
		// illegal: declaration roots never reach here because
		// `check_one` exempts them before evaluating. Empty
		// groups stay silent: the post-pass validation owns the
		// empty diagnostic in every position.
		probe: [1]syntax.Node_ID
		if check_operands(state, id, probe[:]) == 0 {
			return {ok = false}
		}
		if !check_report(state, node.span, GROUP_FINDING_CODE, "Illegal use of a procedure group") {
			return {ok = false}
		}
		return {spelling = spelling, poisoned = true, ok = true}
	case .Index_Expression:
		return check_index_expr(state, node, id, scratch)
	case .Type_Assertion_Expression:
		return check_assertion_expr(state, node, id, scratch)
	case .Matrix_Index_Expression:
		return check_matrix_index_expr(state, node, id, scratch)
	case .Dereference_Expression:
		return check_deref_expr(state, node, id, spelling, scratch)
	case .Pointer_Type:
		return check_caret_type_expr(state, node, id, spelling, scratch)
	case .Selector_Expression:
		return check_select_expr(state, node, id, scratch)
	case .Slice_Expression:
		return check_slice_expr(state, node, id, scratch)
	case .Composite_Expression:
		return check_composite_expr(state, node, id, scratch)
	case .Cast_Expression:
		return check_cast_expr(state, node, id, spelling, scratch)
	case .Or_Else_Expression:
		return check_or_else(state, node, id, spelling, scratch, false)
	case .Or_Return_Expression:
		return check_or_return(state, node, id, spelling, scratch)
	case .Or_Branch_Expression:
		return check_or_branch(state, node, id, spelling, scratch)
	case:
		return {ok = false}
	}
	return {ok = false}
}

// One declaration attempt: checked conclusions, deferred dependencies,
// or skipped shapes. Fatal tool failures latch on the state error.
Check_Step :: enum {
	Checked,
	Deferred,
	Skipped,
}

// Reparse a discharged region for semantic checking. Warnings have already
// been published by discharge; only errors or API failures abort this pass.
@(private="package")
check_clean_parse :: proc(state: ^Check_State, range: syntax.Token_Range) -> (root: syntax.Node_ID, ok: bool) {
	if region, found := parsed_unit_region(state.parsed, .Expression, range); found {
		if len(region.nodes) > len(state.nodes) {
			state.error = .Artifact_Failure
			return 0, false
		}
		state.active = region.nodes
		return region.root, true
	}
	parsed, parse_error := parser.parse_expression(state.snapshot, state.tokens, range, state.workspace, false, false, state.nodes, state.messages[state.msg_used:])
	if parse_error != .None || parsed.has_errors {
		state.error = .Artifact_Failure
		return 0, false
	}
	if parsed.node_count > len(state.nodes) || parsed.expression == 0 || int(parsed.expression) > parsed.node_count {
		state.error = .Artifact_Failure
		return 0, false
	}
	state.active = state.nodes[:parsed.node_count]
	return parsed.expression, true
}

// Render a parenthesized type name without source trivia.
@(private="package", require_results)
check_parenthesized_type_name :: proc(state: ^Check_State, root: syntax.Node_ID, out: []u8) -> (string, bool) {
	bare := signature_bare_type_name(state.active, root)
	name, ok := check_at(state.active, bare)
	if !ok { return "", false }
	text, text_ok := check_node_text(state, name)
	if !text_ok { return "", false }
	depth := 0
	current := bare
	for current != root {
		node, node_ok := check_at(state.active, current)
		if !node_ok || node.parent == 0 { return "", false }
		current = node.parent
		parent, parent_ok := check_at(state.active, current)
		if !parent_ok { return "", false }
		if parent.kind == .Parenthesized_Expression { depth += 1 }
		if depth > 32 { return "", false }
	}
	if len(text) + 2 * depth > len(out) { return "", false }
	used := 0
	for _ in 0..<depth { out[used] = '('; used += 1 }
	used += copy(out[used:], text)
	for _ in 0..<depth { out[used] = ')'; used += 1 }
	return string(out[:used]), true
}

// Reports whether an undeclared type name may still resolve: a
// declared-but-untyped name (other than the dependent itself)
// defers to a later fixpoint pass instead of reporting. Anything
// absent, already typed, or self-referential reports at the site.
@(private="package")
check_defer_name :: proc(state: ^Check_State, self: string, name: string) -> bool {
	if len(name) == 0 || name == self {
		return false
	}
	found, lookup_error := semantic.lookup_name(state.artifact, state.scope, name)
	if lookup_error != .None || found == 0 {
		return false
	}
	if check_foreign_library_alias(state, found) {return false}
	symbol_type, type_error := semantic.symbol_type(state.artifact, found)
	return type_error == .None && symbol_type == 0
}

// Outcome of resolving one `enum {...}` type expression: a
// checked enum type, an unsupported shape that falls through
// silently, or a still-untyped dependency that retries later.
Enum_Step :: enum {
	Resolved,
	Unsupported,
	Deferred,
}

// Reports one driver-composed finding, pooling its text. Capacity
// failures latch on the state error.
@(private="package")
check_report :: proc(state: ^Check_State, span: source.Span, code, message: string) -> bool {
	if check_array_extra_same_start(state, span) {return true}
	if state.msg_used >= len(state.messages) {
		state.error = .Capacity
		return false
	}
	text, text_ok := check_pool_copy(state, message)
	if !text_ok {
		state.error = .Capacity
		return false
	}
	state.messages[state.msg_used] = diagnostic.Message{code = code, severity = .Error, primary = span, message = text}
	state.msg_used += 1
	return true
}

@(private="package")
check_array_extra_same_start :: proc(state: ^Check_State, span: source.Span) -> bool {
	return state.array_extra_site.file != 0 && span.file == state.array_extra_site.file && span.start == state.array_extra_site.start
}

// Copies same-site notes onto the already selected array-bounds finding.
@(private="package")
check_array_extra_append_notes :: proc(state: ^Check_State, notes: []string) -> bool {
	if len(notes) == 0 {return true}
	for i in 0..<state.msg_used {
		message := &state.messages[i]
		if message.code != "SEM027" || message.primary != state.array_extra_site {continue}
		if len(message.notes) > 0 {return true}
		if state.note_used + len(notes) > len(state.notes) {state.error = .Capacity; return false}
		first := state.note_used
		for note in notes {
			pooled, ok := check_pool_copy(state, note)
			if !ok {state.error = .Capacity; return false}
			state.notes[state.note_used] = pooled
			state.note_used += 1
		}
		message.notes = state.notes[first:state.note_used]
		return true
	}
	return true
}

// Reports one implicit-`context` name finding for `span`,
// selected by position: outside procedures the
// only-allowed-within shape, in procedures without one the
// not-defined shape, and `for_type` positions inside procedures
// with one the not-a-type shape. All ride the use family
// (`SEM025`), replacing the undeclared shape. Answers false only
// on tool failure.
@(private="package")
check_report_context :: proc(state: ^Check_State, span: source.Span, for_type: bool) -> bool {
	for i in 0..<state.msg_used {
		message := state.messages[i]
		if message.code == "SEM025" && message.primary == span && (message.message == "'context' is only allowed within procedures" || message.message == "'context' has not been defined within this scope" || message.message == "'context' is not a type") { return true }
	}
	if state.proc_depth == 0 {
		return check_report(state, span, "SEM025", "'context' is only allowed within procedures")
	}
	if !state.context_available || !for_type {
		return check_report(state, span, "SEM025", "'context' has not been defined within this scope")
	}
	return check_report(state, span, "SEM025", "'context' is not a type")
}

// Reports one driver-composed warning, pooling its text. Capacity
// failures latch on the state error like the error entry.
@(private="package")
check_report_warning :: proc(state: ^Check_State, span: source.Span, code, message: string) -> bool {
	if state.msg_used >= len(state.messages) {
		state.error = .Capacity
		return false
	}
	text, text_ok := check_pool_copy(state, message)
	if !text_ok {
		state.error = .Capacity
		return false
	}
	state.messages[state.msg_used] = diagnostic.Message{code = code, severity = .Warning, primary = span, message = text}
	state.msg_used += 1
	return true
}

// Reports one driver-composed finding with up to two notes,
// pooling every string. Empty notes are omitted. Capacity
// failures latch on the state error like the noteless entry.
@(private="package")
check_report_notes :: proc(state: ^Check_State, span: source.Span, code, message, note_a, note_b: string) -> bool {
	if state.msg_used >= len(state.messages) {
		state.error = .Capacity
		return false
	}
	text, text_ok := check_pool_copy(state, message)
	if !text_ok {
		state.error = .Capacity
		return false
	}
	first := state.note_used
	if len(note_a) > 0 {
		pooled, pooled_ok := check_pool_copy(state, note_a)
		if !pooled_ok {
			state.error = .Capacity
			return false
		}
		if state.note_used >= len(state.notes) {
			state.error = .Capacity
			return false
		}
		state.notes[state.note_used] = pooled
		state.note_used += 1
	}
	if len(note_b) > 0 {
		pooled, pooled_ok := check_pool_copy(state, note_b)
		if !pooled_ok {
			state.error = .Capacity
			return false
		}
		if state.note_used >= len(state.notes) {
			state.error = .Capacity
			return false
		}
		state.notes[state.note_used] = pooled
		state.note_used += 1
	}
	notes: []string
	if state.note_used > first {
		notes = state.notes[first:state.note_used]
	}
	state.messages[state.msg_used] = diagnostic.Message{code = code, severity = .Error, primary = span, message = text, notes = notes}
	state.msg_used += 1
	return true
}

// Reports one driver-composed finding with a note list, pooling
// every string. Capacity failures latch on the state error like
// the fixed-note entry.
@(private="package")
check_report_note_list :: proc(state: ^Check_State, span: source.Span, code, message: string, notes_in: []string) -> bool {
	if state.msg_used >= len(state.messages) {
		state.error = .Capacity
		return false
	}
	text, text_ok := check_pool_copy(state, message)
	if !text_ok {
		state.error = .Capacity
		return false
	}
	first := state.note_used
	for note in notes_in {
		if len(note) == 0 {
			continue
		}
		pooled, pooled_ok := check_pool_copy(state, note)
		if !pooled_ok {
			state.error = .Capacity
			return false
		}
		if state.note_used >= len(state.notes) {
			state.error = .Capacity
			return false
		}
		state.notes[state.note_used] = pooled
		state.note_used += 1
	}
	notes: []string
	if state.note_used > first {
		notes = state.notes[first:state.note_used]
	}
	state.messages[state.msg_used] = diagnostic.Message{code = code, severity = .Error, primary = span, message = text, notes = notes}
	state.msg_used += 1
	return true
}

// Classifies one evaluated base type for the addressability hop:
// pointers, slices, and maps hold addressable contents, strings
// hold unaddressable bytes, and anything else (including arrays,
// whose addressability depends on the root) contributes nothing.
// Distinct types unwrap toward their base; broken links answer
// None so callers keep the accumulated hop.
@(private="package", require_results)
check_base_hop :: proc(state: ^Check_State, id: semantic.Type_ID) -> Address_Hop {
	if id == 0 {
		return .None
	}
	current, identity_error := semantic.type_identity(state.artifact, id)
	if identity_error != .None || current == 0 {
		return .None
	}
	for _ in 0..=64 {
		info, info_error := semantic.type_info(state.artifact, current)
		if info_error != .None {
			return .None
		}
		#partial switch info.kind {
		case .Pointer, .Slice, .Map:
			return .Pointer
		case .String:
			return .String
		case .Distinct:
			if info.elem_a == 0 {
				return .None
			}
			current = info.elem_a
		case:
			return .None
		}
	}
	return .None
}

// Marks one declared name as unaddressable for later `&`
// decisions. Blank names never mark: their uses already report.
// Lookup or insertion failures latch the state error.
@(private="package")
check_mark_unaddressable :: proc(state: ^Check_State, scope: semantic.Scope_ID, name: string, mark: Address_Mark) -> bool {
	if len(name) == 0 || name == "_" || mark == .None {
		return true
	}
	found, lookup_error := semantic.lookup_name(state.artifact, scope, name)
	if lookup_error != .None || found == 0 {
		state.error = .Artifact_Failure
		return false
	}
	if state.unaddressable == nil {
		state.unaddressable = make(map[semantic.Symbol_ID]Address_Mark, 16, state.allocator)
		if state.unaddressable == nil {
			state.error = .Capacity
			return false
		}
	}
	state.unaddressable[found] = mark
	return true
}

// Marks one reported-absent stub symbol so later uses conclude
// invalid instead of deferring. Insertion failures latch the
// state error.
@(private="package")
check_mark_stubbed :: proc(state: ^Check_State, symbol: semantic.Symbol_ID) -> bool {
	if symbol == 0 {
		return true
	}
	if state.stubbed == nil {
		state.stubbed = make(map[semantic.Symbol_ID]bool, 16, state.allocator)
		if state.stubbed == nil {
			state.error = .Capacity
			return false
		}
	}
	state.stubbed[symbol] = true
	return true
}

// Reports whether one expression subtree mentions an identifier with
// the given name, bounding the descent. Explicit enum values naming
// sibling members defer instead of evaluating, since member
// constants are only recorded once the declaration concludes.
@(private="package", require_results)
check_mentions_name :: proc(nodes: []syntax.Node, text: string, id: syntax.Node_ID, name: string, depth: int) -> bool {
	if depth > 64 || len(name) == 0 {
		return false
	}
	node, node_ok := check_at(nodes, id)
	if !node_ok {
		return false
	}
	if node.kind == .Identifier_Expression &&
	   u64(node.span.end) <= u64(len(text)) &&
	   node.span.start <= node.span.end &&
	   text[node.span.start:node.span.end] == name {
		return true
	}
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 {
		return false
	}
	for i in 0..<count {
		if check_mentions_name(nodes, text, kids[i], name, depth + 1) {
			return true
		}
	}
	return false
}

// Resolves an `enum {...}` type expression into a checked enum type:
// an integer base (explicit, else the default `int`), a member
// scope, evaluated explicit values, and checked entries. Duplicate
// members report `SEM028` and a non-integer base `SEM029`, both with
// reference wording; other explicit-value findings surface at their
// own sites through evaluation. Values naming sibling members defer
// for a later pass, since member constants record at conclusion.
// Anything outside plain identifier names with constant values keeps
// the unchecked path; a still-untyped base name defers when another
// declaration may still type it and reports otherwise. Tool failures
// latch on the state error, which callers check before the step.
@(private="package")
check_enum_type :: proc(state: ^Check_State, scope: semantic.Scope_ID, root: syntax.Node_ID, self: string, scratch: mem.Allocator) -> (type: semantic.Type_ID, step: Enum_Step) {
	nodes := state.active
	node, node_ok := check_at(nodes, root)
	if !node_ok || node.kind != .Enum_Type {
		return 0, .Unsupported
	}
	base_node: syntax.Node_ID
	list: syntax.Node_ID
	kids: [8]syntax.Node_ID
	count := check_children(nodes, root, kids[:])
	if count < 0 {
		return 0, .Unsupported
	}
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return 0, .Unsupported
		}
		#partial switch child.kind {
		case .Operator:
		case .Field_List:
			if list != 0 {
				return 0, .Unsupported
			}
			list = kids[i]
		case:
			if base_node != 0 {
				return 0, .Unsupported
			}
			base_node = kids[i]
		}
	}
	if list == 0 {
		return 0, .Unsupported
	}
	base: semantic.Type_ID
	if base_node != 0 {
		check_type_conventions(state, nodes, base_node)
		resolved, resolve_error := resolve_type(state.artifact, scope, state.snapshot, nodes, base_node, state.description, scratch, &state.matrix_dims)
		if resolve_error == .Undeclared_Name {
			if check_defer_name(state, self, resolved.missing_name) {
				return 0, .Deferred
			}
			_, use_diagnostics, use_error := semantic.check_use(state.artifact, scope, resolved.missing_name, resolved.missing_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if use_error == .Exhausted {
				state.error = .Capacity
				return 0, .Unsupported
			}
			if use_error != .None {
				state.error = .Artifact_Failure
				return 0, .Unsupported
			}
			if !check_drain(state, use_diagnostics) {
				return 0, .Unsupported
			}
			return 0, .Unsupported
		}
		if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
			return 0, .Unsupported
		}
		base = resolved.pattern
	} else {
		integer, integer_error := semantic.artifact_integer(state.artifact, true, 0)
		if integer_error != .None || integer == 0 {
			state.error = .Artifact_Failure
			return 0, .Unsupported
		}
		base = integer
	}
	members, scope_error := semantic.artifact_scope(state.artifact, scope, .Block)
	if scope_error != .None || members == 0 {
		state.error = .Artifact_Failure
		return 0, .Unsupported
	}
	made, made_error := semantic.artifact_enum(state.artifact, members, base)
	if made_error == .Invalid_Kind {
		check_report(state, node.span, "SEM029", "Base type for enumeration must be an integer")
		return 0, .Unsupported
	}
	if made_error != .None || made == 0 {
		state.error = .Artifact_Failure
		return 0, .Unsupported
	}
	item_count := 0
	for candidate in nodes {
		if candidate.parent == list {
			item_count += 1
		}
	}
	items := make([]syntax.Node_ID, item_count, scratch)
	if item_count > 0 && items == nil {
		state.error = .Capacity
		return 0, .Unsupported
	}
	seen := 0
	for candidate, i in nodes {
		if candidate.parent != list {
			continue
		}
		if seen >= item_count {
			state.error = .Artifact_Failure
			return 0, .Unsupported
		}
		items[seen] = syntax.Node_ID(i + 1)
		seen += 1
	}
	if seen != item_count {
		state.error = .Artifact_Failure
		return 0, .Unsupported
	}
	names := make([]string, item_count, scratch)
	if item_count > 0 && names == nil {
		state.error = .Capacity
		return 0, .Unsupported
	}
	for i in 0..<item_count {
		field, field_ok := check_at(nodes, items[i])
		if !field_ok || field.kind != .Enum_Field {
			return 0, .Unsupported
		}
		parts: [4]syntax.Node_ID
		part_count := check_children(nodes, items[i], parts[:])
		if part_count < 0 || (part_count != 1 && part_count != 3) {
			return 0, .Unsupported
		}
		name_node, name_ok := check_at(nodes, parts[0])
		if !name_ok || name_node.kind != .Identifier_Expression {
			return 0, .Unsupported
		}
		name, text_ok := check_node_text(state, name_node)
		if !text_ok || len(name) == 0 {
			return 0, .Unsupported
		}
		names[i] = name
	}
	entries := make([]semantic.Enum_Entry, item_count, scratch)
	if item_count > 0 && entries == nil {
		state.error = .Capacity
		return 0, .Unsupported
	}
	for i in 0..<item_count {
		field, _ := check_at(nodes, items[i])
		entry := semantic.Enum_Entry{name = names[i], span = field.span}
		if names[i][0] >= 'a' && names[i][0] <= 'z' {
			entry.private = true
		}
		parts: [4]syntax.Node_ID
		part_count := check_children(nodes, items[i], parts[:])
		if part_count == 3 {
			equals, equals_ok := check_at(nodes, parts[1])
			if !equals_ok || equals.kind != .Operator {
				return 0, .Unsupported
			}
			for j in 0..<item_count {
				if check_mentions_name(nodes, state.text, parts[2], names[j], 0) {
					return 0, .Deferred
				}
			}
			value := check_eval(state, parts[2], scratch)
			if state.error != .None {
				return 0, .Unsupported
			}
			if !value.ok {
				return 0, .Unsupported
			}
			if value.deferred {
				return 0, .Deferred
			}
			if value.poisoned || value.is_nil || value.operand.constant == 0 {
				return 0, .Unsupported
			}
			entry.value = value.operand.constant
			entry.has_value = true
		}
		entries[i] = entry
	}
	for i in 0..<item_count {
		for j in 0..<i {
			if entries[i].name == entries[j].name {
				tail := "' is already declared in this enumeration"
				composed := make([]u8, len(entries[i].name) + 1 + len(tail), scratch)
				if composed == nil {
					state.error = .Capacity
					return 0, .Unsupported
				}
				composed[0] = '\''
				copy(composed[1:], entries[i].name)
				copy(composed[1 + len(entries[i].name):], tail)
				check_report(state, entries[i].span, "SEM028", string(composed))
				return 0, .Unsupported
			}
		}
	}
	found, check_error := semantic.check_enum_values(state.artifact, made, entries[:], state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if check_error == .Exhausted {
		state.error = .Capacity
		return 0, .Unsupported
	}
	if check_error != .None {
		state.error = .Artifact_Failure
		return 0, .Unsupported
	}
	if !check_drain(state, found) {
		return 0, .Unsupported
	}
	return made, .Resolved
}

// Whether a resolved alias pattern is a `distinct` binding over
// `any` or `typeid`, answering the offending base name. Only the
// direct base counts; anything unresolvable stays silent so callers
// keep their existing shapes.
@(private="package", require_results)
check_distinct_base :: proc(artifact: semantic.Artifact, pattern: semantic.Type_ID) -> (bad: bool, base: string) {
	current, identity_error := semantic.type_identity(artifact, pattern)
	if identity_error != .None || current == 0 {
		return false, ""
	}
	info, info_error := semantic.type_info(artifact, current)
	if info_error != .None || info.kind != .Distinct || info.elem_a == 0 {
		return false, ""
	}
	base_current, base_error := semantic.type_identity(artifact, info.elem_a)
	if base_error != .None || base_current == 0 {
		return false, ""
	}
	base_info, base_info_error := semantic.type_info(artifact, base_current)
	if base_info_error != .None {
		return false, ""
	}
	#partial switch base_info.kind {
	case .Any:
		return true, "any"
	case .Typeid:
		return true, "typeid"
	}
	return false, ""
}

// Composes one distinct-base diagnostic line naming the offending
// base kind into the caller buffer, answering false when it does
// not fit so callers fail closed on capacity.
@(private="package", require_results)
check_compose_distinct_base :: proc(out: []u8, base: string) -> (string, bool) {
	before := "'distinct' cannot be applied to '"
	after := "'"
	need := len(before) + len(base) + len(after)
	if need > len(out) {
		return "", false
	}
	at := copy(out, before)
	at += copy(out[at:], base)
	at += copy(out[at:], after)
	return string(out[:at]), true
}

// Whether a resolved alias pattern is a direct `any` or `typeid`
// base, answering the written name. The node must spell the base
// itself so aliased indirections stay silent; anything
// unresolvable keeps the existing shapes.
@(private="package", require_results)
check_plain_alias_base :: proc(state: ^Check_State, node: syntax.Node, pattern: semantic.Type_ID) -> (bad: bool, base: string) {
	text, text_ok := check_node_text(state, node)
	if !text_ok || (text != "any" && text != "typeid") {
		return false, ""
	}
	current, identity_error := semantic.type_identity(state.artifact, pattern)
	if identity_error != .None || current == 0 {
		return false, ""
	}
	info, info_error := semantic.type_info(state.artifact, current)
	if info_error != .None {
		return false, ""
	}
	if (info.kind == .Any && text == "any") || (info.kind == .Typeid && text == "typeid") {
		return true, text
	}
	return false, ""
}

// Composes one alias-base diagnostic line naming the offending
// written base into the caller buffer, answering false when it
// does not fit so callers fail closed on capacity.
@(private="package", require_results)
check_compose_aliased_base :: proc(out: []u8, base: string) -> (string, bool) {
	before := "'"
	middle := "' cannot be aliased"
	need := len(before) + len(base) + len(middle)
	if need > len(out) {
		return "", false
	}
	at := copy(out, before)
	at += copy(out[at:], base)
	at += copy(out[at:], middle)
	return string(out[:at]), true
}

// Reports whether one alias value names a type transparently: a
// bare identifier, a selector, or parentheses around either. Such
// declarations share the target's identity, so the artifact marks
// them for definition-preferring renderers; every other type
// expression defines its own spelling. Malformed shapes answer
// false so callers keep the definition path.
@(private="package", require_results)
check_alias_root :: proc(nodes: []syntax.Node, id: syntax.Node_ID) -> bool {
	current := id
	for {
		node, node_ok := check_at(nodes, current)
		if !node_ok {
			return false
		}
		#partial switch node.kind {
		case .Identifier_Expression, .Selector_Expression:
			return true
		case .Parenthesized_Expression:
		case:
			return false
		}
		kids: [8]syntax.Node_ID
		count := check_children(nodes, current, kids[:])
		if count < 0 {
			return false
		}
		inner: syntax.Node_ID
		for i := 0; i < count; i += 1 {
			inner_node, inner_ok := check_at(nodes, kids[i])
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

// Answers the goal spelling for one annotation: an identifier
// naming a transparent alias renders its definition while every
// other annotation keeps its written text, matching the reference.
// Anything unreadable, shadowed, rebound, or unrenderable keeps
// the written text so callers never guess.
@(private="package", require_results)
check_alias_goal :: proc(state: ^Check_State, scope: semantic.Scope_ID, nodes: []syntax.Node, type_node: syntax.Node_ID, pattern: semantic.Type_ID, written: string, scratch: mem.Allocator) -> string {
	current := type_node
	for {
		node, node_ok := check_at(nodes, current)
		if !node_ok {
			return written
		}
		if check_type_has_evaluated_array(state, nodes, current, 0) {
			rendered, rendered_ok := semantic.render_member_type(state.artifact, pattern, state.description, scratch)
			if rendered_ok {return rendered}
		}
		if node.kind == .Identifier_Expression {
			name, name_ok := check_node_text(state, node)
			if !name_ok {
				return written
			}
			found, lookup_error := semantic.lookup_name(state.artifact, scope, name)
			if lookup_error != .None || found == 0 {
				return written
			}
			kind, kind_error := semantic.symbol_kind(state.artifact, found)
			if kind_error != .None || kind != .Type_Name {
				return written
			}
			is_alias, alias_error := semantic.symbol_alias(state.artifact, found)
			if alias_error != .None || !is_alias {
				return written
			}
			goal_type, type_error := semantic.symbol_type(state.artifact, found)
			if type_error != .None || goal_type != pattern {
				return written
			}
			rendered, rendered_ok := semantic.render_member_type(state.artifact, pattern, state.description, scratch)
			if !rendered_ok {
				return written
			}
			return rendered
		}
		if node.kind != .Parenthesized_Expression {
			return written
		}
		kids: [8]syntax.Node_ID
		count := check_children(nodes, current, kids[:])
		if count < 0 {
			return written
		}
		inner: syntax.Node_ID
		for i := 0; i < count; i += 1 {
			inner_node, inner_ok := check_at(nodes, kids[i])
			if !inner_ok {
				return written
			}
			if inner_node.kind == .Operator {
				continue
			}
			if inner != 0 {
				return written
			}
			inner = kids[i]
		}
		if inner == 0 {
			return written
		}
		current = inner
	}
}

// Finds cached array lengths through written array, pointer, slice, and map wrappers.
@(private="package")
check_type_has_evaluated_array :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, depth: int) -> bool {
	if state.matrix_dims == nil || depth >= 32 {return false}
	node, ok := check_at(nodes, id)
	if !ok {return false}
	if node.kind == .Array_Type {
		if entry, found := state.matrix_dims[node.span]; found && entry.status == .Array_Count {return true}
	} else if node.kind != .Pointer_Type && node.kind != .Slice_Type && node.kind != .Map_Type && node.kind != .Type_Parameters && node.kind != .Parenthesized_Expression {return false}
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 {return false}
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {return false}
		if child.kind == .Operator || (child.kind == .Type_Parameters && node.kind == .Array_Type) {continue}
		if check_type_has_evaluated_array(state, nodes, kids[i], depth + 1) {return true}
	}
	return false
}

// Tries one `::` value as a named type: a value resolving cleanly
// as a type rekindles the symbol to a type name and assigns the
// type, concluding the declaration. Anything unresolvable falls
// through to value checking, preserving the unchecked path.
@(private="package")
check_type_alias :: proc(state: ^Check_State, index: int, root: syntax.Node_ID, scratch: mem.Allocator) -> (handled: bool, status: Check_Step) {
	if resolve_has_poly(state.active, root, 0) {
		return false, .Checked
	}
	if kind, kind_ok := check_at(state.active, root); kind_ok && kind.kind == .Enum_Type {
		made, step := check_enum_type(state, state.scope, root, state.decls[index].name, scratch)
		if state.error != .None {
			return true, .Skipped
		}
		switch step {
		case .Resolved:
			if kind_error := semantic.artifact_assign_symbol_kind(state.artifact, state.symbols[index], .Type_Name); kind_error != .None {
				state.error = .Artifact_Failure
				return true, .Skipped
			}
			if assign_error := semantic.artifact_assign_symbol_type(state.artifact, state.symbols[index], made); assign_error != .None {
				state.error = .Artifact_Failure
				return true, .Skipped
			}
			return true, .Checked
		case .Deferred:
			return true, .Deferred
		case .Unsupported:
			return false, .Checked
		}
	}
	if check_pending_map_key(state, state.scope, state.active, root, state.decls[index].name, scratch, 0) { return true, .Deferred }
	zero_array_alias := false
	if node, ok := check_at(state.active, root); ok && node.kind == .Array_Type {
		zero_array_alias = check_array_annotation_zero(state, state.active, root, scratch)
		if state.error != .None {return true, .Skipped}
	}
	zero_signature := false
	if node, ok := check_at(state.active, root); ok && node.kind == .Procedure_Type {
		info: Sig_Info
		if generic_read_signature(state, state.active, root, &info) {
			zero_parameters: [32]bool
			any_zero_parameter := false
			for i in 0..<info.param_count {
				parameter := info.params[i]
				zero := check_pointer_annotation_zero(state, state.active, parameter.types, scratch)
				zero_parameters[i] = zero
				any_zero_parameter = any_zero_parameter || zero
				if zero && info.param_count == 1 && info.result_count == 0 && parameter.name_count == 1 && !parameter.no_alias && !parameter.by_ptr && !parameter.no_capture && !parameter.any_int {
					if parameter.default == 0 {
						zero_signature = true
					} else if parameter.names[0].text != "nil" {
						default_node, default_ok := check_at(state.active, offset_strip_parens(state, parameter.default))
						if default_ok && default_node.kind == .Identifier_Expression {
							text, text_ok := check_node_text(state, default_node)
							if text_ok && text == "nil" && !check_select_pending(state, text) {
								symbol, err := semantic.lookup_name(state.artifact, state.scope, text)
								if (err == .None || err == .Unresolved) && symbol == 0 {zero_signature = true}
								if err != .None && err != .Unresolved {state.error = .Artifact_Failure}
							}
						}
					}
				}
			}
			if any_zero_parameter && info.param_count > 1 && info.result_count == 0 {
				all_checked, any_plain := true, false
				for i in 0..<info.param_count {
					parameter := info.params[i]
					if parameter.name_count != 1 || parameter.default != 0 || parameter.no_alias || parameter.by_ptr || parameter.no_capture || parameter.any_int {all_checked = false; continue}
					name := parameter.names[0].text
					if name == "" || name == "_" {all_checked = false}
					for j in 0..<i {if info.params[j].name_count != 1 || info.params[j].names[0].text == name {all_checked = false}}
					if zero_parameters[i] {continue}
					any_plain = true
					if !check_simple_proctype_part(state, state.active, parameter.types) {all_checked = false; continue}
					part, part_error := resolve_type(state.artifact, state.scope, state.snapshot, state.active, parameter.types, state.description, scratch, &state.matrix_dims)
					if part_error == .Artifact_Failure {state.error = .Artifact_Failure; return true, .Skipped}
					if part_error != .None || part.pattern == 0 || part.spec != 0 {all_checked = false}
				}
				if any_plain {
					for i in 0..<info.param_count {if info.params[i].name_count == 1 && (info.params[i].names[0].text == "int" || info.params[i].names[0].text == "bool") {all_checked = false}}
				}
				if all_checked {zero_signature = true}
			}
			for i in 0..<info.result_count {
				zero := check_pointer_annotation_zero(state, state.active, info.results[i].types, scratch)
				if zero && info.param_count == 0 && info.result_count == 1 && info.results[i].name_count <= 1 && info.results[i].default == 0 {zero_signature = true}
			}
			if state.error != .None {return true, .Skipped}
		}
	}
	check_type_conventions(state, state.active, root)
	resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, state.active, root, state.description, scratch, &state.matrix_dims)
	if resolve_error == .Undeclared_Name && check_defer_name(state, state.decls[index].name, resolved.missing_name) {
		return true, .Deferred
	}
	if resolve_error == .Undeclared_Name && resolved.missing_name != state.decls[index].name {
		root_node, root_ok := check_at(state.active, root)
		if root_ok && root_node.kind == .Procedure_Type {
			if resolved.missing_name == "context" {
				if !recovery_report_missing(state, state.active, root, resolved) {return true, .Skipped}
			} else if !check_proc_report_undeclared(state, state.scope, resolved.missing_name, resolved.missing_span) {return true, .Skipped}
			info: Sig_Info
			if generic_read_signature(state, state.active, root, &info) {
				for i in 0..<info.param_count {
					if info.params[i].types == 0 {continue}
					part, part_error := resolve_type(state.artifact, state.scope, state.snapshot, state.active, info.params[i].types, state.description, scratch, &state.matrix_dims)
					if part_error == .Artifact_Failure {state.error = .Artifact_Failure; return true, .Skipped}
					if part_error != .Undeclared_Name || part.missing_name == state.decls[index].name {continue}
					if check_defer_name(state, state.decls[index].name, part.missing_name) {return true, .Deferred}
					if part.missing_name == "context" {
						if !recovery_report_missing(state, state.active, root, part) {return true, .Skipped}
					} else if !check_proc_report_undeclared(state, state.scope, part.missing_name, part.missing_span) {return true, .Skipped}
					if check_invalid_proctype_default(state, info.params[:info.param_count], i, part, scratch) {return true, .Deferred}
					if state.error != .None {return true, .Skipped}
				}
			}
			return true, .Checked
		}
	}
	if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
		if resolve_error == .Unsupported_Shape && zero_array_alias && check_decl_name_unreferenced(state, state.decls[index]) {return true, .Checked}
		if resolve_error == .Unsupported_Shape && zero_signature {return true, .Checked}
		return false, .Checked
	}
	simple_default, default_pending := check_simple_proctype_default(state, state.active, root, state.decls[index].name)
	if state.error != .None {return true, .Skipped}
	if default_pending {return true, .Deferred}
	if simple_default {
		checked, checked_ok := check_proc_type(state, state.decls[index].name, state.scope, state.active, root, "", scratch)
		if state.error != .None {return true, .Skipped}
		if checked_ok {resolved.pattern = checked}
	}
	// A `distinct` binding over `any` or `typeid` reports where
	// formed and still records, so follow-on uses stay quiet
	// through the existing unwrapping paths. A direct `any` or
	// `typeid` base reports the alias shape instead; aliased bases
	// stay silent so unprobed indirections keep their shapes.
	if root_node, root_ok := check_at(state.active, root); root_ok {
		if bad, base := check_distinct_base(state.artifact, resolved.pattern); bad {
			buffer: [64]u8
			message, message_ok := check_compose_distinct_base(buffer[:], base)
			if !message_ok {
				state.error = .Capacity
				return true, .Skipped
			}
			if !check_report(state, root_node.span, "SEM031", message) {
				return true, .Skipped
			}
		} else if alias_bad, alias_base := check_plain_alias_base(state, root_node, resolved.pattern); alias_bad {
			alias_buffer: [64]u8
			alias_message, alias_ok := check_compose_aliased_base(alias_buffer[:], alias_base)
			if !alias_ok {
				state.error = .Capacity
				return true, .Skipped
			}
			if !check_report(state, root_node.span, "SEM031", alias_message) {
				return true, .Skipped
			}
		}
	}
	if kind_error := semantic.artifact_assign_symbol_kind(state.artifact, state.symbols[index], .Type_Name); kind_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	if assign_error := semantic.artifact_assign_symbol_type(state.artifact, state.symbols[index], resolved.pattern); assign_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	// A bare type name shares the target's identity while every
	// other type expression defines its own spelling.
	if check_alias_root(state.active, root) {
		if mark_error := semantic.artifact_mark_symbol_alias(state.artifact, state.symbols[index]); mark_error != .None {
			state.error = .Artifact_Failure
			return true, .Skipped
		}
	}
	return true, .Checked
}

// Selects plain procedure types with bounded defaults for signature checking.
@(private="package")
check_simple_proctype_default :: proc(state: ^Check_State, nodes: []syntax.Node, root: syntax.Node_ID, self: string) -> (bool, bool) {
	node, node_ok := check_at(nodes, root)
	if !node_ok || node.kind != .Procedure_Type {return false, false}
	info: Sig_Info
	if !generic_read_signature(state, nodes, root, &info) || info.param_count == 0 || info.result_count > 1 {return false, false}
	if info.result_count == 1 {
		if info.result.default != 0 || !check_simple_proctype_part(state, nodes, info.result.types) {return false, false}
	}
	has_default, pending := false, false
	for i in 0..<info.param_count {
		parameter := info.params[i]
		if parameter.name_count != 1 || parameter.names[0].text == "" || parameter.no_alias || parameter.by_ptr || parameter.no_capture || parameter.any_int || !check_simple_proctype_part(state, nodes, parameter.types) {return false, false}
		if parameter.default == 0 {continue}
		has_default = true
		visited := 0
		has_division := false
		default_id := offset_strip_parens(state, parameter.default)
		if !check_simple_proctype_expr(state, nodes, default_id, &info, i, self, &pending, &visited, &has_division, false, 0) {return false, false}
		if has_division {
			visited = 0
			if !check_simple_proctype_expr(state, nodes, default_id, &info, i, self, &pending, &visited, &has_division, true, 0) {return false, false}
		}
	}
	return has_default && !pending, pending
}

@(private="package")
check_simple_proctype_expr :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, info: ^Sig_Info, index: int, self: string, pending: ^bool, visited: ^int, has_division: ^bool, constant_only: bool, depth: int) -> bool {
	if depth > 64 || visited^ >= 128 {return false}
	visited^ += 1
	node, node_ok := check_at(nodes, id)
	if !node_ok {return false}
	#partial switch node.kind {
	case .Parenthesized_Expression:
		kids: [4]syntax.Node_ID
		count := check_children(nodes, id, kids[:])
		if count < 0 {return false}
		inner: syntax.Node_ID
		for i in 0..<count {
			child, ok := check_at(nodes, kids[i])
			if !ok {return false}
			if child.kind == .Operator {continue}
			if inner != 0 {return false}
			inner = kids[i]
		}
		return inner != 0 && check_simple_proctype_expr(state, nodes, inner, info, index, self, pending, visited, has_division, constant_only, depth + 1)
	case .Unary_Expression:
		kids: [2]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 2 {return false}
		op, ok := check_at(nodes, kids[0])
		if !ok || op.kind != .Operator {return false}
		text, text_ok := check_node_text(state, op)
		return text_ok && (text == "+" || text == "-" || text == "!") && check_simple_proctype_expr(state, nodes, kids[1], info, index, self, pending, visited, has_division, constant_only, depth + 1)
	case .Binary_Expression:
		kids: [3]syntax.Node_ID
		if check_children(nodes, id, kids[:]) != 3 {return false}
		op, ok := check_at(nodes, kids[1])
		if !ok || op.kind != .Operator {return false}
		text, text_ok := check_node_text(state, op)
		if !text_ok {return false}
		if text == "/" || text == "%" {has_division^ = true}
		_, mapped := check_binary_op(text)
		return mapped && check_simple_proctype_expr(state, nodes, kids[0], info, index, self, pending, visited, has_division, constant_only, depth + 1) && check_simple_proctype_expr(state, nodes, kids[2], info, index, self, pending, visited, has_division, constant_only, depth + 1)
	case .Identifier_Expression, .Literal_Expression:
		text, text_ok := check_node_text(state, node)
		if !text_ok || len(text) == 0 {return false}
		if node.kind == .Literal_Expression {
			for i in 0..<len(text) {if text[i] < '0' || text[i] > '9' {return false}}
			return true
		}
		for previous in info.params[:index] {if previous.names[0].text == text {return !constant_only}}
		for later in info.params[index:info.param_count] {if later.name_count > 0 && later.names[0].text == text {return false}}
		if text == "context" {return false}
		symbol, err := semantic.lookup_name(state.artifact, state.scope, text)
		if err != .None && err != .Unresolved {state.error = .Artifact_Failure; return false}
		if symbol == 0 {
			if check_select_pending(state, text) {pending^ = true; return true}
			if text == "nil" {return !constant_only}
			if text == "true" || text == "false" {return true}
			resolver := Resolver{artifact = state.artifact}
			_, builtin := resolve_builtin(&resolver, text)
			return builtin && depth == 0
		}
		constant_value, constant := state.const_values[symbol]
		type_id, type_error := semantic.symbol_type(state.artifact, symbol)
		if type_error != .None {state.error = .Artifact_Failure; return false}
		kind, kind_error := semantic.symbol_kind(state.artifact, symbol)
		if kind_error != .None {state.error = .Artifact_Failure; return false}
		if depth > 0 && kind == .Type_Name {return false}
		if !constant && type_id == 0 {
			if text != self && !recovery_failed_symbol(state, text) {pending^ = true; return true}
			return false
		}
		if constant_only && (!constant || constant_value.constant == 0) {return false}
		return true
	}
	return false
}

@(private="package")
check_simple_proctype_part :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> bool {
	node, node_ok := check_at(nodes, id)
	if !node_ok {return false}
	text, text_ok := check_node_text(state, node)
	return text_ok && (text == "int" || text == "bool" || text == "^int")
}

// Checks simple defaults only when the entire parameter type is invalid.
@(private="package")
check_invalid_proctype_default :: proc(state: ^Check_State, parameters: []Sig_Param, index: int, missing: Resolve_Result, scratch: mem.Allocator) -> bool {
	parameter := parameters[index]
	if parameter.default == 0 {return false}
	type_id := signature_bare_type_name(state.active, parameter.types)
	type_node, type_ok := check_at(state.active, type_id)
	if !type_ok || type_node.span != missing.missing_span {return false}
	default_id := offset_strip_parens(state, parameter.default)
	default_node, default_ok := check_at(state.active, default_id)
	if !default_ok {return false}
	spelling, spelling_ok := check_node_text(state, default_node)
	if !spelling_ok || len(spelling) == 0 {return false}
	previous_type: semantic.Type_ID
	previous_parameter := false
	if default_node.kind == .Identifier_Expression {
		if spelling == "context" {return false}
		for other in parameters[:index] {
			for i in 0..<other.name_count {
				if other.names[i].text != spelling {continue}
				previous_parameter = true
				if other.types == 0 {return false}
				resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, state.active, other.types, state.description, scratch, &state.matrix_dims)
				if resolve_error == .Artifact_Failure {state.error = .Artifact_Failure; return false}
				if resolve_error == .Undeclared_Name && check_defer_name(state, "", resolved.missing_name) {return true}
				if resolve_error == .Undeclared_Name {
					bare, bare_ok := check_at(state.active, signature_bare_type_name(state.active, other.types))
					if bare_ok && bare.span == resolved.missing_span {
						found, err := semantic.check_parameter_default_reference(default_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
						if err != .None { _ = check_reported(state, found, err); return false }
						for j in 0..<state.msg_used {
							message := state.messages[j]
							if found > 0 && message.code == state.wire_messages[0].code && message.primary == default_node.span && message.message == state.wire_messages[0].message {return false}
						}
						_ = check_reported(state, found, err)
					}
					return false
				}
				if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {return false}
				previous_type = resolved.pattern
			}
		}
	} else if default_node.kind == .Literal_Expression {
		for i in 0..<len(spelling) {if spelling[i] < '0' || spelling[i] > '9' {return false}}
	} else {return false}
	for i in 0..<state.msg_used {
		message := state.messages[i]
		if message.code == "SEM025" && message.primary == default_node.span {return false}
	}
	value: Check_Value
	if previous_parameter {
		value = Check_Value{operand = {type = previous_type}, ok = true}
	} else {
		value = check_eval(state, default_id, scratch)
	}
	if value.deferred {return true}
	if state.error != .None || !value.ok || value.poisoned {return false}
	if value.is_type {
		found, err := semantic.check_ambiguous_type_value(spelling, default_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if err != .None { _ = check_reported(state, found, err); return false }
		for i in 0..<state.msg_used {
			message := state.messages[i]
			if found > 0 && message.code == state.wire_messages[0].code && message.primary == default_node.span && message.message == state.wire_messages[0].message {return false}
		}
		_ = check_reported(state, found, err)
		return false
	}
	found, err := semantic.check_invalid_parameter_default(state.artifact, value.operand, value.is_nil, default_node.span, spelling, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if err != .None { _ = check_reported(state, found, err); return false }
	for i in 0..<state.msg_used {
		message := state.messages[i]
		if found > 0 && message.code == state.wire_messages[0].code && message.primary == default_node.span && message.message == state.wire_messages[0].message {return false}
	}
	_ = check_reported(state, found, err)
	return false
}

// Checks one collected declaration: resolves an explicit type,
// evaluates the value, and declares the names. Undeclared type names
// report once at the type site; nil initializers take the
// driver-composed shape at the name point; poisoned values conclude
// without follow-ons; inferred types assign back to the symbol so
// later passes see forward references.
@(private="package")
check_one :: proc(state: ^Check_State, index: int) -> Check_Step {
	decl := state.decls[index]
	if decl.foreign_group != 0 && decl.foreign_group - 1 != index {
		owner := decl.foreign_group - 1
		if owner < 0 || owner >= len(state.decls) || !state.done[owner] {return .Deferred}
		type_id, type_error := semantic.symbol_type(state.artifact, state.symbols[owner])
		if type_error != .None {state.error = .Artifact_Failure; return .Skipped}
		if type_id == 0 {
			if state.stubbed != nil {
				if _, marked := state.stubbed[state.symbols[owner]]; marked {
					if !check_mark_stubbed(state, state.symbols[index]) {return .Skipped}
					return .Checked
				}
			}
			return .Skipped
		}
		if semantic.artifact_assign_symbol_type(state.artifact, state.symbols[index], type_id) != .None {state.error = .Artifact_Failure; return .Skipped}
		return .Checked
	}
	// Declaration-local scratch grows with the checked expression.
	scratch_arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&scratch_arena, state.allocator, state.allocator)
	defer mem.dynamic_arena_destroy(&scratch_arena)
	scratch := mem.dynamic_arena_allocator(&scratch_arena)
	decl_scratch := scratch
	// Non-variable foreign declarations take the foreign path:
	// signatures resolve their procedure type with no body walk,
	// and rejected shapes report their reference wording.
	// Foreign variables share the ordinary paths below.
	if decl.foreign_kind != .None && decl.foreign_kind != .Var {
		handled, status := check_foreign_one(state, index, scratch)
		_ = handled
		return status
	}
	attributed_alias := false
	attributed_library := false
	attributed_proc: semantic.Symbol_ID
	if decl.foreign_kind == .None && decl.form == .Constant && !decl.has_type && decl.has_value && decl.attr_wrapper != 0 {
		saved_active := state.active
		root, parsed := check_clean_parse(state, decl.value_range)
		if !parsed {return .Skipped}
		library := check_foreign_library_alias_target(state, state.scope, state.active, root)
		procedure, is_procedure := check_proc_symbol(state, body_unwrap_value(state.active, root))
		state.active = saved_active
		if state.error != .None {return .Skipped}
		if library || is_procedure {
			span, span_ok := check_alias_attribute_span(state, state.outline, decl.attr_wrapper)
			if span_ok {
				attributed_alias = true
				attributed_library, attributed_proc = library, procedure
				already := false
				for message in state.messages[:state.msg_used] {
					if message.code == ATTR_SEM && message.primary == span && message.message == "Constant alias declarations cannot have attributes" {already = true; break}
				}
				if !already && !check_report(state, span, ATTR_SEM, "Constant alias declarations cannot have attributes") {return .Skipped}
			}
		}
	}
	// File attributes on non-procedure values validate now;
	// procedures validate with their signature in generic_declare.
	// Type aliases (`T :: proc...`) validate here as non-procs so
	// misplaced attributes report Unknown per the reference.
	// Zero-form declarations (`x: int`) carry attributes despite
	// having no value range.
	if decl.attr_wrapper != 0 {
		first_proc := false
		if decl.has_value && int(decl.value_range.start) < len(state.tokens) {
			first_proc = state.tokens[int(decl.value_range.start)].kind == .Kw_Proc
		}
		if !first_proc {
			if decl.foreign_kind != .None {
				nodes := decl.attr_nodes
				if nodes == nil {
					nodes = state.outline
				}
				proc_span := decl.decl_span
				if span, span_ok := check_foreign_proc_span(nodes, decl.node); span_ok {
					proc_span = span
				}
				recognized := decl.foreign_kind == .Proc_Sig || decl.foreign_kind == .Proc_Body || decl.foreign_kind == .Var || decl.foreign_kind == .Var_Default
				is_proc := decl.foreign_kind == .Proc_Sig || decl.foreign_kind == .Proc_Body
				flags, attr_reported, attr_wait := check_foreign_attr_policy(state, nodes, decl.attr_wrapper, decl.decl_span, decl.name_span, proc_span, is_proc, recognized, scratch)
				if state.error != .None {
					return .Skipped
				}
				if attr_wait {
					return .Deferred
				}
				state.decls[index].attr_flags = flags
				state.decls[index].has_attr = true
				check_record_attr_symbol(state, state.symbols[index], flags)
				if state.error != .None {
					return .Skipped
				}
				_ = attr_reported
			} else {
				flags, attr_reported, attr_wait := check_file_attr_policy(state, state.outline, decl.attr_wrapper, decl.decl_span, decl.value_span, false, decl.form == .Constant, scratch, attributed_alias)
				if state.error != .None {
					return .Skipped
				}
				if attr_wait {
					return .Deferred
				}
				state.decls[index].attr_flags = flags
				state.decls[index].has_attr = true
				check_record_attr_symbol(state, state.symbols[index], flags)
				if state.error != .None {
					return .Skipped
				}
				_ = attr_reported
			}
		}
	}
	if attributed_alias {
		if attributed_library {
			if !check_record_foreign_library_alias(state, state.symbols[index]) {return .Skipped}
			return .Checked
		}
	}
	is_const := decl.form == .Constant
	declared: semantic.Type_ID
	declared_spelling := ""
	if decl.has_type {
		scratch: [8]diagnostic.Message
		parsed: parser.Type_Result
		parse_error: parser.Expression_Error
		type_nodes: []syntax.Node
		foreign_root: syntax.Node_ID
		foreign_needed := 0
		foreign_retained := false
		if decl.foreign_kind == .Var {
			capacity, valid := parser.expression_workspace_capacity(state.workspace)
			if valid && decl.type_range.start <= decl.type_range.end && u64(decl.type_range.end - decl.type_range.start) <= u64(capacity) {
				foreign_root, foreign_needed, foreign_retained = parsed_foreign_type(state.parsed, decl.attr_nodes, decl.node, decl.type_range, false)
			}
		}
		if retained, found := parsed_unit_region(state.parsed, .Type, decl.type_range); found {
			parsed = {node_count = len(retained.nodes), diagnostic_count = retained.diagnostics, type_node = retained.root}
			type_nodes = retained.nodes
		} else if foreign_retained {
			parsed = {node_count = foreign_needed, type_node = foreign_root}
			if foreign_needed <= len(state.nodes) {
				if decl.type_range.start >= decl.type_range.end || u64(decl.type_range.end) >= u64(len(state.tokens)) {state.error = .Artifact_Failure; return .Skipped}
				type_nodes = decl.attr_nodes
			}
		} else {
			parsed, parse_error = parser.parse_type(state.snapshot, state.tokens, decl.type_range, state.workspace, false, state.nodes, scratch[:])
			if parse_error == .None && parsed.node_count >= 0 && parsed.node_count <= len(state.nodes) {type_nodes = state.nodes[:parsed.node_count]}
		}
		if parse_error != .None || parsed.has_errors || parsed.diagnostic_count > 0 || parsed.node_count < 0 || parsed.node_count > len(state.nodes) {
			state.error = .Artifact_Failure
			return .Skipped
		}
		if check_pending_map_key(state, state.scope, type_nodes, parsed.type_node, decl.name, decl_scratch, 0) { return .Deferred }
		before_type := state.msg_used
		zero_array := false
		if decl.form == .Zero || (check_decl_empty_composite(state, decl) && check_decl_name_unreferenced(state, decl)) {
			zero_array = check_array_annotation_zero(state, type_nodes, parsed.type_node, decl_scratch)
		}
		zero_divisor := check_pointer_annotation_zero(state, type_nodes, parsed.type_node, decl_scratch)
		if state.error != .None {return .Skipped}
		check_type_conventions(state, type_nodes, parsed.type_node)
		resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, type_nodes, parsed.type_node, state.description, decl_scratch, &state.matrix_dims)
		if resolve_error == .Undeclared_Name {
			group_self := false
			if decl.foreign_group != 0 {
				found, lookup_error := semantic.lookup_name(state.artifact, state.scope, resolved.missing_name)
				if lookup_error != .None && lookup_error != .Unresolved {state.error = .Artifact_Failure; return .Skipped}
				for member, member_index in state.decls {
					if found != 0 && member.foreign_group == decl.foreign_group && state.symbols[member_index] == found {group_self = true; break}
				}
			}
			if !group_self && check_defer_name(state, decl.name, resolved.missing_name) {
				return .Deferred
			}
			// The implicit `context` name never resolves as a type:
			// report its own shape instead of the undeclared one.
			if resolved.missing_name == "context" {
				if !check_report_context(state, resolved.missing_span, true) {
					state.error = .Capacity
					return .Skipped
				}
			} else if group_self {
				found, err := semantic.check_failed_type_name(resolved.missing_name, resolved.missing_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, found, err) {return .Skipped}
			} else if !check_proc_report_undeclared(state, state.scope, resolved.missing_name, resolved.missing_span) {
				return .Skipped
			}
			if decl.foreign_group != 0 && !check_mark_stubbed(state, state.symbols[index]) {return .Skipped}
			if decl.form != .Zero {
				value_root, value_ok := check_clean_parse(state, decl.value_range)
				if !value_ok { return .Skipped }
				if check_invalid_pointer_value_name(state, value_root, is_const) {
					if state.error != .None { return .Skipped }
					return .Checked
				}
				if check_invalid_pointer_literal(state, value_root, is_const, decl_scratch) {
					if state.error != .None { return .Skipped }
					return .Checked
				}
				value := check_eval(state, value_root, decl_scratch)
				if state.error != .None || !value.ok { return .Skipped }
				if value.deferred { return .Deferred }
				if !is_const && value.is_type && !value.poisoned {
					spelling := value.spelling
					buffer: [2048]u8
					if rendered, ok := check_parenthesized_type_name(state, value_root, buffer[:]); ok { spelling = rendered }
					found, err := semantic.check_ambiguous_type_value(spelling, decl.value_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
					if !check_reported(state, found, err) { return .Skipped }
				} else if !is_const && value.poisoned && len(value.invalid_text) > 0 {
					leaf, pointer_depth := check_pointer_type_name_chain(state, value_root)
					if leaf != 0 && pointer_depth > 0 {
						buffer: [2048]u8
						used := 0
						if check_render_pointer_name(state, value_root, buffer[:], &used, 0) {
							found, err := semantic.check_ambiguous_type_value(string(buffer[:used]), decl.value_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
							if !check_reported(state, found, err) { return .Skipped }
						}
					}
				} else if is_const && value.is_type && !value.poisoned {
					bare := signature_bare_type_name(state.active, value_root)
					name, name_ok := check_at(state.active, bare)
					if name_ok {
						rendered, rendered_ok := semantic.render_deref_type(state.artifact, value.operand.type, state.description, decl_scratch)
						if rendered_ok {
							found, err := semantic.check_constant_type_value(rendered, name.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
							if !check_reported(state, found, err) { return .Skipped }
						}
					}
				} else if is_const && value.poisoned && len(value.invalid_text) > 0 {
					inner := offset_strip_parens(state, value_root)
					node, node_ok := check_at(state.active, inner)
					kids: [2]syntax.Node_ID
					if node_ok && node.kind == .Pointer_Type && check_children(state.active, inner, kids[:]) == 2 {
						leaf, depth := check_pointer_type_name_chain(state, kids[1])
						if leaf == 0 { return .Checked }
						resolved_value, value_resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, state.active, inner, state.description, decl_scratch, &state.matrix_dims)
						if value_resolve_error == .None && resolved_value.pattern != 0 && resolved_value.spec == 0 {
							rendered, rendered_ok := semantic.render_deref_type(state.artifact, resolved_value.pattern, state.description, decl_scratch)
							if rendered_ok {
								found, err := semantic.check_constant_type_value(rendered, node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
								if !check_reported(state, found, err) { return .Skipped }
							}
						} else if len(value.invalid_text) == depth + 1 + len("invalid type") && value.invalid_text[depth + 1:] == "invalid type" {
							leaf_node, leaf_ok := check_at(state.active, leaf)
							reported := false
							if leaf_ok {
								for i in 0..<state.msg_used {
									message := state.messages[i]
									if message.code == "SEM025" && message.primary == leaf_node.span && (message.message == "'nil' used as a type when not a type" || message.message == "'context' is only allowed within procedures" || message.message == "'_' cannot be used as a value" || (len(message.message) >= 17 && message.message[:17] == "Undeclared name: ")) { reported = true; break }
								}
							}
							if reported {
								found, err := semantic.check_constant_type_value(value.invalid_text, node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
								if !check_reported(state, found, err) { return .Skipped }
							}
						}
					}
				}
			}
			return .Checked
		}
		if resolve_error != .None || resolved.spec != 0 {
			if decl.foreign_group != 0 && semantic.reported_zero_divisor(state.messages[before_type:state.msg_used]) {
				if !check_mark_stubbed(state, state.symbols[index]) {return .Skipped}
				return .Checked
			}
			if resolve_error == .Unsupported_Shape && zero_array && check_decl_name_unreferenced(state, decl) {return .Checked}
			if resolve_error == .Unsupported_Shape && zero_divisor {
				if decl.form == .Zero {return .Checked}
				if decl.form == .Typed {
					root, parsed_ok := check_clean_parse(state, decl.value_range)
					if parsed_ok {
						value, value_ok := check_at(state.active, offset_strip_parens(state, root))
						if value_ok && value.kind == .Identifier_Expression {
							text, text_ok := check_node_text(state, value)
							if text_ok && text == "nil" && !check_select_pending(state, text) {
								symbol, lookup_error := semantic.lookup_name(state.artifact, state.scope, text)
								if (lookup_error == .None || lookup_error == .Unresolved) && symbol == 0 {return .Checked}
								if lookup_error != .None && lookup_error != .Unresolved {state.error = .Artifact_Failure}
							}
						}
					}
				}
			}
			return .Skipped
		}
		declared = resolved.pattern
		declared_spelling = check_alias_goal(state, state.scope, type_nodes, parsed.type_node, resolved.pattern, resolved.spelling, decl_scratch)
	}
	names := [1]semantic.Declare_Name{{decl.name, decl.name_span}}
	types: [1]semantic.Type_ID
	if decl.form == .Zero {
		if declared == 0 {
			return .Skipped
		}
		found, declare_error := semantic.check_declare(state.artifact, names[:], declared, declared_spelling, nil, false, is_const, decl.decl_span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], types[:])
		if declare_error == .Exhausted {
			state.error = .Capacity
			return .Skipped
		}
		if declare_error != .None {
			state.error = .Artifact_Failure
			return .Skipped
		}
		if !check_drain(state, found) {
			return .Skipped
		}
		if types[0] != 0 {
			if assign_error := semantic.artifact_assign_symbol_type(state.artifact, state.symbols[index], types[0]); assign_error != .None {
				state.error = .Artifact_Failure
				return .Skipped
			}
		}
		return .Checked
	}
	root: syntax.Node_ID
	proc_target := attributed_proc
	if !attributed_alias {
		parsed, parse_ok := check_clean_parse(state, decl.value_range)
		if !parse_ok {return .Skipped}
		root = parsed
		if decl.form == .Constant && !decl.has_type && decl.attr_wrapper == 0 {
			if check_foreign_library_alias_target(state, state.scope, state.active, root) {
				if !check_record_foreign_library_alias(state, state.symbols[index]) {return .Skipped}
				return .Checked
			}
			if state.error != .None {return .Skipped}
		}
		proc_target, _ = check_proc_symbol(state, body_unwrap_value(state.active, root))
	}
	if proc_target != 0 && decl.form == .Constant {
		// Constant bindings of a bare procedure name record the
		// procedure type directly: untyped ones, and typed ones
		// whose goal matches, conclude as procedure bindings.
		// Mismatched typed goals keep their form and check through
		// the normal typed paths, which render the signature.
		proc_type, type_error := semantic.symbol_type(state.artifact, proc_target)
		if type_error != .None {state.error = .Artifact_Failure; return .Skipped}
		matched := !decl.has_type
		if decl.has_type && declared != 0 && proc_type != 0 {
			equal, equal_error := semantic.types_equal(state.artifact, declared, proc_type)
			matched = equal_error == .None && equal
		}
		if proc_type != 0 && matched {
			if semantic.artifact_assign_symbol_kind(state.artifact, state.symbols[index], .Procedure) != .None || semantic.artifact_assign_symbol_type(state.artifact, state.symbols[index], proc_type) != .None {
				state.error = .Artifact_Failure
				return .Skipped
			}
			return .Checked
		}
	}
	if root == 0 {
		parsed, parse_ok := check_clean_parse(state, decl.value_range)
		if !parse_ok {return .Skipped}
		root = parsed
	}
	if decl.form != .Typed {
		handled, generic_status := generic_declare(state, index, root, scratch)
		if handled {
			return generic_status
		}
		// Procedure group declarations record member symbols for
		// call routing; anything else ignores the value. The
		// record never concludes the declaration, which checks
		// through the normal value path below exactly as before.
		generic_group_record(state, index, root)
	}
	// A group as a constant value is the one legal use: record
	// it above and conclude without evaluating, so the
	// illegal-use finding below never fires for declarations.
	// Every other form stays on the value path and reports
	// through the evaluator.
	if decl.form == .Constant {
		if group_root, group_ok := check_at(state.active, root); group_ok && group_root.kind == .Procedure_Group {
			generic_group_record(state, index, root)
			return .Skipped
		}
	}
	if decl.form == .Constant && !decl.has_type {
		handled, alias_status := check_type_alias(state, index, root, scratch)
		if handled {
			return alias_status
		}
	}
	before_value := state.msg_used
	value := check_array_element_goal(state, state.active, root, declared, scratch)
	if state.error != .None {
		return .Skipped
	}
	if !value.ok {
		return .Skipped
	}
	if value.deferred {
		return .Deferred
	}
	if is_const && declared == 0 && check_untyped_nil_constant(state, value.operand) {
		value.poisoned, value.invalid_nil_operand = true, true
	}
	// File declarations bind one name: assertions take their
	// asserted value while multi-name positions fan out in
	// procedure bodies.
	value.assert_second = 0
	// A file-level `^T` value is ambiguous, never an assignment:
	// the reference reports the whole pointer spelling where the
	// value stands instead of declaring through the value path.
	// Other roots keep their existing invalid handling.
	if value.poisoned && len(value.invalid_text) > 0 {
		if root_node, root_ok := check_at(state.active, root); root_ok && root_node.kind == .Pointer_Type {
			zero_divisor := semantic.reported_zero_divisor(state.messages[before_value:state.msg_used])
			if is_const && zero_divisor {return .Checked}
			if root_text, text_ok := check_node_text(state, root_node); text_ok {
				if zero_divisor {
					if rendered, rendered_ok := default_expression_spelling(state, state.active, root, scratch); rendered_ok {root_text = rendered}
					if state.error != .None {return .Skipped}
				}
				buffer: [1024]u8
				message, message_ok := check_compose_ambiguous(buffer[:], root_text)
				if !message_ok {
					state.error = .Capacity
					return .Skipped
				}
				if !check_report(state, decl.value_span, "SEM010", message) {
					return .Skipped
				}
				return .Checked
			}
		}
	}
	if value.poisoned && len(value.invalid_text) == 0 && !(is_const && (value.invalid_nil_operand || value.invalid_zero_divisor || value.invalid_cast_type || value.invalid_or_fallback)) {
		return .Checked
	}
	if !check_gate_call_value(state, &value, decl.value_span) {
		return .Checked
	}
	if value.gated {
		return .Checked
	}
	value_span, value_spelling := decl.value_span, value.spelling
	if is_const && (value.invalid_nil_operand || value.invalid_zero_divisor || value.invalid_cast_type || value.invalid_or_fallback) {
		inner := offset_strip_parens(state, root)
		if inner_node, inner_ok := check_at(state.active, inner); inner_ok {
			if inner_text, text_ok := check_node_text(state, inner_node); text_ok {
				value_span, value_spelling = check_invalid_value_span(state, inner), inner_text
				if value.invalid_zero_divisor {
					if rendered, rendered_ok := default_expression_spelling(state, state.active, inner, scratch); rendered_ok {value_spelling = rendered}
					if state.error != .None {return .Skipped}
				}
			}
		}
	}
	one := [1]semantic.Declare_Value{{span = value_span, value = value.operand, spelling = value_spelling, folded = value.folded, name = value.name, poisoned = value.poisoned, is_nil = value.is_nil, invalid_text = value.invalid_text, addressable = check_declare_addressable(state, state.active, root, value)}}
	found, declare_error := semantic.check_declare(state.artifact, names[:], declared, declared_spelling, one[:], false, is_const, decl.decl_span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], types[:])
	if declare_error == .Exhausted {
		state.error = .Capacity
		return .Skipped
	}
	if declare_error != .None {
		state.error = .Artifact_Failure
		return .Skipped
	}
	if !check_drain(state, found) {
		return .Skipped
	}
	if found == 0 && is_const && !value.poisoned && !value.deferred && !value.is_nil && value.operand.constant != 0 {
		check_record_const(state, state.symbols[index], declared, value.operand.constant)
		if state.error != .None {
			return .Skipped
		}
	}
	if types[0] != 0 {
		if assign_error := semantic.artifact_assign_symbol_type(state.artifact, state.symbols[index], types[0]); assign_error != .None {
			state.error = .Artifact_Failure
			return .Skipped
		}
	}
	return .Checked
}

// The reference locates a leading postfix dereference at its caret,
// while retaining the complete expression spelling in its diagnostic.
// Parentheses inside an expression stop this left-edge walk.
@(private="package")
check_invalid_value_span :: proc(state: ^Check_State, root: syntax.Node_ID) -> source.Span {
	node, ok := check_at(state.active, root)
	if !ok {return {}}
	span := node.span
	// An assertion ending the value excludes its final closing parenthesis
	// from the diagnostic span, even though its spelling retains it.
	right := root
	for _ in 0..<128 {
		part, part_ok := check_at(state.active, right)
		if !part_ok {break}
		if part.kind == .Type_Assertion_Expression {
			if span.end > span.start {span.end -= 1}
			break
		}
		if part.kind == .Or_Else_Expression {
			_, _, fallback, _, parts_ok := check_or_parts(state, right)
			if !parts_ok {break}
			right = fallback
			continue
		}
		if part.kind != .Binary_Expression {break}
		sides: [2]syntax.Node_ID
		if check_operands(state, right, sides[:]) != 2 {break}
		right = sides[1]
	}
	current := root
	for _ in 0..<128 {
		part, part_ok := check_at(state.active, current)
		if !part_ok {break}
		#partial switch part.kind {
		case .Dereference_Expression:
			operator, operator_ok := check_operator_child(state, current)
			if operator_ok {span.start = operator.span.start}
			return span
		case .Binary_Expression, .Selector_Expression, .Index_Expression, .Slice_Expression, .Type_Assertion_Expression, .Or_Else_Expression, .Or_Return_Expression, .Or_Branch_Expression:
			kids: [4]syntax.Node_ID
			if check_children(state.active, current, kids[:]) < 1 {return span}
			current = kids[0]
		case:
			return span
		}
	}
	return span
}

// Severity rank for finding order: errors before warnings before notes.
@(private="package", require_results)
check_severity_rank :: proc(severity: diagnostic.Severity) -> int {
	switch severity {
	case .Error:
		return 0
	case .Warning:
		return 1
	case .Info:
		return 2
	}
	return 3
}

// Answers whether one finding orders before another: source input
// order, start byte, severity, then stable code.
@(private="package", require_results)
check_before :: proc(held, prev: diagnostic.Message) -> bool {
	if held.primary.start != prev.primary.start {
		return held.primary.start < prev.primary.start
	}
	held_rank := check_severity_rank(held.severity)
	prev_rank := check_severity_rank(prev.severity)
	if held_rank != prev_rank {
		return held_rank < prev_rank
	}
	return held.code < prev.code
}

// Orders merged findings per the diagnostics contract. Insertion sort
// keeps emission sequence for full ties.
@(private="package")
check_sort :: proc(messages: []diagnostic.Message) {
	for i in 1..<len(messages) {
		held := messages[i]
		j := i
		for j > 0 && check_before(held, messages[j - 1]) {
			messages[j] = messages[j - 1]
			j -= 1
		}
		messages[j] = held
	}
}

// Compacts exact duplicate findings in place, answering the kept
// count. Fixpoint retries re-walk bodies whose names never resolve,
// so findings reported on every pass collapse to one; distinct
// findings never share code, span, wording, and help together.
@(private="package")
check_dedup :: proc(messages: []diagnostic.Message) -> int {
	kept := 0
	for i := 0; i < len(messages); i += 1 {
		duplicate := false
		for j := 0; j < kept; j += 1 {
			if messages[i].code == messages[j].code &&
			   messages[i].severity == messages[j].severity &&
			   messages[i].primary == messages[j].primary &&
			   messages[i].message == messages[j].message &&
			   messages[i].help == messages[j].help &&
			   len(messages[i].labels) == 0 && len(messages[j].labels) == 0 &&
			   len(messages[i].notes) == 0 && len(messages[j].notes) == 0 {
				duplicate = true
				break
			}
		}
		if duplicate {
			continue
		}
		messages[kept] = messages[i]
		kept += 1
	}
	return kept
}

// Checks one file's value declarations through a semantic artifact the
// pass owns end to end. `outline_nodes` is a retained outline copy:
// discharge reuses its own buffers, so the caller copies the outline
// before discharging. `nodes`, `digits`, and `strings` are parse and
// decode scratch reused per declaration; `messages`, `labels`, and
// `pool` receive the ordered findings. Names record before values so
// forward references resolve across fixpoint passes; stalled
// declarations (dependency cycles, unknowable types) stay unchecked
// with no findings. The artifact destroys before return on every path.
@(require_results)
// Drives one declaration index range to quiescence: checked,
// deferred, and skipped declarations settle exactly like the
// former single loop, so phased selection reuses it for plain,
// selected, and settled reporting passes. Non-final drives leave
// stalled declarations for later phases (selection may still
// resolve them); only the final drive abandons them as skipped.
// Answers true on tool failure with the result filled.
@(private="package")
check_drive_range :: proc(state: ^Check_State, result: ^Check_Result, lo, hi: int, final: bool) -> bool {
	remaining := 0
	for i in lo..<hi {
		if i >= 0 && i < len(state.done) && !state.done[i] {
			remaining += 1
		}
	}
	settling := false
	defer state.map_key_settling = false
	for remaining > 0 {
		progress := false
		for i in lo..<hi {
			if state.done[i] {
				continue
			}
			switch check_one(state, i) {
			case .Checked:
				state.done[i] = true
				remaining -= 1
				progress = true
				if state.decls[i].foreign_kind != .Block_Header {result.checked += 1}
			case .Deferred:
				continue
			case .Skipped:
				if state.error != .None {
					result.error = state.error
					result.diagnostics = state.msg_used
					return true
				}
				state.done[i] = true
				remaining -= 1
				progress = true
				result.skipped += 1
			}
		}
		if state.error != .None {
			result.error = state.error
			result.diagnostics = state.msg_used
			return true
		}
		if !progress {
			if final && !settling {
				settling = true
				state.map_key_settling = true
				continue
			}
			if final {
				for i in lo..<hi {
					if !state.done[i] {
						state.done[i] = true
						result.skipped += 1
					}
				}
			}
			break
		}
		if settling {
			settling = false
			state.map_key_settling = false
		}
	}
	return false
}

check_unit :: proc(snapshot: source.Snapshot, tokens: []parser.Input_Token, raw: []lexer.Token, outline_nodes: []syntax.Node, outline: parser.Outline_Result, workspace: parser.Expression_Workspace, description: target.Description, allocator: mem.Allocator, nodes: []syntax.Node, digits, strings: []u8, messages: []diagnostic.Message, labels: []diagnostic.Label, notes: []string, pool: []u8, parsed: Parsed_Unit = nil, artifact_out: ^semantic.Artifact = nil) -> Check_Result {
	result := Check_Result{}
	if artifact_out != nil && (artifact_out^ != nil || parsed == nil || outline.has_errors) {
		result.error = .Bad_Input
		return result
	}
	if len(tokens) == 0 || len(raw) == 0 || len(nodes) == 0 || len(digits) == 0 || len(strings) == 0 || len(messages) == 0 || len(labels) == 0 || len(notes) == 0 || len(pool) == 0 {
		result.error = .Bad_Input
		return result
	}
	if outline.node_count > len(outline_nodes) {
		result.error = .Bad_Input
		return result
	}
	if parsed != nil && !parsed_unit_matches(parsed, snapshot, tokens) {
		result.error = .Bad_Input
		return result
	}
	view, view_error := source.view(snapshot)
	if view_error != .None {
		result.error = .Bad_Input
		return result
	}
	artifact, artifact_error := semantic.create_artifact(allocator)
	if artifact_error != .None {
		result.error = .Artifact_Failure
		return result
	}
	transferred := false
	defer if !transferred {semantic.destroy_artifact(&artifact)}
	scope, scope_error := semantic.artifact_scope(artifact, 0, .Package)
	if scope_error != .None || scope == 0 {
		result.error = .Artifact_Failure
		return result
	}
	state := Check_State{
		artifact = artifact,
		retain_semantics = artifact_out != nil,
		scope = scope,
		snapshot = snapshot,
		text = view.text,
		tokens = tokens,
		raw = raw,
		outline = outline_nodes,
		node_count = outline.node_count,
		workspace = workspace,
		parsed = parsed,
		description = description,
		allocator = allocator,
		nodes = nodes,
		messages = messages,
		labels = labels,
		notes = notes,
		pool = pool,
		digits = digits,
		strings = strings,
		bounds_checks = true,
	}
	state.dynamic_literals = check_file_feature(&state, "dynamic-literals")
	defer if state.const_values != nil {
		delete(state.const_values)
	}
	defer if state.foreign_library_aliases != nil {
		delete(state.foreign_library_aliases)
	}
	defer if state.unaddressable != nil {
		delete(state.unaddressable)
	}
	defer if state.stubbed != nil {
		delete(state.stubbed)
	}
	defer if state.optional_procs != nil {
		delete(state.optional_procs)
	}
	defer if state.require_results != nil {
		delete(state.require_results)
	}
	defer if state.deprecated != nil {
		delete(state.deprecated)
	}
	defer if state.matrix_dims != nil {
		delete(state.matrix_dims)
	}
	file_id: syntax.Node_ID
	for node, i in state.outline[:state.node_count] {
		if node.kind == .File {
			file_id = syntax.Node_ID(i + 1)
			break
		}
	}
	// Pre-scan sizes every buffer. Plain file declarations check as
	// today; nested value declarations bound taken-branch growth;
	// foreign bodies parse once into retained buffers during
	// collection, so declaration capacity also covers the token
	// range they select from.
	check_mint_config(&state)
	plain, extra, regions := 0, 0, 0
	for node, i in state.outline[:state.node_count] {
		#partial switch node.kind {
		case .Value_Declaration:
			if node.parent == file_id {
				plain += 1
			} else {
				extra += 1
			}
		case .Attributed_Declaration:
			if node.parent != file_id {
				continue
			}
			inner, inner_ok := check_at(state.outline, syntax.Node_ID(i + 1))
			if !inner_ok {
				continue
			}
			_ = inner
			kids: [8]syntax.Node_ID
			n := check_children(state.outline, syntax.Node_ID(i + 1), kids[:])
			for j in 0..<n {
				child, child_ok := check_at(state.outline, kids[j])
				if child_ok && child.kind == .Value_Declaration {
					plain += 1
				}
			}
		case .Region:
			start := int(node.tokens.start)
			end := int(node.tokens.end)
			if end - start >= 2 && start < len(state.tokens) && state.tokens[start].kind == .Kw_Foreign {
				regions += 1
			}
		}
	}
	result.declarations = plain
	capacity := plain + extra + 4*len(state.tokens) + 64
	select_cap := state.node_count + len(state.tokens) + 64
	// Retained foreign-body parses cover file and procedure
	// placement alike; every block holds at least its braces.
	foreign_cap := len(state.tokens) + 1
	decls: []Check_Decl
	symbols: []semantic.Symbol_ID
	done: []bool
	generics: []Generic_Sig
	groups: []Group_Sig
	whens: []When_Record
	libs: []Foreign_Lib
	bufs: [][]syntax.Node
	pending: []string
	if capacity > 0 {
		decls = make([]Check_Decl, capacity, allocator)
		symbols = make([]semantic.Symbol_ID, capacity, allocator)
		done = make([]bool, capacity, allocator)
		generics = make([]Generic_Sig, capacity, allocator)
		groups = make([]Group_Sig, capacity, allocator)
		if decls == nil || symbols == nil || done == nil || generics == nil || groups == nil {
			if decls != nil {
				delete(decls, allocator)
			}
			if symbols != nil {
				delete(symbols, allocator)
			}
			if done != nil {
				delete(done, allocator)
			}
			if generics != nil {
				delete(generics, allocator)
			}
			if groups != nil {
				delete(groups, allocator)
			}
			result.error = .Artifact_Failure
			return result
		}
	}
	if select_cap > 0 {
		whens = make([]When_Record, select_cap, allocator)
		libs = make([]Foreign_Lib, regions + 1, allocator)
		bufs = make([][]syntax.Node, foreign_cap, allocator)
		pending = make([]string, select_cap, allocator)
		if whens == nil || libs == nil || bufs == nil || pending == nil {
			if whens != nil {
				delete(whens, allocator)
			}
			if libs != nil {
				delete(libs, allocator)
			}
			if bufs != nil {
				delete(bufs, allocator)
			}
			if pending != nil {
				delete(pending, allocator)
			}
			result.error = .Artifact_Failure
			return result
		}
	}
	// The declaration buffers outlive the pass: their defers sit at
	// function scope, never inside the conditional above (a defer in
	// a block fires when the block exits, before the buffers are
	// used).
	defer if decls != nil {
		delete(decls, allocator)
	}
	defer if symbols != nil {
		delete(symbols, allocator)
	}
	defer if done != nil {
		delete(done, allocator)
	}
	defer if generics != nil {
		for record in generics {
			if !record.set {
				continue
			}
			delete(record.params, allocator)
			delete(record.vars, allocator)
			delete(record.lengths, allocator)
		}
		delete(generics, allocator)
	}
	defer if groups != nil {
		for group in groups {
			if !group.set {
				continue
			}
			delete(group.members, allocator)
			delete(group.entries, allocator)
		}
		delete(groups, allocator)
	}
	defer if whens != nil {
		delete(whens, allocator)
	}
	defer if libs != nil {
		delete(libs, allocator)
	}
	defer if pending != nil {
		delete(pending, allocator)
	}
	defer if bufs != nil {
		for buf in bufs {
			if buf != nil {
				delete(buf, allocator)
			}
		}
		delete(bufs, allocator)
	}
	state.select.whens = whens
	state.select.libs = libs
	state.select.bufs = bufs
	state.select.pending = pending
	recorded := 0
	for node, i in state.outline[:state.node_count] {
		if node.parent != file_id {continue}
		id := syntax.Node_ID(i + 1)
		inner_id := id
		inner_node := node
		wrapper: syntax.Node_ID
		if node.kind == .Attributed_Declaration {
			unwrapped, wrap := check_unwrap_file_attr(state.outline, id)
			unwrapped_node, inner_ok := check_at(state.outline, unwrapped)
			if !inner_ok {
				continue
			}
			inner_node = unwrapped_node
			if inner_node.kind == .Value_Declaration {
				inner_id, wrapper = unwrapped, wrap
			} else if inner_node.kind == .Import_Declaration {
				check_import_attr_policy(&state, state.outline, wrap)
				if state.error != .None {
					result.error = state.error
					return result
				}
				continue
			}
		}
		if inner_node.kind == .Region {
			start, end := int(inner_node.tokens.start), int(inner_node.tokens.end)
			if end - start >= 2 && start < len(state.tokens) && state.tokens[start].kind == .Kw_Foreign {
				second, second_ok := check_foreign_token(&state, start + 1, end)
				if second_ok && second.kind == .Kw_Import && state.select.lib_count < len(state.select.libs) {
					if lib, lib_ok := check_scan_foreign_import(&state, start, end); lib_ok {
						state.select.libs[state.select.lib_count] = lib
						state.select.lib_count += 1
					}
				}
			}
			continue
		}
		if inner_node.kind != .Value_Declaration {
			continue
		}
		shape, shape_ok := check_form(&state, inner_id)
		if !shape_ok {
			result.skipped += 1
			continue
		}
		shape.attr_wrapper = wrapper
		if !check_record_shape(&state, shape, decls, symbols, &recorded) {
			result.error = .Artifact_Failure
			return result
		}
	}
	// Foreign imports register before blocks so library matching
	// is order-independent; `when` records register for selection.
	select_scratch_buf: [CHECK_SCRATCH_BYTES]u8
	select_scratch_arena: mem.Arena
	mem.arena_init(&select_scratch_arena, select_scratch_buf[:])
	select_scratch := mem.arena_allocator(&select_scratch_arena)
	for node, i in state.outline[:state.node_count] {
		if node.kind == .When_Statement && node.parent == file_id {
			check_register_when(&state, state.outline, syntax.Node_ID(i + 1), true)
			continue
		}
		region_node := node
		if node.kind == .Attributed_Declaration && node.parent == file_id {
			unwrapped, _ := check_unwrap_file_attr(state.outline, syntax.Node_ID(i + 1))
			inner_node, inner_ok := check_at(state.outline, unwrapped)
			if !inner_ok || inner_node.kind != .Region {
				continue
			}
			region_node = inner_node
		} else if node.kind != .Region || node.parent != file_id {
			continue
		}
		start := int(region_node.tokens.start)
		end := int(region_node.tokens.end)
		if end - start < 2 || start >= len(state.tokens) || state.tokens[start].kind != .Kw_Foreign {
			continue
		}
		second, second_ok := check_foreign_token(&state, start + 1, end)
		if !second_ok {
			continue
		}
		if second.kind == .Kw_Import {
			continue
		}
		if !check_collect_foreign_region(&state, start, end, decls, symbols, &recorded, select_scratch) {
			result.error = state.error if state.error != .None else .Artifact_Failure
			result.diagnostics = state.msg_used
			return result
		}
		if state.error != .None {
			result.error = state.error
			result.diagnostics = state.msg_used
			return result
		}
	}
	if !check_attempt_selection(&state, decls, symbols, &recorded, select_scratch) {
		result.error = state.error if state.error != .None else .Artifact_Failure
		result.diagnostics = state.msg_used
		return result
	}
	if state.error != .None {
		result.error = state.error
		result.diagnostics = state.msg_used
		return result
	}
	state.decls = decls[:recorded]
	state.symbols = symbols[:recorded]
	state.done = done[:recorded]
	state.generics = generics[:recorded]
	state.groups = groups[:recorded]
	checked_through := recorded
	if check_drive_range(&state, &result, 0, recorded, false) {
		return result
	}
	if !check_attempt_selection(&state, decls, symbols, &recorded, select_scratch) {
		result.error = state.error if state.error != .None else .Artifact_Failure
		result.diagnostics = state.msg_used
		return result
	}
	if state.error != .None {
		result.error = state.error
		result.diagnostics = state.msg_used
		return result
	}
	state.decls = decls[:recorded]
	state.symbols = symbols[:recorded]
	state.done = done[:recorded]
	state.generics = generics[:recorded]
	state.groups = groups[:recorded]
	if check_drive_range(&state, &result, checked_through, recorded, false) {
		return result
	}
	// Selection settled: absent pending names report instead of
	// deferring, so the final drive concludes use sites.
	state.select.pending_count = 0
	state.foreign_headers_ready = true
	state.decls = decls[:recorded]
	state.symbols = symbols[:recorded]
	state.done = done[:recorded]
	state.generics = generics[:recorded]
	state.groups = groups[:recorded]
	if check_drive_range(&state, &result, 0, recorded, true) {
		return result
	}
	result.declarations = recorded
	for decl in state.decls {if decl.foreign_kind == .Block_Header {result.declarations -= 1}}
	if !generic_group_validate(&state) {
		result.error = state.error
		result.diagnostics = state.msg_used
		return result
	}
	validate_diagnostics, validate_error := semantic.validate_names(artifact, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if validate_error == .Exhausted {
		result.error = .Capacity
		result.diagnostics = state.msg_used
		return result
	}
	if validate_error != .None {
		result.error = .Artifact_Failure
		result.diagnostics = state.msg_used
		return result
	}
	if !check_drain(&state, validate_diagnostics) {
		result.error = state.error
		result.diagnostics = state.msg_used
		return result
	}
	if publish_error := semantic.publish_artifact(artifact); publish_error != .None {
		result.error = .Artifact_Failure
		result.diagnostics = 0
		return result
	}
	check_sort(state.messages[:state.msg_used])
	state.msg_used = check_dedup(state.messages[:state.msg_used])
	result.diagnostics = state.msg_used
	if artifact_out != nil && result.skipped == 0 && len(state.foreign_library_aliases) == 0 {
		has_error := false
		for message in state.messages[:state.msg_used] {
			if message.severity == .Error {has_error = true; break}
		}
		if !has_error {
			artifact_out^ = artifact
			result.package_scope = scope
			transferred = true
		}
	}
	return result
}
