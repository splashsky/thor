package parser

import "../lexer"
import "../syntax"

// File-level `when` selections retain every written branch with its source
// order and provenance. Conditions stay token-only obligations for the
// expression entry; branch bodies hold recursively outlined file items.
// Selection, checking timing, and retention remain semantic obligations:
// structure alone authorizes no pruning, evaluation, or removal.

@(private="package")
FILE_WHEN_MAX_DEPTH :: 512

@(private="package")
File_When_Body :: enum {
	None,
	Block,
	Do,
}

@(private="package")
File_When_Head :: struct {
	present:    bool,
	body:       File_When_Body,
	cond_start: int,
	cond_end:   int,
	open:       int,
	close:      int,
	after:      int,
	problem:    string,
	point:      int,
}

@(private="package", require_results)
file_when_skip :: proc(state: ^Outline_State, index, bound: int) -> int {
	i := index
	for i < bound && state.tokens[i].kind == .Semicolon && state.tokens[i].synthetic {
		i += 1
	}
	return i
}

// Extent scan without findings. Delimiter findings for branch interiors come
// from the bounded item scans; condition interiors belong to the expression
// entry. An `else` can never start a file item, so a synthetic separator
// before one continues the selection across newlines.
@(private="package", require_results)
file_when_extent_bounded :: proc(state: ^Outline_State, start, bound: int) -> int {
	depth := 0
	seen_body := false
	prev := state.tokens[start].kind
	for i := start; i < bound; i += 1 {
		token := state.tokens[i]
		if token.kind == .Semicolon && depth == 0 {
			if token.synthetic {
				next := state.tokens[i + 1].kind
				if next == .Open_Brace || next == .Kw_Else {
					continue
				}
				// A `do` continues the selection only while its branch is
				// still open: before any body, or directly after `else`.
				// Composite-literal braces also mark a body seen; that rare
				// overlap keeps recovery on the strict side.
				if next == .Kw_Do && (prev == .Kw_Else || !seen_body) {
					continue
				}
			}
			return i
		}
		if depth == 0 && (token.kind == .Open_Brace || token.kind == .Kw_Do) {
			seen_body = true
		}
		if closing_kind(token.kind) != .Invalid {
			depth += 1
		} else if token.kind == .Close_Paren || token.kind == .Close_Bracket || token.kind == .Close_Brace {
			if depth > 0 {
				depth -= 1
			}
		}
		prev = token.kind
	}
	return bound
}

@(private="package", require_results)
file_when_extent :: proc(state: ^Outline_State, start: int) -> int {
	return file_when_extent_bounded(state, start, len(state.tokens) - 1)
}

// Brace matching counts braces only, so mismatched interior delimiters keep
// their positions for the bounded item scans instead of skewing the match.
@(private="package", require_results)
file_when_match :: proc(state: ^Outline_State, open, bound: int) -> int {
	depth := 0
	for i := open; i < bound; i += 1 {
		kind := state.tokens[i].kind
		if kind == .Open_Brace {
			depth += 1
		} else if kind == .Close_Brace {
			depth -= 1
			if depth == 0 {
				return i
			}
		}
	}
	return -1
}

// A `do` body holds one file item. It ends at a separator, at the `else` that
// continues the chain, or at the bound.
@(private="package", require_results)
file_do_item_end :: proc(state: ^Outline_State, start, bound: int) -> int {
	depth := 0
	for i := start; i < bound; i += 1 {
		token := state.tokens[i]
		if depth == 0 {
			if token.kind == .Semicolon {
				if token.synthetic {
					next := state.tokens[i + 1].kind
					if next == .Open_Brace || next == .Kw_Else {
						continue
					}
				}
				return i
			}
			if token.kind == .Kw_Else {
				return i
			}
		}
		if closing_kind(token.kind) != .Invalid {
			depth += 1
		} else if token.kind == .Close_Paren || token.kind == .Close_Bracket || token.kind == .Close_Brace {
			if depth > 0 {
				depth -= 1
			}
		}
	}
	return bound
}

