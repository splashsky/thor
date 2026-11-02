package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"

// Full-unit grammar discharge walks every region obligation in an outline
// artifact through its grammar entry, then repeats for nested obligations
// exposed by each parsed artifact. Conditions, values, types, bodies,
// foreign headers and bodies, and constrained attribute groups each keep
// their dedicated entry; import paths stay package policy and are skipped,
// while directives, statements, and unrecognized regions remain opaque.
// Literal leaves decode through authentic raw origins into caller pools.
// The gate is two flags: `complete` means every region was claimed by an
// entry with no capacity failure, and `has_errors` carries every source
// finding. Semantic input requires both a complete unit and no errors.

Unit_Entry :: enum {
	None,
	Expression,
	Value_List,
	Type,
	Body,
	Foreign,
	Foreign_Body,
	Attribute_Group,
	Asm_Body,
}

Unit_Pending :: struct {
	entry: Unit_Entry,
	range: syntax.Token_Range,
	// Foreign scope for nested body regions: file-originated
	// regions check as file placement, procedure-body regions as
	// procedure placement. The zero value selects file scope.
	foreign_scope: parser.Foreign_Body_Scope,
}

Unit_Outcome :: struct {
	entry:          Unit_Entry,
	tokens:         syntax.Token_Range,
	node_count:     int,
	diagnostic_count: int,
	nested:         int,
	has_errors:     bool,
	api_error:      parser.Expression_Error,
}

Unit_Result :: struct {
	regions_found:      int,
	regions_discharged: int,
	regions_opaque:     int,
	regions_skipped:    int,
	literals_decoded:   int,
	literal_errors:     int,
	literal_findings:   int,
	diagnostics:        int,
	has_errors:         bool,
	capacity_exceeded:  bool,
	api_ok:             bool,
	complete:           bool,
}

@(private="package")
Unit_State :: struct {
	snapshot:      source.Snapshot,
	tokens:        []parser.Input_Token,
	raw:           []lexer.Token,
	workspace:     parser.Expression_Workspace,
	nodes:         []syntax.Node,
	messages:      []diagnostic.Message,
	message_count: int,
	outcomes:      []Unit_Outcome,
	outcome_count: int,
	stack:         []Unit_Pending,
	stack_count:   int,
	digit_pool:    []u8,
	digit_used:    int,
	text_pool:     []u8,
	parsed:        Parsed_Unit,
	result:        Unit_Result,
	api_ok:        bool,
	stop:          bool,
}

@(private="package", require_results)
unit_parent_kind :: proc(nodes: []syntax.Node, count: int, node: syntax.Node) -> syntax.Kind {
	if node.parent == 0 || int(node.parent) > count {
		return .Invalid
	}
	return nodes[int(node.parent) - 1].kind
}

@(private="package", require_results)
unit_has_child :: proc(nodes: []syntax.Node, count: int, index: int, kind: syntax.Kind) -> bool {
	for other in nodes[:count] {
		if int(other.parent) - 1 == index && other.kind == kind {
			return true
		}
	}
	return false
}

// Plain regions dispatch by shape: constrained attribute groups by their
// wrapper, procedure bodies by theirs, foreign headers by their leading
// keyword. Everything else stays an opaque obligation for the gate.
@(private="package", require_results)
unit_plain_region_entry :: proc(state: ^Unit_State, nodes: []syntax.Node, count: int, index: int) -> Unit_Entry {
	node := nodes[index]
	if unit_parent_kind(nodes, count, node) == .Attribute_Group {
		return .Attribute_Group
	}
	if unit_parent_kind(nodes, count, node) == .Procedure_Expression {
		return .Body
	}
	if int(node.tokens.start) < len(state.tokens) && state.tokens[int(node.tokens.start)].kind == .Kw_Foreign {
		return .Foreign
	}
	return .None
}

