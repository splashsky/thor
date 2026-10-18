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
	deferred:  bool,
	is_nil:    bool,
	ok:        bool,
	call_proc: semantic.Type_ID,
	gated:     bool,
}

// Generic procedure records align with declarations by index; unset
// entries keep today's unchecked call behavior.
@(private="package")
Check_State :: struct {
	artifact:    semantic.Artifact,
	scope:       semantic.Scope_ID,
	snapshot:    source.Snapshot,
	text:        string,
	tokens:      []parser.Input_Token,
	raw:         []lexer.Token,
	outline:     []syntax.Node,
	node_count:  int,
	workspace:   parser.Expression_Workspace,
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
	generics:    []Generic_Sig,
	const_values: map[semantic.Symbol_ID]semantic.Operand,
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
	decl.node = id
	outline, outline_ok := check_at(state.outline, id)
	if !outline_ok || outline.kind != .Value_Declaration {
		return {}, false
	}
	decl.decl_span = outline.span
	kids: [8]syntax.Node_ID
	count := check_children(state.outline, id, kids[:])
	if count < 0 {
		return {}, false
	}
	found_name := false
	name: syntax.Node
	type_region, value_region: syntax.Node
	for i in 0..<count {
		child, child_ok := check_at(state.outline, kids[i])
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
	state.const_values[symbol] = semantic.Operand{type = type, constant = constant}
}

// Answers the named procedure when a value root is a bare identifier
// resolving to one in scope.
@(private="package", require_results)
check_proc_symbol :: proc(state: ^Check_State, root: syntax.Node_ID) -> (symbol: semantic.Symbol_ID, ok: bool) {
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
	// `%%` (floored modulo) has no operator-vocabulary counterpart,
	// so it stays unsupported rather than borrowing remainder.
	case "%%":
		return .Invalid, false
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
	case .Empty, .Float_Bits:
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
		canonical = text
	}
	id: semantic.Constant_ID
	constant_error: semantic.Error
	if integer {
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
		return Check_Value{operand = {constant = id}, spelling = spelling, folded = spelling, ok = true}
	}
	id, constant_error := semantic.artifact_constant_string(state.artifact, 0, string(state.strings[:decoded.byte_count]))
	if constant_error != .None || id == 0 {
		state.error = .Artifact_Failure
		return {ok = false}
	}
	return Check_Value{operand = {constant = id}, spelling = spelling, folded = check_folded(state, id), ok = true}
}