@(private="package", require_results)
file_when_head :: proc(state: ^Outline_State, start, bound: int) -> File_When_Head {
	head := File_When_Head{cond_start = start + 1, cond_end = start + 1, open = -1}
	depth := 0
	unclosed := -1
	matched := false
	i := start + 1
	for i < bound {
		kind := state.tokens[i].kind
		if depth == 0 {
			if kind == .Open_Brace {
				match := file_when_match(state, i, bound)
				if match < 0 {
					head.problem = "PAR012"
					head.point = i
					return head
				}
				after := file_when_skip(state, match + 1, bound)
				if after >= bound || state.tokens[after].kind == .Kw_Else {
					head.present = true
					head.body = .Block
					head.open = i
					head.close = match
					head.after = after
					head.cond_end = i
					for head.cond_end > head.cond_start && state.tokens[head.cond_end - 1].synthetic && state.tokens[head.cond_end - 1].kind == .Semicolon {
						head.cond_end -= 1
					}
					return head
				}
				matched = true
			} else if kind == .Kw_Do {
				item_start := file_when_skip(state, i + 1, bound)
				item_end := file_do_item_end(state, item_start, bound)
				after := file_when_skip(state, item_end, bound)
				if after >= bound || state.tokens[after].kind == .Kw_Else {
					head.present = true
					head.body = .Do
					head.open = i
					head.close = item_end
					head.after = after
					head.cond_end = i
					for head.cond_end > head.cond_start && state.tokens[head.cond_end - 1].synthetic && state.tokens[head.cond_end - 1].kind == .Semicolon {
						head.cond_end -= 1
					}
					return head
				}
				matched = true
			} else if kind == .Semicolon && state.tokens[i].synthetic {
				i += 1
				continue
			} else if kind == .Kw_Else || kind == .Semicolon || kind == .EOF {
				head.present = true
				head.after = i
				head.cond_end = i
				for head.cond_end > head.cond_start && state.tokens[head.cond_end - 1].synthetic && state.tokens[head.cond_end - 1].kind == .Semicolon {
					head.cond_end -= 1
				}
				return head
			} else if kind == .Close_Paren || kind == .Close_Bracket || kind == .Close_Brace {
				if head.problem == "" {
					head.problem = "PAR011"
					head.point = i
				}
				i += 1
				continue
			}
		}
		if closing_kind(kind) != .Invalid {
			if depth == 0 {
				unclosed = i
			}
			depth += 1
		} else if kind == .Close_Paren || kind == .Close_Bracket || kind == .Close_Brace {
			if depth > 0 {
				depth -= 1
				if depth == 0 {
					unclosed = -1
				}
			}
		}
		i += 1
	}
	if depth > 0 && unclosed >= 0 {
		head.problem = "PAR012"
		head.point = unclosed
		return head
	}
	if matched {
		return head
	}
	head.present = true
	head.after = bound
	head.cond_end = bound
	for head.cond_end > head.cond_start && state.tokens[head.cond_end - 1].synthetic && state.tokens[head.cond_end - 1].kind == .Semicolon {
		head.cond_end -= 1
	}
	return head
}

// Validates one whole selection chain without emitting. Nested selections
// inside branches validate when the emission pass reaches them.
@(private="package", require_results)
file_when_chain_valid :: proc(state: ^Outline_State, start, bound: int) -> (File_When_Head, bool) {
	cur := start
	for {
		head := file_when_head(state, cur, bound)
		if !head.present {
			return head, false
		}
		after := file_when_skip(state, head.after, bound)
		if after >= bound {
			return head, true
		}
		if state.tokens[after].kind != .Kw_Else {
			empty := File_When_Head{}
			return empty, false
		}
		next := file_when_skip(state, after + 1, bound)
		if next < bound && state.tokens[next].kind == .Kw_When {
			cur = next
			continue
		}
		if next < bound && state.tokens[next].kind == .Open_Brace {
			match := file_when_match(state, next, bound)
			if match < 0 {
				broken := File_When_Head{problem = "PAR012", point = next}
				return broken, false
			}
			if file_when_skip(state, match + 1, bound) < bound {
				empty := File_When_Head{}
				return empty, false
			}
			return head, true
		}
		if next < bound && state.tokens[next].kind == .Kw_Do {
			item_start := file_when_skip(state, next + 1, bound)
			item_end := file_do_item_end(state, item_start, bound)
			if file_when_skip(state, item_end, bound) < bound {
				empty := File_When_Head{}
				return empty, false
			}
			return head, true
		}
		return head, true
	}
}

