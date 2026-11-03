package driver

import "../diagnostic"
import "../lexer"
import "../literal"
import "../parser"
import "../source"
import "../syntax"
import "core:mem"

Unit_Entry :: enum {None, Expression, Type, Body, Foreign_Body}

@(private="package", require_results)
sort_source_findings :: proc(messages: []diagnostic.Message, text: string, allocator: mem.Allocator) -> bool {
	sorted := true
	for i in 1..<len(messages) {
		if diagnostic.reference_offset(text, messages[i - 1]) > diagnostic.reference_offset(text, messages[i]) {sorted = false; break}
	}
	if sorted {return true}
	scratch := make([]diagnostic.Message, len(messages), allocator)
	if scratch == nil {return false}
	defer delete(scratch, allocator)
	from, to := messages, scratch
	width := 1
	for width < len(messages) {
		start := 0
		for start < len(messages) {
			middle := start + min(width, len(messages) - start)
			end := middle + min(width, len(messages) - middle)
			left, right, out := start, middle, start
			for left < middle && right < end {
				if diagnostic.reference_offset(text, from[left]) <= diagnostic.reference_offset(text, from[right]) {
					to[out] = from[left]
					left += 1
				} else {
					to[out] = from[right]
					right += 1
				}
				out += 1
			}
			for left < middle {to[out] = from[left]; left += 1; out += 1}
			for right < end {to[out] = from[right]; right += 1; out += 1}
			start = end
		}
		from, to = to, from
		if width > len(messages) / 2 {break}
		width *= 2
	}
	if &from[0] != &messages[0] {copy(messages, from)}
	return true
}

Unit_Result :: struct {
	regions_found: int,
	regions_opaque: int,
	literals_decoded: int,
	literal_errors: int,
	literal_findings: int,
	diagnostics: int,
	has_errors: bool,
	capacity_exceeded: bool,
	api_ok: bool,
	complete: bool,
}

@(private="package")
Unit_State :: struct {
	snapshot: source.Snapshot,
	tokens: []parser.Input_Token,
	raw: []lexer.Token,
	messages: []diagnostic.Message,
	lexical: []diagnostic.Message,
	message_count: int,
	digit_pool: []u8,
	digit_used: int,
	text_pool: []u8,
	result: Unit_Result,
	stop: bool,
}

@(private="package")
unit_literal_finding :: proc(state: ^Unit_State, finding: diagnostic.Message, publish := true) {
	state.result.has_errors = true
	state.result.literal_errors += 1
	if !publish || finding.code != "LIT001" && finding.code != "LIT003" && finding.code != "LIT004" && finding.code != "LIT005" && finding.code != "LIT006" {return}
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
			unit_literal_finding(state, decoded.diagnostic, kind != .Imaginary)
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
			for finding in state.lexical {
				if finding.code == "LEX009" && finding.primary.start == token.span.start {return}
			}
			unit_literal_finding(state, decoded.diagnostic)
			return
		}
		state.result.literals_decoded += 1
	}
}

@(private="package")
unit_literals :: proc(state: ^Unit_State, nodes: []syntax.Node) {
	for node in nodes {
		if state.stop {return}
		if node.kind != .Literal_Expression {continue}
		if int(node.tokens.start) >= len(state.tokens) {continue}
		if node.parent != 0 && int(node.parent) <= len(nodes) {
			parent := nodes[int(node.parent) - 1]
			if parent.kind == .Value_Region && parent.parent != 0 && int(parent.parent) <= len(nodes) && nodes[int(parent.parent) - 1].kind == .Import_Declaration {
				origin := state.tokens[int(node.tokens.start)].origin
				if int(origin) >= len(state.raw) || !state.raw[int(origin)].malformed {continue}
			}
		}
		kind := state.tokens[int(node.tokens.start)].kind
		#partial switch kind {
		case .Integer, .Float, .Imaginary, .String, .Raw_String, .Multiline_String, .Multiline_Raw_String, .Rune:
			origin := state.tokens[int(node.tokens.start)].origin
			if int(origin) < len(state.raw) {unit_decode_leaf(state, kind, state.raw[int(origin)])}
		}
	}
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

@(private="package", require_results)
unit_file :: proc(snapshot: source.Snapshot, tokens: []parser.Input_Token, raw: []lexer.Token, nodes: []syntax.Node, messages: []diagnostic.Message, digit_pool, text_pool: []u8, parsed: Parsed_Unit, lexical: []diagnostic.Message = nil) -> Unit_Result {
	if parsed != nil && !parsed_unit_file(parsed, snapshot, tokens, nodes) {return {capacity_exceeded = true}}
	state := Unit_State{
		snapshot = snapshot, tokens = tokens, raw = raw, messages = messages,
		digit_pool = digit_pool, text_pool = text_pool, lexical = lexical,
	}
	unit_literals(&state, nodes)
	for node in nodes {
		if node.kind == .Asm_Group || node.kind == .Asm_Body_Region {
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