// Parsed artifacts echo the discharged range in structural wrappers. Those
// echoes are already recorded outcomes, never fresh obligations.
@(private="package", require_results)
unit_already_discharged :: proc(state: ^Unit_State, range: syntax.Token_Range) -> bool {
	for outcome in state.outcomes[:state.outcome_count] {
		if outcome.tokens == range {
			return true
		}
	}
	return false
}

@(private="package")
unit_collect :: proc(state: ^Unit_State, nodes: []syntax.Node, count: int, foreign_scope: parser.Foreign_Body_Scope) {
	for i in 0..<count {
		if state.stop {
			return
		}
		node := nodes[i]
		#partial switch node.kind {
		case .Value_Region:
			if unit_parent_kind(nodes, count, node) == .Import_Declaration {
				state.result.regions_skipped += 1
				continue
			}
			entry := Unit_Entry.Expression
			if unit_parent_kind(nodes, count, node) == .Value_Declaration && unit_has_list_separator(state.tokens, node.tokens) {
				entry = .Value_List
			}
			unit_push_region(state, entry, node.tokens, foreign_scope)
		case .Type_Region:
			unit_push_region(state, .Type, node.tokens, foreign_scope)
		case .Foreign_Body_Region:
			if unit_has_child(nodes, count, i, .Foreign_Declaration_Block) {
				continue
			}
			unit_push_region(state, .Foreign_Body, node.tokens, foreign_scope)
		case .Asm_Body_Region:
			unit_push_region(state, .Asm_Body, node.tokens, foreign_scope)
		case .Asm_Group:
			state.result.regions_found += 1
			state.result.regions_opaque += 1
			continue
		case .Region:
			entry := unit_plain_region_entry(state, nodes, count, i)
			if entry == .None {
				state.result.regions_found += 1
				state.result.regions_opaque += 1
				continue
			}
			unit_push_region(state, entry, node.tokens, foreign_scope)
		}
	}
}

@(private="package", require_results)
unit_has_list_separator :: proc(tokens: []parser.Input_Token, range: syntax.Token_Range) -> bool {
	depth := 0
	for token in tokens[int(range.start):int(range.end)] {
		#partial switch token.kind {
		case .Open_Paren, .Open_Bracket, .Open_Brace: depth += 1
		case .Close_Paren, .Close_Bracket, .Close_Brace: depth -= 1
		case .Comma:
			if depth == 0 {return true}
		}
	}
	return false
}

// Pushes a discovered obligation unless its exact range already discharged,
// which only happens for structural echoes of the just-parsed artifact.
// Only queued obligations count toward regions_found, so it always equals
// discharged plus opaque once the walk completes without stopping early.
@(private="package")
unit_push_region :: proc(state: ^Unit_State, entry: Unit_Entry, range: syntax.Token_Range, foreign_scope: parser.Foreign_Body_Scope) {
	if state.stop {
		return
	}
	if unit_already_discharged(state, range) {
		return
	}
	if state.stack_count >= len(state.stack) {
		state.stop = true
		state.result.capacity_exceeded = true
		return
	}
	state.stack[state.stack_count] = Unit_Pending{entry, range, foreign_scope}
	state.stack_count += 1
	state.result.regions_found += 1
}

@(private="package")
unit_literal_finding :: proc(state: ^Unit_State, finding: diagnostic.Message) {
	state.result.has_errors = true
	state.result.literal_errors += 1
	if finding.code != "LIT003" && finding.code != "LIT004" && finding.code != "LIT005" && finding.code != "LIT006" {return}
	if state.message_count >= len(state.messages) {
		state.stop = true
		state.result.capacity_exceeded = true
		return
	}
	state.messages[state.message_count] = finding
	state.message_count += 1
	state.result.diagnostics += 1
	state.result.literal_findings += 1
}

