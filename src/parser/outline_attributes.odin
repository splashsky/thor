package parser

import "../syntax"

@(private="package")
outline_close :: proc(state: ^Outline_State, id: syntax.Node_ID, start, end: int) {
	if state.publish {
		node := &state.nodes[int(id) - 1]
		node.tokens.end = syntax.Token_Index(end)
		node.span.end = state.tokens[start].span.start
		if end > start {node.span.end = state.tokens[end - 1].span.end}
	}
}

@(private="package", require_results)
outline_attribute_value_end :: proc(state: ^Outline_State, start: int) -> int {
	depth := 0
	for i := start; i < len(state.tokens) - 1; i += 1 {
		kind := state.tokens[i].kind
		if kind == .Semicolon && state.tokens[i].synthetic && state.tokens[i + 1].kind == .Open_Brace {continue}
		if depth == 0 && (kind == .Comma || kind == .Semicolon || kind == .Close_Paren || kind == .Close_Bracket || kind == .Close_Brace) {
			return i
		}
		if closing_kind(kind) != .Invalid {
			state.workspace[depth] = syntax.Token_Index(i)
			depth += 1
		} else if kind == .Close_Paren || kind == .Close_Bracket || kind == .Close_Brace {
			depth -= 1
			opening := state.tokens[int(state.workspace[depth])]
			if closing_kind(opening.kind) != kind {
				outline_message(state, i, "PAR011", "This closing delimiter does not match the opening delimiter.", "Use the closing delimiter that matches the opening delimiter.")
			}
		}
	}
	for index in state.workspace[:depth] {
		outline_message(state, int(index), "PAR012", "This opening delimiter has no matching closing delimiter.", "Add the matching closing delimiter.")
	}
	return len(state.tokens) - 1
}

@(private="package", require_results)
outline_attribute_group_has_constraints :: proc(state: ^Outline_State, start: int) -> bool {
	depth := 0
	has_value := false
	for i := start; i < len(state.tokens) - 1; i += 1 {
		kind := state.tokens[i].kind
		if depth == 1 {
			if kind == .Assign {has_value = true}
			if kind == .Comma {has_value = false}
			if kind == .Kw_Where && has_value {return true}
		}
		if closing_kind(kind) != .Invalid {
			depth += 1
		} else if kind == .Close_Paren || kind == .Close_Bracket || kind == .Close_Brace {
			depth -= 1
			if depth == 0 {return false}
		}
	}
	return false
}

@(private="package", require_results)
outline_attribute_group_region :: proc(state: ^Outline_State, parent: syntax.Node_ID, start: int) -> int {
	depth := 0
	for i := start; i < len(state.tokens) - 1; i += 1 {
		kind := state.tokens[i].kind
		if closing_kind(kind) != .Invalid {
			state.workspace[depth] = syntax.Token_Index(i)
			depth += 1
		} else if kind == .Close_Paren || kind == .Close_Bracket || kind == .Close_Brace {
			depth -= 1
			opening := state.tokens[int(state.workspace[depth])]
			if closing_kind(opening.kind) != kind {
				outline_message(state, i, "PAR011", "This closing delimiter does not match the opening delimiter.", "Use the closing delimiter that matches the opening delimiter.")
			}
			if depth == 0 {
				_ = outline_node(state, .Region, parent, start, i + 1)
				return i + 1
			}
		}
	}
	for index in state.workspace[:depth] {
		outline_message(state, int(index), "PAR012", "This opening delimiter has no matching closing delimiter.", "Add the matching closing delimiter.")
	}
	end := len(state.tokens) - 1
	_ = outline_node(state, .Region, parent, start, end)
	return end
}