// Returns the first depth-zero assignment operator in a file item, so
// simple statements report at their operator like the reference. Calls
// and stray tokens have no such operator and keep the shared finding.
@(private="package", require_results)
outline_assignment_point :: proc(state: ^Outline_State, start, end: int) -> (int, bool) {
	depth := 0
	for i := start; i < end; i += 1 {
		#partial switch state.tokens[i].kind {
		case .Open_Paren, .Open_Bracket, .Open_Brace:
			depth += 1
		case .Close_Paren, .Close_Bracket, .Close_Brace:
			if depth > 0 {depth -= 1}
		case .Assign, .Add_Assign, .Subtract_Assign, .Multiply_Assign, .Divide_Assign,
		     .Remainder_Assign, .Modulo_Assign, .And_Assign, .Or_Assign, .Xor_Assign,
		     .And_Not_Assign, .Shift_Left_Assign, .Shift_Right_Assign,
		     .Logical_And_Assign, .Logical_Or_Assign:
			if depth == 0 {return i, true}
		}
	}
	return 0, false
}

@(private="package", require_results)
outline_invalid_statement_message :: proc "contextless" (kind: lexer.Kind) -> string {
	prefix :: "Syntax Error: Expected a statement, got "
	#partial switch kind {
	case .Colon:       return prefix + "':'"
	case .Dollar:      return prefix + "'$'"
	case .Divide:      return prefix + "'/'"
	case .Arrow:       return prefix + "'->'"
	case .Assign:      return prefix + "'='"
	case .Equal:       return prefix + "'=='"
	case .Comma:       return prefix + "','"
	case .Dot:         return prefix + "'.'"
	case .Range:       return prefix + "'..'"
	case .Remainder:   return prefix + "'%'"
	case .Or:          return prefix + "'|'"
	case .Logical_And: return prefix + "'&&'"
	case .Logical_Or:  return prefix + "'||'"
	case .Kw_In:       return prefix + "'in'"
	case .Kw_Case:     return prefix + "'case'"
	case .Kw_Where:    return prefix + "'where'"
	case .Kw_Struct:   return prefix + "'struct'"
	case .Kw_Map:      return prefix + "'map'"
	}
	return ""
}

@(private="package")
outline_file_item :: proc(state: ^Outline_State, text: string, start, end: int, parent: syntax.Node_ID, branch: bool) {
	kind := state.tokens[start].kind
	if kind == .Kw_Package {
		outline_package(state, text, start, end, false)
		return
	}
	if kind == .Kw_Import || (kind == .Kw_Using && start + 1 < end && state.tokens[start + 1].kind == .Kw_Import) {
		if branch {
			// The finding points at the import path, matching the
			// reference; malformed imports without one keep the
			// item start.
			at := start
			for i in start..<end {
				if is_import_string(state.tokens[i].kind) {
					at = i
					break
				}
			}
			outline_message(state, at, "PAR137", "An import cannot appear inside a 'when' branch.", "Move the import to file scope, or use file suffixes or build tags for conditional imports.")
		}
		outline_import(state, start, end, parent)
		return
	}
	// A known directive cannot head a file item: directives wrap
	// values and calls, so foreign forms, selections, imports, and
	// even plain declarations after one fail closed here. Assert and
	// panic statements keep their discharge path; basic operand
	// names and unknown directives keep the opaque handoff, matching
	// the reference's unknown-tag classification for the former.
	if kind == .Hash && start + 1 < end && state.tokens[start + 1].kind == .Identifier {
		name_span := state.tokens[start + 1].span
		if u64(name_span.end) <= u64(len(text)) && name_span.start <= name_span.end {
			name := text[name_span.start:name_span.end]
			if !basic_directive_known(name) && directive_known_name(name) {
				outline_message(state, start + 1, "PAR146", "A directive cannot head a file declaration.", "Move the directive onto the value or call it applies to.")
				_ = outline_node(state, .Region, parent, start, end)
				return
			}
		}
	}
	if colon := declaration_colon(state.tokens, start, end); colon >= 0 {
		outline_declaration(state, start, end, colon, parent)
		return
	}
	if message := outline_invalid_statement_message(kind); message != "" {
		outline_point_message(state, start, "PAR117", message, "Write a declaration or remove the unexpected token.")
		_ = outline_node(state, .Region, parent, start, end)
		return
	}
	#partial switch kind {
	case .Kw_If, .Kw_For, .Kw_Switch, .Kw_Return, .Kw_Defer, .Open_Brace:
		message := file_placement_message(kind)
		outline_point_message(state, start, "PAR117", message, "Put executable statements inside a procedure.")
		_ = outline_node(state, .Region, parent, start, end)
	case .Kw_Do, .Kw_Using, .Kw_Else:
		outline_message(state, start, "PAR117", "This statement cannot appear at file scope.", "Put executable statements inside a procedure.")
		_ = outline_node(state, .Region, parent, start, end)
	case .Kw_Foreign, .Hash, .Close_Paren, .Close_Bracket, .Close_Brace, .Invalid:
		_ = outline_node(state, .Region, parent, start, end)
	case:
		// Anything else without a declaration colon is an
		// expression statement or stray token: foreign forms and
		// directive statements keep their discharge paths above,
		// closers already reported while scanning, and lexer
		// failures already failed the file. Assignments report as
		// simple statements at their operator; calls and stray
		// tokens keep the shared finding.
		if point, found := outline_assignment_point(state, start, end); found {
			outline_point_message(state, point, "PAR117", "Syntax Error: You cannot use a simple statement in the file scope", "Put executable statements inside a procedure.")
		} else {
			outline_message(state, start, "PAR117", "This statement cannot appear at file scope.", "Put executable statements inside a procedure.")
		}
		_ = outline_node(state, .Region, parent, start, end)
	}
}