@(private="package")
unit_decode_leaf :: proc(state: ^Unit_State, kind: lexer.Kind, token: lexer.Token) {
	#partial switch kind {
	case .Integer, .Float, .Imaginary:
		remaining := state.digit_pool[state.digit_used:]
		decoded, error := literal.decode_number(state.snapshot, token, remaining)
		if error == .Insufficient_Buffer {
			state.stop = true
			state.result.capacity_exceeded = true
			return
		}
		if error != .None {
			state.result.has_errors = true
			return
		}
		if decoded.has_errors {
			unit_literal_finding(state, decoded.diagnostic)
			return
		}
		state.digit_used += decoded.byte_count
		state.result.literals_decoded += 1
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String, .Rune:
		decoded, error := literal.decode_text(state.snapshot, token, state.text_pool)
		if error == .Insufficient_Buffer {
			state.stop = true
			state.result.capacity_exceeded = true
			return
		}
		if error != .None {
			state.result.has_errors = true
			return
		}
		if decoded.has_errors {
			unit_literal_finding(state, decoded.diagnostic)
			return
		}
		state.result.literals_decoded += 1
	}
}

// Decodes every literal leaf of one parsed artifact through authentic raw
// origins. Values are proven decodable; the semantic layer owns typing.
@(private="package")
unit_literals :: proc(state: ^Unit_State, nodes: []syntax.Node, count: int) {
	for node in nodes[:count] {
		if state.stop {
			return
		}
		if node.kind != .Literal_Expression {
			continue
		}
		if node.parent != 0 && int(node.parent) <= count {
			parent := nodes[int(node.parent) - 1]
			if parent.kind == .Value_Region && parent.parent != 0 && int(parent.parent) <= count && nodes[int(parent.parent) - 1].kind == .Import_Declaration {
				continue
			}
		}
		if int(node.tokens.start) >= len(state.tokens) {
			continue
		}
		kind := state.tokens[int(node.tokens.start)].kind
		#partial switch kind {
		case .Integer, .Float, .Imaginary, .String, .Raw_String, .Multiline_String, .Multiline_Raw_String, .Rune:
			origin := state.tokens[int(node.tokens.start)].origin
			if int(origin) >= len(state.raw) {
				continue
			}
			unit_decode_leaf(state, kind, state.raw[int(origin)])
		}
	}
}

@(private="package")
unit_process :: proc(state: ^Unit_State, snapshot: source.Snapshot, tokens: []parser.Input_Token, raw: []lexer.Token, outline_nodes: []syntax.Node, outline: parser.Outline_Result, upstream_has_errors: bool, workspace: parser.Expression_Workspace) {
	state.snapshot = snapshot
	state.tokens = tokens
	state.raw = raw
	state.workspace = workspace
	state.result.has_errors = upstream_has_errors || outline.has_errors
	state.result.diagnostics = outline.diagnostic_count
	state.result.api_ok = true
	state.api_ok = true
	unit_collect(state, outline_nodes, outline.node_count, .File)
	for state.stack_count > 0 && !state.stop {
		state.stack_count -= 1
		pending := state.stack[state.stack_count]
		if state.outcome_count >= len(state.outcomes) {
			state.stop = true
			state.result.capacity_exceeded = true
			break
		}
		switch pending.entry {
		case .None:
			continue
		case .Expression:
			result, error := parser.parse_expression(snapshot, tokens, pending.range, workspace, state.result.has_errors, false, state.nodes, state.messages[state.message_count:])
			unit_record(state, pending, result.node_count, result.diagnostic_count, result.region_count, result.has_errors, error, result.expression)
		case .Value_List:
			result, error := parser.parse_value_list(snapshot, tokens, pending.range, workspace, state.result.has_errors, state.nodes, state.messages[state.message_count:])
			unit_record(state, pending, result.node_count, result.diagnostic_count, result.region_count, result.has_errors, error, result.expression)
		case .Type:
			result, error := parser.parse_type(snapshot, tokens, pending.range, workspace, state.result.has_errors, state.nodes, state.messages[state.message_count:])
			unit_record(state, pending, result.node_count, result.diagnostic_count, result.region_count, result.has_errors, error, result.type_node)
		case .Body:
			result, error := parser.parse_body(snapshot, tokens, pending.range, workspace, state.result.has_errors, state.nodes, state.messages[state.message_count:])
			unit_record(state, pending, result.node_count, result.diagnostic_count, result.region_count, result.has_errors, error, result.body)
		case .Foreign:
			result, error := parser.parse_foreign(snapshot, tokens, pending.range, workspace, state.result.has_errors, state.nodes, state.messages[state.message_count:])
			unit_record(state, pending, result.node_count, result.diagnostic_count, result.region_count, result.has_errors, error, 0)
		case .Foreign_Body:
			result, error := parser.parse_foreign_body(snapshot, tokens, pending.range, workspace, state.result.has_errors, pending.foreign_scope, state.nodes, state.messages[state.message_count:])
			root := result.body
			if pending.foreign_scope == .Procedure {
				root = 0
				if state.parsed != nil && error == .None && result.node_count >= 0 && result.node_count <= len(state.nodes) && result.diagnostic_count == 0 && unit_direct_foreign_body(state.nodes[:result.node_count], result.body) {root = result.body}
			}
			unit_record(state, pending, result.node_count, result.diagnostic_count, result.region_count, result.has_errors, error, root)
		case .Attribute_Group:
			result, error := parser.parse_attribute_group(snapshot, tokens, pending.range, workspace, state.result.has_errors, state.nodes, state.messages[state.message_count:])
			unit_record(state, pending, result.node_count, result.diagnostic_count, result.region_count, result.has_errors, error, 0)
		case .Asm_Body:
			unit_record_asm_body(state, pending)
		}
	}
	unit_sort_messages(state.messages[:state.message_count])
	state.result.api_ok = state.api_ok
	state.result.complete = state.api_ok && !state.stop && state.result.regions_opaque == 0
}