// Evaluates one identifier: boolean keywords become constants, nil
// takes the declaration-site shape upstream, and anything else
// resolves through `check_use`. Unresolvable names report and poison
// the value; declared-but-untyped names defer to a later pass without
// emitting, so retries never duplicate findings.
@(private="package")
check_ident :: proc(state: ^Check_State, node: syntax.Node, spelling: string) -> Check_Value {
	text, text_ok := check_node_text(state, node)
	if !text_ok {
		return {ok = false}
	}
	if text == "true" || text == "false" {
		id, constant_error := semantic.artifact_constant_boolean(state.artifact, 0, text)
		if constant_error != .None || id == 0 {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		return Check_Value{operand = {constant = id}, spelling = spelling, folded = text, ok = true}
	}
	if text == "nil" {
		return Check_Value{spelling = spelling, is_nil = true, ok = true}
	}
	found, lookup_error := semantic.lookup_name(state.artifact, state.scope, text)
	if lookup_error == .Unresolved || (lookup_error == .None && found == 0) {
		used, use_diagnostics, use_error := semantic.check_use(state.artifact, state.scope, text, node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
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
	if type == 0 {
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
	is_nil:   bool,
}

// Answers one evaluated value's list width: multi-result calls fan
// out per result, everything else takes one position.
@(private="package", require_results)
check_expansion_width :: proc(state: ^Check_State, value: Check_Value) -> int {
	if value.call_proc == 0 {
		return 1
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
	if value.call_proc == 0 {
		if len(out) < 1 {
			return 0, false
		}
		out[0] = Expanded_Entry{operand = value.operand, spelling = value.spelling, folded = value.folded, name = value.name, poisoned = value.poisoned, is_nil = value.is_nil}
		return 1, true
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
			if !value.gated {
				if !check_report_void_use(state, span, value.spelling) {
					return 0, false
				}
			}
			out[0] = Expanded_Entry{spelling = value.spelling, poisoned = true}
			return 1, true
		}
		out[0] = Expanded_Entry{operand = value.operand, spelling = value.spelling, folded = value.folded, name = value.name, poisoned = value.poisoned, is_nil = value.is_nil}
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
// positions never re-report. Anything else passes through.
// Answers false only on tool failure.
@(private="package")
check_gate_call_value :: proc(state: ^Check_State, value: ^Check_Value, span: source.Span) -> bool {
	if value.call_proc == 0 || value.gated || len(value.spelling) == 0 {
		return true
	}
	count, count_ok := check_call_result_count(state, value.call_proc)
	if !count_ok {
		return true
	}
	if count == 0 {
		if !check_report_void_use(state, span, value.spelling) {
			return false
		}
	} else if count > 1 {
		if !check_report_multi_use(state, span, value.spelling, count) {
			return false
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
// Anything else passes through. Answers false only on tool
// failure.
@(private="package")
check_gate_compound_value :: proc(state: ^Check_State, value: ^Check_Value, span: source.Span) -> bool {
	if value.call_proc == 0 || value.gated || len(value.spelling) == 0 {
		return true
	}
	count, count_ok := check_call_result_count(state, value.call_proc)
	if !count_ok {
		return true
	}
	if count == 0 {
		found, call_error := semantic.check_void_compound_use(state.artifact, span, value.spelling, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, call_error) {
			return false
		}
	} else if count > 1 {
		if !check_report_multi_use(state, span, value.spelling, count) {
			return false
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
	if !op_mapped {
		return {ok = false}
	}
	lhs := check_eval(state, sides[0], scratch)
	rhs := check_eval(state, sides[1], scratch)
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
	if lhs.poisoned || rhs.poisoned || lhs.is_nil || rhs.is_nil {
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	if state.bool_type == 0 {
		boolean, boolean_error := semantic.artifact_type(state.artifact, .Boolean)
		if boolean_error != .None || boolean == 0 {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		state.bool_type = boolean
	}
	result, check_diagnostics, check_error := semantic.check_binary(state.artifact, op, lhs.operand, rhs.operand, state.bool_type, operator.span, lhs.spelling, rhs.spelling, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if check_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	if !check_drain(state, check_diagnostics) {
		return {ok = false}
	}
	if check_error != .None {
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	folded := ""
	if result.constant != 0 {
		folded = check_folded(state, result.constant)
	}
	return Check_Value{operand = result, spelling = spelling, folded = folded, ok = true}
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
	op, op_mapped := check_unary_op(op_text)
	if !op_mapped {
		return {ok = false}
	}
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
			if !check_report_void_unary(state, side_node.span, side.spelling) {
				return {ok = false}
			}
			return Check_Value{spelling = spelling, ok = true, call_proc = side.call_proc, gated = true}
		}
		if count > 1 {
			if !check_report_unary_call(state, op_text, side.spelling, operator.span) {
				return {ok = false}
			}
			return Check_Value{operand = side.operand, spelling = spelling, ok = true, call_proc = side.call_proc, gated = true}
		}
	}
	if side.gated {
		return Check_Value{operand = side.operand, spelling = spelling, ok = true, call_proc = side.call_proc, gated = true}
	}
	if side.poisoned || side.is_nil {
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	result, check_diagnostics, check_error := semantic.check_unary(state.artifact, op, side.operand, node.span, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if check_error == .Exhausted {
		state.error = .Capacity
		return {ok = false}
	}
	if !check_drain(state, check_diagnostics) {
		return {ok = false}
	}
	if check_error != .None {
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	folded := ""
	if result.constant != 0 {
		folded = check_folded(state, result.constant)
	}
	return Check_Value{operand = result, spelling = spelling, folded = folded, ok = true}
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
		return check_apply_binary(state, node, id, spelling, scratch)
	case .Unary_Expression:
		return check_apply_unary(state, node, id, spelling, scratch)
	case .Parenthesized_Expression:
		sides: [1]syntax.Node_ID
		if check_operands(state, id, sides[:]) != 1 {
			return {ok = false}
		}
		return check_eval(state, sides[0], scratch)
	case .Call_Expression:
		return check_generic_call(state, node, id, scratch)
	case .Index_Expression:
		return check_index_expr(state, node, id, scratch)
	case .Selector_Expression:
		return check_select_expr(state, node, id, scratch)
	case .Slice_Expression:
		return check_slice_expr(state, node, id, scratch)
	case .Composite_Expression:
		return check_composite_expr(state, node, id, scratch)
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

// Parses one region with an empty finding expectation: the discharge
// gate already proved these regions clean, so any finding or API error
// here is an internal inconsistency that aborts the pass.
@(private="package")
check_clean_parse :: proc(state: ^Check_State, range: syntax.Token_Range) -> (root: syntax.Node_ID, ok: bool) {
	scratch: [8]diagnostic.Message
	parsed, parse_error := parser.parse_expression(state.snapshot, state.tokens, range, state.workspace, false, false, state.nodes, scratch[:])
	if parse_error != .None || parsed.has_errors || parsed.diagnostic_count > 0 {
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
		resolved, resolve_error := resolve_type(state.artifact, scope, state.snapshot, nodes, base_node)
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
	resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, state.active, root)
	if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
		return false, .Checked
	}
	if kind_error := semantic.artifact_assign_symbol_kind(state.artifact, state.symbols[index], .Type_Name); kind_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	if assign_error := semantic.artifact_assign_symbol_type(state.artifact, state.symbols[index], resolved.pattern); assign_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	return true, .Checked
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
	// Checker scratch is a declaration-local arena. Constant folding
	// keeps `big` temporaries on the scratch it is given and frees
	// them before returning (every semantic entry point pins
	// `context.allocator` to scratch), so alloc/free stay consistent
	// inside. Nothing the checkers answer references scratch:
	// operands are artifact IDs, rendered text lands in the wire
	// buffers, and retained constants are pool-copied. The arena
	// keeps constant-folding temporaries off the shared heap. The
	// buffer lives on the stack and is sized for a deep declaration;
	// a declaration that still exhausts it fails closed as a capacity
	// error instead of corrupting anything.
	scratch_buf: [CHECK_SCRATCH_BYTES]u8
	scratch_arena: mem.Arena
	mem.arena_init(&scratch_arena, scratch_buf[:])
	scratch := mem.arena_allocator(&scratch_arena)
	is_const := decl.form == .Constant
	declared: semantic.Type_ID
	declared_spelling := ""
	if decl.has_type {
		scratch: [8]diagnostic.Message
		parsed, parse_error := parser.parse_type(state.snapshot, state.tokens, decl.type_range, state.workspace, false, state.nodes, scratch[:])
		if parse_error != .None || parsed.has_errors || parsed.diagnostic_count > 0 || parsed.node_count > len(state.nodes) {
			state.error = .Artifact_Failure
			return .Skipped
		}
		resolved, resolve_error := resolve_type(state.artifact, state.scope, state.snapshot, state.nodes[:parsed.node_count], parsed.type_node)
		if resolve_error == .Undeclared_Name {
			if check_defer_name(state, decl.name, resolved.missing_name) {
				return .Deferred
			}
			_, use_diagnostics, use_error := semantic.check_use(state.artifact, state.scope, resolved.missing_name, resolved.missing_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if use_error == .Exhausted {
				state.error = .Capacity
				return .Skipped
			}
			if use_error != .None {
				state.error = .Artifact_Failure
				return .Skipped
			}
			if !check_drain(state, use_diagnostics) {
				return .Skipped
			}
			return .Checked
		}
		if resolve_error != .None || resolved.spec != 0 {
			return .Skipped
		}
		declared, declared_spelling = resolved.pattern, resolved.spelling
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
	root, parse_ok := check_clean_parse(state, decl.value_range)
	if !parse_ok {
		return .Skipped
	}
	if proc_target, proc_ok := check_proc_symbol(state, root); proc_ok && decl.form == .Constant {
		// Constant bindings of a bare procedure name record the
		// procedure type directly: untyped ones, and typed ones
		// whose goal matches, conclude as procedure bindings.
		// Mismatched typed goals keep their form and check through
		// the normal typed paths, which render the signature.
		proc_type, type_error := semantic.symbol_type(state.artifact, proc_target)
		if type_error != .None {
			state.error = .Artifact_Failure
			return .Skipped
		}
		matched := !decl.has_type
		if decl.has_type && declared != 0 && proc_type != 0 {
			equal, equal_error := semantic.types_equal(state.artifact, declared, proc_type)
			matched = equal_error == .None && equal
		}
		if proc_type != 0 && matched {
			if kind_error := semantic.artifact_assign_symbol_kind(state.artifact, state.symbols[index], .Procedure); kind_error != .None {
				state.error = .Artifact_Failure
				return .Skipped
			}
			if assign_error := semantic.artifact_assign_symbol_type(state.artifact, state.symbols[index], proc_type); assign_error != .None {
				state.error = .Artifact_Failure
				return .Skipped
			}
			return .Checked
		}
	}
	if decl.form != .Typed {
		handled, generic_status := generic_declare(state, index, root, scratch)
		if handled {
			return generic_status
		}
	}
	if decl.form == .Constant && !decl.has_type {
		handled, alias_status := check_type_alias(state, index, root, scratch)
		if handled {
			return alias_status
		}
	}
	value := check_eval(state, root, scratch)
	if state.error != .None {
		return .Skipped
	}
	if !value.ok {
		return .Skipped
	}
	if value.deferred {
		return .Deferred
	}
	if value.poisoned {
		return .Checked
	}
	if !check_gate_call_value(state, &value, decl.value_span) {
		return .Checked
	}
	if value.gated {
		return .Checked
	}
	one := [1]semantic.Declare_Value{{decl.value_span, value.operand, value.spelling, value.folded, value.name, false, value.is_nil}}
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
check_unit :: proc(snapshot: source.Snapshot, tokens: []parser.Input_Token, raw: []lexer.Token, outline_nodes: []syntax.Node, outline: parser.Outline_Result, workspace: parser.Expression_Workspace, description: target.Description, allocator: mem.Allocator, nodes: []syntax.Node, digits, strings: []u8, messages: []diagnostic.Message, labels: []diagnostic.Label, notes: []string, pool: []u8) -> Check_Result {
	result := Check_Result{}
	if len(tokens) == 0 || len(raw) == 0 || len(nodes) == 0 || len(digits) == 0 || len(strings) == 0 || len(messages) == 0 || len(labels) == 0 || len(notes) == 0 || len(pool) == 0 {
		result.error = .Bad_Input
		return result
	}
	if outline.node_count > len(outline_nodes) {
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
	defer semantic.destroy_artifact(&artifact)
	scope, scope_error := semantic.artifact_scope(artifact, 0, .Package)
	if scope_error != .None || scope == 0 {
		result.error = .Artifact_Failure
		return result
	}
	state := Check_State{
		artifact = artifact,
		scope = scope,
		snapshot = snapshot,
		text = view.text,
		tokens = tokens,
		raw = raw,
		outline = outline_nodes,
		node_count = outline.node_count,
		workspace = workspace,
		description = description,
		allocator = allocator,
		nodes = nodes,
		messages = messages,
		labels = labels,
		notes = notes,
		pool = pool,
		digits = digits,
		strings = strings,
	}
	defer if state.const_values != nil {
		delete(state.const_values)
	}
	file_id: syntax.Node_ID
	for node, i in state.outline[:state.node_count] {
		if node.kind == .File {
			file_id = syntax.Node_ID(i + 1)
			break
		}
	}
	count := 0
	for node in state.outline[:state.node_count] {
		if node.kind != .Value_Declaration || node.parent != file_id {
			continue
		}
		count += 1
	}
	result.declarations = count
	decls: []Check_Decl
	symbols: []semantic.Symbol_ID
	done: []bool
	generics: []Generic_Sig
	if count > 0 {
		decls = make([]Check_Decl, count, allocator)
		symbols = make([]semantic.Symbol_ID, count, allocator)
		done = make([]bool, count, allocator)
		generics = make([]Generic_Sig, count, allocator)
		if decls == nil || symbols == nil || done == nil || generics == nil {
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
		}
		delete(generics, allocator)
	}
	recorded := 0
	for node, i in state.outline[:state.node_count] {
		if node.kind != .Value_Declaration || node.parent != file_id {
			continue
		}
		shape, shape_ok := check_form(&state, syntax.Node_ID(i + 1))
		if !shape_ok {
			result.skipped += 1
			continue
		}
		kind: semantic.Symbol_Kind = .Variable
		if shape.form == .Constant {
			kind = .Constant
		}
		if shape.form != .Typed && int(shape.value_range.start) < len(state.tokens) {
			if state.tokens[int(shape.value_range.start)].kind == .Kw_Proc {
				kind = .Procedure
			}
		}
		point := source.Span{shape.name_span.file, shape.name_span.start, shape.name_span.start}
		symbol, symbol_error := semantic.artifact_symbol(artifact, shape.name, scope, kind, 0, false, point)
		if symbol_error != .None || symbol == 0 {
			result.error = .Artifact_Failure
			return result
		}
		shape.symbol = symbol
		decls[recorded] = shape
		symbols[recorded] = symbol
		recorded += 1
	}
	state.decls = decls[:recorded]
	state.symbols = symbols[:recorded]
	state.done = done[:recorded]
	state.generics = generics[:recorded]
	remaining := recorded
	for remaining > 0 {
		progress := false
		for i in 0..<recorded {
			if state.done[i] {
				continue
			}
			switch check_one(&state, i) {
			case .Checked:
				state.done[i] = true
				remaining -= 1
				progress = true
				result.checked += 1
			case .Deferred:
				continue
			case .Skipped:
				if state.error != .None {
					result.error = state.error
					result.diagnostics = state.msg_used
					return result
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
			return result
		}
		if !progress {
			for i in 0..<recorded {
				if !state.done[i] {
					state.done[i] = true
					result.skipped += 1
				}
			}
			break
		}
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
	return result
}