// One nested file item inside a branch body or a `do` body. `cap` bounds
// every scan so outer ranges never report twice.
@(private="package")
outline_file_nested :: proc(state: ^Outline_State, text: string, start, cap: int, parent: syntax.Node_ID, depth: int) -> int {
	kind := state.tokens[start].kind
	if kind == .At {
		return outline_attributed(state, start, parent, cap)
	}
	if kind == .Kw_When {
		end := file_when_extent_bounded(state, start, cap)
		return outline_file_when_range(state, text, start, end, parent, depth + 1)
	}
	end := region_end_bounded(state, start, cap)
	outline_file_item(state, text, start, end, parent, true)
	return end
}

@(private="package", require_results)
file_do_same_line :: proc(text: string, anchor_start, do_start: u64) -> bool {
	i := anchor_start
	for i < do_start && i < u64(len(text)) {
		if text[i] == '\n' {
			return false
		}
		i += 1
	}
	return true
}

@(private="package")
outline_branch_items :: proc(state: ^Outline_State, text: string, start, end: int, parent: syntax.Node_ID, depth: int) {
	j := start
	for j < end {
		kind := state.tokens[j].kind
		if kind == .Semicolon {
			j += 1
			continue
		}
		if kind == .File_Tag {
			outline_point_message(state, j, "PAR141", "Syntax Error: Lines starting with #+ (file tags) are only allowed before the package line.", "")
			_ = outline_node(state, .File_Tag, parent, j, j + 1)
			j += 1
			continue
		}
		j = outline_file_nested(state, text, j, end, parent, depth)
	}
}

@(private="package")
outline_when_branch :: proc(state: ^Outline_State, text: string, head: File_When_Head, bound: int, parent: syntax.Node_ID, depth: int, when_token: int) {
	if head.body == .Block {
		block := outline_node(state, .Block_Statement, parent, head.open, head.close + 1)
		outline_branch_items(state, text, head.open + 1, head.close, block, depth)
		return
	}
	if head.body == .Do {
		item_start := file_when_skip(state, head.open + 1, bound)
		body := outline_node(state, .Do_Body, parent, head.open, head.close)
		if !file_do_same_line(text, state.tokens[when_token].span.start, state.tokens[head.open].span.start) {
			outline_message(state, head.open, "PAR059", "A 'do' body must start on the same line as its 'when' or 'else'.", "Move the statement to that line, or use a body in braces.")
		}
		if item_start < head.close {
			outline_file_nested(state, text, item_start, head.close, body, depth)
		} else {
			outline_message(state, head.open, "PAR139", "The 'when' branch needs a body.", "Write a body in braces, or use 'do' followed by one declaration.")
		}
		return
	}
	outline_message(state, head.after, "PAR139", "The 'when' branch needs a body.", "Write a body in braces, or use 'do' followed by one declaration.")
}