@(private="package", require_results)
outline_attribute_arguments :: proc(state: ^Outline_State, parent: syntax.Node_ID, start: int) -> int {
	if outline_attribute_group_has_constraints(state, start) {
		return outline_attribute_group_region(state, parent, start)
	}
	list := outline_node(state, .Attribute_Argument_List, parent, start, start)
	i := start + 1
	for state.tokens[i].kind != .Close_Paren && state.tokens[i].kind != .EOF {
		entry_start := i
		entry := outline_node(state, .Attribute_Entry, list, i, i)
		if state.tokens[i].kind == .Identifier {
			_ = outline_node(state, .Name, entry, i, i + 1)
		} else {
			_ = outline_node(state, .Invalid, entry, i, i + 1)
			outline_message(state, i, "PAR106", "An attribute entry needs a name.", "Write an identifier before the optional '=' and value.")
		}
		i += 1
		if state.tokens[i].kind == .Assign {
			_ = outline_node(state, .Operator, entry, i, i + 1)
			i += 1
			end := outline_attribute_value_end(state, i)
			if end == i {
				outline_point_message(state, i, "PAR013", "Syntax Error: Expected an operand", "Write a value after '='.")
			} else {
				_ = outline_node(state, .Value_Region, entry, i, end)
			}
			i = end
		}
		outline_close(state, entry, entry_start, i)
		if state.tokens[i].kind == .Comma {
			i += 1
		} else if state.tokens[i].kind == .Semicolon {
			if !state.tokens[i].synthetic || state.tokens[i + 1].kind != .Close_Paren {
				outline_message(state, i, "PAR107", "Attribute entries need a comma between them.", "Add a comma after the preceding attribute entry.")
			}
			i += 1
		} else {
			break
		}
	}
	if state.tokens[i].kind == .Close_Paren {
		i += 1
	} else {
		outline_message(state, i, "PAR107", "The attribute group needs a closing parenthesis.", "Separate entries with commas and close the group with ')'.")
	}
	outline_close(state, list, start, i)
	return i
}

@(private="package", require_results)
outline_attributed :: proc(state: ^Outline_State, start: int, parent: syntax.Node_ID = 1, bound: int = -1) -> int {
	cap := len(state.tokens) - 1 if bound < 0 else bound
	wrapper := outline_node(state, .Attributed_Declaration, parent, start, start)
	list := outline_node(state, .Attribute_List, wrapper, start, start)
	i := start
	for state.tokens[i].kind == .At {
		group_start := i
		group := outline_node(state, .Attribute_Group, list, i, i)
		_ = outline_node(state, .Operator, group, i, i + 1)
		i += 1
		if state.tokens[i].kind == .Identifier {
			_ = outline_node(state, .Name, group, i, i + 1)
			i += 1
		} else if state.tokens[i].kind == .Open_Paren {
			i = outline_attribute_arguments(state, group, i)
		} else {
			outline_message(state, i, "PAR105", "The attribute needs a name or a parenthesized group.", "Write '@name' or '@(name = value)'.")
		}
		outline_close(state, group, group_start, i)
		outline_close(state, list, start, i)
		for i < cap && state.tokens[i].kind == .Semicolon && state.tokens[i].synthetic {i += 1}
	}
	end := i
	if i >= cap || state.tokens[i].kind == .EOF || state.tokens[i].kind == .Semicolon {
		outline_message(state, i if i < cap else cap - 1, "PAR108", "The attribute needs an attached declaration.", "Place the attribute directly before a value, import, or foreign declaration.")
		if i < cap && state.tokens[i].kind == .Semicolon {
			end += 1
			_ = outline_node(state, .Empty_Statement, wrapper, i, end)
		}
	} else {
		end = region_end_bounded(state, i, cap)
		if state.tokens[i].kind == .Kw_Import || (state.tokens[i].kind == .Kw_Using && i + 1 < end && state.tokens[i + 1].kind == .Kw_Import) {
			outline_import(state, i, end, wrapper)
		} else if colon := declaration_colon(state.tokens, i, end); colon >= 0 {
			outline_declaration(state, i, end, colon, wrapper)
		} else {
			_ = outline_node(state, .Region, wrapper, i, end)
			if state.tokens[i].kind != .Kw_Foreign {
				outline_message(state, i, "PAR108", "An attribute must attach to a declaration.", "Place the attribute before a value, import, or foreign declaration.")
			}
		}
	}
	outline_close(state, wrapper, start, end)
	return end
}
