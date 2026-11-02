package parser

import "../lexer"

@(private="package")
Attribute_Frame :: struct {
	first, last, list: int,
	group_start, at, list_start, entry_start, name, equal: int,
	entry_first, entry_last: int,
	value_start: int,
	file_item: bool,
	file_scope: File_Scope,
}

@(private="package")
attribute_group_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame, contents: int) {
	a := &frame.attributes
	children := [?]int{a.at, contents}
	group := expression_node(data, .Attribute_Group, a.group_start, data.position, children[:])
	if a.first == 0 {a.first = group} else {data.nodes[a.last - 1].next = group}
	a.last = group
	frame.phase = .Attribute_Attach
}

@(private="package")
attribute_arguments_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	a := &frame.attributes
	if expression_peek(data) == .Close_Paren {data.position += 1} else {
		expression_message(data, "PAR107", "The attribute group needs a closing ')'.", "Close the attribute group before its declaration.")
	}
	list := expression_list_node(data, .Attribute_Argument_List, a.list_start, data.position, a.entry_first)
	attribute_group_complete(data, frame, list)
}

@(private="package")
attribute_entry_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame, value: int) {
	a := &frame.attributes
	children := [?]int{a.name, a.equal, value}
	entry := expression_node(data, .Attribute_Entry, a.entry_start, data.position, children[:])
	if a.entry_first == 0 {a.entry_first = entry} else {data.nodes[a.entry_last - 1].next = entry}
	a.entry_last = entry
	kind := expression_peek(data)
	if kind == .Comma {
		data.position += 1
		frame.phase = .Attribute_Next
	} else if kind == .Semicolon {
		point := data.position
		data.position += 1
		if !data.tokens[point].synthetic || expression_peek(data) != .Close_Paren {
			expression_message(data, "PAR107", "Attribute entries need a comma between them.", "Add a comma after the preceding attribute entry.", point)
		}
		frame.phase = .Attribute_Next
	} else {
		attribute_arguments_complete(data, frame)
	}
}

@(private="package", require_results)
expression_attribute_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	a := &frame.attributes
	#partial switch frame.phase {
	case .Attribute_Start:
		a.group_start = data.position
		a.at = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		if expression_peek(data) == .Identifier {
			name := expression_node(data, .Name, data.position, data.position + 1)
			data.position += 1
			attribute_group_complete(data, frame, name)
		} else if expression_peek(data) == .Open_Paren {
			a.list_start, a.entry_first, a.entry_last = data.position, 0, 0
			data.position += 1
			frame.phase = .Attribute_Next
		} else {
			expression_message(data, "PAR105", "An attribute needs a name or a parenthesized group after '@'.", "Write '@name' or '@(name = value)'.")
			attribute_group_complete(data, frame, 0)
		}
		return true
	case .Attribute_Next:
		if kind == .Close_Paren || kind == .EOF || kind == .Close_Brace || kind == .Kw_Case {
			attribute_arguments_complete(data, frame)
			return true
		}
		a.entry_start, a.equal = data.position, 0
		if kind == .Identifier {
			a.name = expression_node(data, .Name, data.position, data.position + 1)
		} else {
			expression_message(data, "PAR106", "An attribute entry needs an identifier for its name.", "Write an attribute name before its optional '= value'.")
			a.name = expression_node(data, .Invalid, data.position, data.position + 1)
		}
		data.position += 1
		if expression_peek(data) == .Assign {
			a.equal = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			a.value_start = data.position
			frame.phase = .Attribute_Value
			expression_push(data, 1, false, false)
		} else {attribute_entry_complete(data, frame, 0)}
		return true
	case .Attribute_Value:
		value := data.returned
		if a.file_item {
			if value == 0 {data.handoff = true; return true}
			children := [?]int{value}
			value = expression_node(data, .Value_Region, a.value_start, data.position, children[:])
		}
		attribute_entry_complete(data, frame, value)
		return true
	case .Attribute_Attach:
		for data.position < data.end && data.tokens[data.position].synthetic {data.position += 1}
		if expression_peek(data) == .At {frame.phase = .Attribute_Start; return true}
		a.list = expression_list_node(data, .Attribute_List, frame.start, int(data.nodes[a.last - 1].node.tokens.end), a.first)
		foreign_import := a.file_scope == .Root && expression_peek(data) == .Kw_Foreign && data.position + 1 < data.end && data.tokens[data.position + 1].kind == .Kw_Import
		if a.file_item && expression_peek(data) != .Identifier && expression_peek(data) != .Kw_Import && !foreign_import {
			data.handoff = true
		} else if expression_peek(data) == .EOF || expression_peek(data) == .Close_Brace || expression_peek(data) == .Kw_Case {
			expression_message(data, "PAR108", "An attribute needs a declaration after it.", "Write the declaration after the attribute.")
			children := [?]int{a.list}
			expression_finish(data, expression_node(data, .Attributed_Declaration, frame.start, data.position, children[:]))
		} else {
			frame.phase = .Attribute_Declaration
			if a.file_item {
				expression_push(data, 0, false, false)
				file := &data.frames[data.depth - 1]
				file.phase = .File_Next
				file.postfix = true
				file.file.scope = a.file_scope
				file.file.single = true
			} else {
				statement_push(data, scope = frame.statement.scope)
			}
		}
		return true
	case .Attribute_Declaration:
		child := data.returned
		if a.file_item {
			if child == 0 {data.handoff = true; return true}
			children := [?]int{a.list, child}
			expression_finish(data, expression_node(data, .Attributed_Declaration, frame.start, data.position, children[:]))
			return true
		}
		target := statement_policy_target(data, child)
		if target == 0 || (data.nodes[target - 1].node.kind != .Local_Declaration && data.nodes[target - 1].node.kind != .Foreign_Value_Declaration) {
			expression_message(data, "PAR108", "An attribute must be followed by a declaration.", "Put the attribute before a declaration instead of a statement.", int(data.nodes[child - 1].node.tokens.start) if child != 0 else data.position)
		}
		children := [?]int{a.list, child}
		expression_finish(data, expression_node(data, .Attributed_Declaration, frame.start, data.position, children[:]))
		return true
	}
	return false
}