// Direct foreign declarations and their attribute wrappers share the same grammar
// in both placement contexts.
@(private="package", require_results)
unit_direct_foreign_body :: proc(nodes: []syntax.Node, root: syntax.Node_ID) -> bool {
	if root == 0 || int(root) > len(nodes) || nodes[int(root) - 1].kind != .Foreign_Declaration_Block {return false}
	for node, i in nodes {
		if node.parent != root {continue}
		if node.kind == .Foreign_Value_Declaration || node.kind == .Empty_Statement {continue}
		if node.kind != .Attributed_Declaration {return false}
		lists, declarations := 0, 0
		for child in nodes {
			if child.parent != syntax.Node_ID(i + 1) {continue}
			#partial switch child.kind {
			case .Attribute_List: lists += 1
			case .Foreign_Value_Declaration: declarations += 1
			case: return false
			}
		}
		if lists != 1 || declarations != 1 {return false}
	}
	return true
}

@(private="package")
unit_sort_messages :: proc(messages: []diagnostic.Message) {
	for i in 1..<len(messages) {
		for j := i; j > 0; j -= 1 {
			left := diagnostic.Entry{message = messages[j - 1]}
			right := diagnostic.Entry{message = messages[j]}
			if diagnostic.compare(left, right) <= 0 {break}
			messages[j - 1], messages[j] = messages[j], messages[j - 1]
		}
	}
}

// Records an instruction-body handoff without validating mnemonics or
// encodings: the outcome names the tracked region while the opaque count
// keeps the full-unit gate closed until lowering checks the body against
// the explicit target description. No nested obligations or literals hide
// inside instruction text.
@(private="package")
unit_record_asm_body :: proc(state: ^Unit_State, pending: Unit_Pending) {
	if state.outcome_count >= len(state.outcomes) {
		state.stop = true
		state.result.capacity_exceeded = true
		return
	}
	state.outcomes[state.outcome_count] = Unit_Outcome{pending.entry, pending.range, 0, 0, 0, false, .None}
	state.outcome_count += 1
	state.result.regions_discharged += 1
	state.result.regions_opaque += 1
}

