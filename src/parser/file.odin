package parser

import "../source"
import "../lexer"
import "../syntax"
import "../diagnostic"

@(private="package")
file_append :: proc(data: ^Expression_Data, first, last: ^int, child: int) {
	if first^ == 0 {first^ = child} else {data.nodes[last^ - 1].next = child}
	last^ = child
}

@(private="package")
file_declaration_done :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	if expression_peek(data) != .Semicolon && expression_peek(data) != .EOF {
		data.handoff = true
		return
	}
	node := expression_list_node(data, .Value_Declaration, frame.separator, data.position, frame.argument)
	file_append(data, &frame.first, &frame.last, node)
	frame.phase = .File_Next
}

@(private="package")
file_value_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	data.position += 1
	frame.list_start = data.position
	frame.phase = .File_Value
	statement_push(data)
	statement_list_start(data, &data.frames[data.depth - 1], .File_Values)
}

@(private="package")
file_import :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	start := data.position
	data.position += 1
	name := 0
	if expression_peek(data) == .Identifier {
		name = expression_node(data, .Name, data.position, data.position + 1)
		data.position += 1
	}
	if !is_import_string(expression_peek(data)) {data.handoff = true; return}
	path_start := data.position
	path := expression_node(data, .Literal_Expression, path_start, path_start + 1)
	data.position += 1
	if expression_peek(data) != .Semicolon && expression_peek(data) != .EOF {
		data.handoff = true
		return
	}
	path_children := [?]int{path}
	region := expression_node(data, .Value_Region, path_start, data.position, path_children[:])
	children := [?]int{name, region}
	node := expression_node(data, .Import_Declaration, start, data.position, children[:])
	file_append(data, &frame.first, &frame.last, node)
}

@(private="package")
file_declaration_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	frame.separator = data.position
	frame.argument, frame.argument_start = 0, 0
	for {
		if expression_peek(data) != .Identifier {data.handoff = true; return}
		name := expression_node(data, .Name, data.position, data.position + 1)
		file_append(data, &frame.argument, &frame.argument_start, name)
		data.position += 1
		if expression_peek(data) != .Comma {break}
		data.position += 1
	}
	if expression_peek(data) != .Colon {data.handoff = true; return}
	data.position += 1
	kind := expression_peek(data)
	if kind == .Colon || kind == .Assign {
		file_value_start(data, frame)
	} else if kind == .Semicolon || kind == .EOF {
		data.handoff = true
	} else {
		frame.list_start = data.position
		frame.phase = .File_Type
		type_push(data, false)
	}
}

@(private="package", require_results)
expression_file_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	#partial switch frame.phase {
	case .File_Next:
		if kind == .Semicolon {
			data.position += 1
		} else if kind == .EOF {
			if !frame.postfix {data.handoff = true; return true}
			file := expression_list_node(data, .File, 0, data.end, frame.first)
			expression_finish(data, file)
		} else if kind == .File_Tag && !frame.postfix {
			node := expression_node(data, .File_Tag, data.position, data.position + 1)
			file_append(data, &frame.first, &frame.last, node)
			data.position += 1
		} else if kind == .Kw_Package && !frame.postfix {
			start := data.position
			data.position += 1
			if expression_peek(data) != .Identifier {data.handoff = true; return true}
			view, _ := source.view(snapshot)
			span := data.tokens[data.position].span
			if view.text[span.start:span.end] == "_" {data.handoff = true; return true}
			name := expression_node(data, .Name, data.position, data.position + 1)
			data.position += 1
			if expression_peek(data) != .Semicolon && expression_peek(data) != .EOF {
				data.handoff = true
				return true
			}
			children := [?]int{name}
			node := expression_node(data, .Package_Clause, start, data.position, children[:])
			file_append(data, &frame.first, &frame.last, node)
			frame.postfix = true
		} else if frame.postfix && kind == .Identifier {
			file_declaration_start(data, frame)
		} else if frame.postfix && kind == .Kw_Import {
			file_import(data, frame)
		} else {
			data.handoff = true
		}
		return true
	case .File_Type:
		if data.returned == 0 {data.handoff = true; return true}
		children := [?]int{data.returned}
		node := expression_node(data, .Type_Region, frame.list_start, data.position, children[:])
		file_append(data, &frame.argument, &frame.argument_start, node)
		if kind == .Colon || kind == .Assign {
			file_value_start(data, frame)
		} else {
			file_declaration_done(data, frame)
		}
		return true
	case .File_Value:
		if data.returned == 0 {data.handoff = true; return true}
		children := [?]int{data.returned}
		node := expression_node(data, .Value_Region, frame.list_start, data.position, children[:])
		file_append(data, &frame.argument, &frame.argument_start, node)
		file_declaration_done(data, frame)
		return true
	}
	return false
}

@(require_results)
measure_file :: proc(snapshot: source.Snapshot, tokens: []Input_Token, workspace: Expression_Workspace, upstream_has_errors: bool) -> (File_Result, Expression_Error) {
	if len(tokens) == 0 {return {}, .Invalid_Stream}
	result, error := measure_grammar(snapshot, tokens, {0, syntax.Token_Index(len(tokens) - 1)}, workspace, upstream_has_errors, false, .File)
	return {result.node_count, result.diagnostic_count, result.region_count, result.has_errors, result.node_count > 0 && result.region_count == 0}, error
}

@(require_results)
parse_file :: proc(snapshot: source.Snapshot, tokens: []Input_Token, workspace: Expression_Workspace, upstream_has_errors: bool, nodes: []syntax.Node, messages: []diagnostic.Message) -> (File_Result, Expression_Error) {
	if len(tokens) == 0 {return {}, .Invalid_Stream}
	result, error := parse_grammar(snapshot, tokens, {0, syntax.Token_Index(len(tokens) - 1)}, workspace, upstream_has_errors, false, .File, nodes, messages)
	return {result.node_count, result.diagnostic_count, result.region_count, result.has_errors, result.node_count > 0 && result.region_count == 0}, error
}
