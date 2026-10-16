package parser

import "../lexer"
import "../source"
import "../syntax"
import "../diagnostic"

@(require_results)
measure_attribute_group :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool) -> (Attribute_Group_Result, Expression_Error) {
	result, error := measure_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, .Attribute_Group)
	return Attribute_Group_Result{result.node_count, result.diagnostic_count, result.region_count, result.expression, result.has_errors}, error
}

@(require_results)
parse_attribute_group :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool, nodes: []syntax.Node, messages: []diagnostic.Message) -> (Attribute_Group_Result, Expression_Error) {
	result, error := parse_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, .Attribute_Group, nodes, messages)
	return Attribute_Group_Result{result.node_count, result.diagnostic_count, result.region_count, result.expression, result.has_errors}, error
}

@(private="package")
Constrained_Group_Frame :: struct {
	list_start, first, last, entry_start, name, equal: int,
}

@(private="package")
constrained_group_push :: proc(data: ^Expression_Data) {
	expression_push(data, 1, false, false)
	frame := &data.frames[data.depth - 1]
	frame.phase = .Attribute_Group_Next
	frame.attribute_group.list_start = data.position
}

@(private="package")
constrained_group_entry_separator :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	kind := expression_peek(data)
	if kind == .Comma {
		data.position += 1
		frame.phase = .Attribute_Group_Next
	} else if kind == .Close_Paren || kind == .EOF || kind == .Close_Bracket || kind == .Close_Brace || kind == .Kw_Case {
		constrained_group_list_complete(data, frame)
	} else if kind == .Semicolon {
		synthetic := data.tokens[data.position].synthetic
		next_is_close := data.position + 1 < data.end && data.tokens[data.position + 1].kind == .Close_Paren
		if !synthetic || !next_is_close {
			expression_message(data, "PAR107", "Attribute entries need a comma between them.", "Add a comma after the preceding attribute entry.")
		}
		data.position += 1
		if synthetic && next_is_close {
			constrained_group_list_complete(data, frame)
		} else {
			frame.phase = .Attribute_Group_Next
		}
	} else {
		expression_message(data, "PAR107", "Attribute entries need a comma between them.", "Add a comma after the preceding attribute entry.")
		frame.phase = .Attribute_Group_Next
	}
}

@(private="package")
constrained_group_entry_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame, value: int) {
	g := &frame.attribute_group
	children := [?]int{g.name, g.equal, value}
	entry := expression_node(data, .Attribute_Entry, g.entry_start, data.position, children[:])
	if g.last == 0 {g.first = entry} else {data.nodes[g.last - 1].next = entry}
	data.nodes[entry - 1].next = 0
	g.last = entry
	g.name, g.equal = 0, 0
	constrained_group_entry_separator(data, frame)
}

@(private="package")
constrained_group_list_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	g := &frame.attribute_group
	if expression_peek(data) == .Close_Paren {
		data.position += 1
	} else {
		expression_message(data, "PAR107", "The attribute group needs a closing parenthesis.", "Separate entries with commas and close the group with ')'.")
	}
	list := expression_list_node(data, .Attribute_Argument_List, g.list_start, data.position, g.first)
	expression_finish(data, list)
}

@(private="package", require_results)
expression_attribute_group_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	g := &frame.attribute_group
	if frame.phase == .Attribute_Group_Next {
		if kind == .Open_Paren && data.position == g.list_start {
			data.position += 1
			return true
		}
		if kind == .Close_Paren || kind == .EOF || kind == .Close_Bracket || kind == .Close_Brace || kind == .Kw_Case {
			constrained_group_list_complete(data, frame)
		} else if kind == .Comma {
			expression_message(data, "PAR106", "An attribute entry needs a name.", "Write an identifier before the optional '=' and value.")
			data.position += 1
		} else if kind == .Semicolon {
			synthetic := data.tokens[data.position].synthetic
			next_is_close := data.position + 1 < data.end && data.tokens[data.position + 1].kind == .Close_Paren
			if !synthetic || !next_is_close {
				expression_message(data, "PAR107", "Attribute entries need a comma between them.", "Add a comma after the preceding attribute entry.")
			}
			data.position += 1
			if synthetic && next_is_close {
				constrained_group_list_complete(data, frame)
			}
		} else if kind == .Identifier {
			g.entry_start = data.position
			g.name = expression_node(data, .Name, data.position, data.position + 1)
			data.position += 1
			if expression_peek(data) == .Assign {
				g.equal = expression_node(data, .Operator, data.position, data.position + 1)
				data.position += 1
				frame.phase = .Attribute_Group_Value
				expression_push(data, 1, false, false)
			} else {
				constrained_group_entry_complete(data, frame, 0)
			}
		} else {
			expression_message(data, "PAR106", "An attribute entry needs a name.", "Write an identifier before the optional '=' and value.")
			data.position += 1
		}
		return true
	}
	if frame.phase != .Attribute_Group_Value {return false}
	constrained_group_entry_complete(data, frame, data.returned)
	return true
}