// Records one discharge outcome, then collects nested obligations and
// literal leaves from the artifact still owned by the scratch buffers.
@(private="package")
unit_record :: proc(state: ^Unit_State, pending: Unit_Pending, node_count, diagnostic_count, nested: int, has_errors: bool, error: parser.Expression_Error, root: syntax.Node_ID) {
	outcome := Unit_Outcome{pending.entry, pending.range, node_count, diagnostic_count, nested, has_errors, error}
	state.outcomes[state.outcome_count] = outcome
	state.outcome_count += 1
	state.result.regions_discharged += 1
	state.result.has_errors = state.result.has_errors || has_errors
	if error != .None {
		state.api_ok = false
		state.stop = true
		if error == .Insufficient_Buffers || error == .Insufficient_Workspace {
			state.result.capacity_exceeded = true
		}
		return
	}
	state.result.diagnostics += diagnostic_count
	state.message_count += diagnostic_count
	if !has_errors && root != 0 && !parsed_unit_add(state.parsed, pending.entry, pending.range, root, diagnostic_count, state.nodes[:node_count], pending.foreign_scope) {
		state.api_ok = false
		state.stop = true
		state.result.capacity_exceeded = true
		return
	}
	// Regions nested under a procedure body check as procedure
	// placement; anything else inherits the pending scope.
	nested_scope := pending.foreign_scope
	if pending.entry == .Body {
		nested_scope = .Procedure
	}
	unit_collect(state, state.nodes, node_count, nested_scope)
	if state.stop {
		return
	}
	unit_literals(state, state.nodes, node_count)
}

@(private="package", require_results)
unit_file :: proc(snapshot: source.Snapshot, tokens: []parser.Input_Token, raw: []lexer.Token, nodes: []syntax.Node, messages: []diagnostic.Message, digit_pool, text_pool: []u8, parsed: Parsed_Unit) -> Unit_Result {
	if parsed != nil && !parsed_unit_file(parsed, snapshot, tokens, nodes) {return {capacity_exceeded = true}}
	state := Unit_State{
		snapshot = snapshot, tokens = tokens, raw = raw, messages = messages,
		digit_pool = digit_pool, text_pool = text_pool,
	}
	unit_literals(&state, nodes, len(nodes))
	for node in nodes {
		if node.kind == .Asm_Group {
			state.result.regions_found += 1
			state.result.regions_opaque += 1
		}
	}
	unit_sort_messages(messages[:state.message_count])
	state.result.api_ok = true
	state.result.complete = !state.stop && state.result.regions_opaque == 0
	if parsed != nil {(^Parsed_Unit_Data)(parsed).ready = state.result.complete && !state.result.has_errors}
	return state.result
}

// Discharges every grammar region of one outlined file. The caller owns all
// buffers: `nodes` and `messages` are reused scratch, `outcomes` records one
// entry per discharged region, `stack` bounds nested obligations, and the
// pools bound literal decoding. Exhausting any caller buffer fails the gate
// without hiding collected findings. Retaining parsed regions allocates through
// their owner; otherwise the call allocates nothing. Import paths are skipped
// as package policy. No I/O or semantic decisions occur here.
@(require_results)
discharge_unit :: proc(snapshot: source.Snapshot, tokens: []parser.Input_Token, raw: []lexer.Token, outline_nodes: []syntax.Node, outline: parser.Outline_Result, upstream_has_errors: bool, workspace: parser.Expression_Workspace, nodes: []syntax.Node, messages: []diagnostic.Message, outcomes: []Unit_Outcome, stack: []Unit_Pending, digit_pool: []u8, text_pool: []u8, parsed: Parsed_Unit = nil) -> Unit_Result {
	if parsed != nil && !parsed_unit_begin(parsed, snapshot, tokens) {return {api_ok = false}}
	state := Unit_State{nodes = nodes, messages = messages, outcomes = outcomes, stack = stack, digit_pool = digit_pool, text_pool = text_pool, parsed = parsed}
	unit_process(&state, snapshot, tokens, raw, outline_nodes, outline, upstream_has_errors, workspace)
	if parsed != nil {(^Parsed_Unit_Data)(parsed).ready = state.result.api_ok && state.result.complete && !state.result.has_errors}
	return state.result
}