@(private="package")
file_when_emit :: proc(state: ^Outline_State, text: string, start, bound: int, parent: syntax.Node_ID, depth: int) {
	node := outline_node(state, .When_Statement, parent, start, bound)
	cur := start
	for {
		head := file_when_head(state, cur, bound)
		_ = outline_node(state, .Operator, node, cur, cur + 1)
		if head.cond_end > head.cond_start {
			cond := outline_node(state, .Condition, node, head.cond_start, head.cond_end)
			_ = outline_node(state, .Value_Region, cond, head.cond_start, head.cond_end)
		} else {
			_ = outline_node(state, .Condition, node, head.cond_start, head.cond_start)
			outline_message(state, head.cond_start, "PAR138", "The file 'when' needs a condition.", "Write a constant boolean expression after 'when'.")
		}
		if head.problem != "" {
			outline_message(state, head.point, head.problem, "This closing delimiter has no matching opening delimiter." if head.problem == "PAR011" else "This opening delimiter has no matching closing delimiter.", "Remove it or add the matching opening delimiter." if head.problem == "PAR011" else "Add the matching closing delimiter.")
		}
		outline_when_branch(state, text, head, bound, node, depth, cur)
		after := file_when_skip(state, head.after, bound)
		if after >= bound {
			return
		}
		_ = outline_node(state, .Operator, node, after, after + 1)
		next := file_when_skip(state, after + 1, bound)
		if next < bound && state.tokens[next].kind == .Kw_When {
			node = outline_node(state, .When_Statement, node, next, bound)
			cur = next
			continue
		}
		if next < bound && state.tokens[next].kind == .Open_Brace {
			match := file_when_match(state, next, bound)
			block := outline_node(state, .Block_Statement, node, next, match + 1)
			outline_branch_items(state, text, next + 1, match, block, depth)
			return
		}
		if next < bound && state.tokens[next].kind == .Kw_Do {
			item_start := file_when_skip(state, next + 1, bound)
			item_end := file_do_item_end(state, item_start, bound)
			body := outline_node(state, .Do_Body, node, next, item_end)
			if !file_do_same_line(text, state.tokens[after].span.start, state.tokens[next].span.start) {
				outline_message(state, next, "PAR059", "A 'do' body must start on the same line as its 'when' or 'else'.", "Move the statement to that line, or use a body in braces.")
			}
			if item_start < item_end {
				outline_file_nested(state, text, item_start, item_end, body, depth)
			} else {
				outline_message(state, next, "PAR139", "The 'when' branch needs a body.", "Write a body in braces, or use 'do' followed by one declaration.")
			}
			return
		}
		outline_message(state, next if next < bound else bound - 1, "PAR139", "The 'when' branch needs a body.", "Write a body in braces, or use 'do' followed by one declaration.")
		return
	}
}

@(private="package")
outline_file_when_range :: proc(state: ^Outline_State, text: string, start, end: int, parent: syntax.Node_ID, depth: int) -> int {
	if depth > FILE_WHEN_MAX_DEPTH {
		_ = outline_node(state, .Region, parent, start, end)
		return end
	}
	head, ok := file_when_chain_valid(state, start, end)
	if !ok {
		_ = outline_node(state, .Region, parent, start, end)
		if head.problem != "" {
			outline_message(state, head.point, head.problem, "This closing delimiter has no matching opening delimiter." if head.problem == "PAR011" else "This opening delimiter has no matching closing delimiter.", "Remove it or add the matching opening delimiter." if head.problem == "PAR011" else "Add the matching closing delimiter.")
		}
		return end
	}
	file_when_emit(state, text, start, end, parent, depth)
	return end
}

@(private="package")
outline_file_when :: proc(state: ^Outline_State, text: string, start: int, parent: syntax.Node_ID = 1, depth: int = 0) -> int {
	end := file_when_extent(state, start)
	return outline_file_when_range(state, text, start, end, parent, depth)
}
