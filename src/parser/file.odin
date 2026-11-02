package parser

import "../source"
import "../lexer"
import "../syntax"
import "../diagnostic"

@(private="package")
File_Scope :: enum {Root, Block, Do, When}

@(private="package")
File_Frame :: struct {
	scope: File_Scope,
	start, operator, condition_start, condition, then_branch, else_operator: int,
	single: bool,
}

@(private="package")
file_append :: proc(data: ^Expression_Data, first, last: ^int, child: int) {
	if first^ == 0 {first^ = child} else {data.nodes[last^ - 1].next = child}
	last^ = child
}

@(private="package")
file_declaration_done :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	kind := expression_peek(data)
	if kind != .Semicolon && kind != .EOF && !((frame.file.scope == .Block || frame.file.scope == .Do) && kind == .Close_Brace) && !(frame.file.scope == .Do && kind == .Kw_Else) {
		data.handoff = true
		return
	}
	node := expression_list_node(data, .Value_Declaration, frame.separator, data.position, frame.argument)
	file_append(data, &frame.first, &frame.last, node)
	frame.phase = .File_Next
}

@(private="package")
file_when_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	scope := frame.file.scope
	frame.file = File_Frame{scope = scope, start = data.position}
	frame.file.operator = expression_node(data, .Operator, data.position, data.position + 1)
	data.position += 1
	frame.file.condition_start = data.position
	frame.phase = .File_When_Condition
	expression_push(data, 1, false, false, header_context = true)
}

@(private="package")
file_when_block :: proc(data: ^Expression_Data, frame: ^Expression_Frame, alternative: bool, snapshot: source.Snapshot) {
	if data.position + 1 < data.end && data.tokens[data.position].synthetic && data.tokens[data.position + 1].kind == .Open_Brace {data.position += 1}
	if expression_peek(data) == .Kw_Do {
		anchor := frame.file.start
		if alternative {anchor = int(data.nodes[frame.file.else_operator - 1].node.tokens.start)}
		if data.position + 1 >= data.end {data.handoff = true; return}
		view, _ := source.view(snapshot)
		if !file_do_same_line(view.text, data.tokens[anchor].span.start, data.tokens[data.position].span.start) || !file_do_same_line(view.text, data.tokens[data.position].span.start, data.tokens[data.position + 1].span.start) {
			data.handoff = true
			return
		}
		frame.phase = .File_When_Else if alternative else .File_When_Then
		expression_push(data, 0, false, false)
		body := &data.frames[data.depth - 1]
		body.phase = .File_Next
		body.file.scope = .Do
		body.postfix = true
		data.position += 1
		return
	}
	if expression_peek(data) != .Open_Brace {data.handoff = true; return}
	frame.phase = .File_When_Else if alternative else .File_When_Then
	expression_push(data, 0, false, false)
	block := &data.frames[data.depth - 1]
	block.phase = .File_Next
	block.file.scope = .Block
	block.postfix = true
	data.position += 1
}

@(private="package")
file_when_done :: proc(data: ^Expression_Data, frame: ^Expression_Frame, alternative: int) {
	f := &frame.file
	children := [?]int{f.operator, f.condition, f.then_branch, f.else_operator, alternative}
	node := expression_node(data, .When_Statement, f.start, data.position, children[:])
	if f.scope == .When {
		expression_finish(data, node)
	} else {
		file_append(data, &frame.first, &frame.last, node)
		frame.phase = .File_Next
	}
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
		if frame.file.single && frame.first != 0 {
			expression_finish(data, frame.first)
		} else if frame.file.scope == .Do && frame.first != 0 {
			body := expression_list_node(data, .Do_Body, frame.start, data.position, frame.first)
			expression_finish(data, body)
		} else if kind == .Semicolon {
			data.position += 1
		} else if kind == .Close_Brace && frame.file.scope == .Block {
			data.position += 1
			block := expression_list_node(data, .Block_Statement, frame.start, data.position, frame.first)
			expression_finish(data, block)
		} else if kind == .EOF {
			if !frame.postfix || frame.file.scope != .Root {data.handoff = true; return true}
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
		} else if frame.postfix && kind == .At {
			scope := frame.file.scope
			frame.phase = .File_Attribute
			expression_push(data, 0, false, false)
			attribute := &data.frames[data.depth - 1]
			attribute.phase = .Attribute_Start
			attribute.attributes.file_item = true
			attribute.attributes.file_scope = scope
		} else if frame.postfix && kind == .Kw_Import && frame.file.scope == .Root {
			file_import(data, frame)
		} else if frame.postfix && kind == .Kw_Foreign {
			if data.position + 1 < data.end && data.tokens[data.position + 1].kind == .Kw_Import && frame.file.scope != .Root {data.handoff = true; return true}
			frame.separator = data.position
			frame.phase = .File_Foreign
			expression_push(data, 0, false, false)
			item := &data.frames[data.depth - 1]
			item.phase = .Foreign_Start
			item.foreign_declaration.file_item = true
		} else if frame.postfix && kind == .Kw_When {
			file_when_start(data, frame)
		} else {
			data.handoff = true
		}
		return true
	case .File_Attribute:
		if data.returned == 0 {data.handoff = true; return true}
		file_append(data, &frame.first, &frame.last, data.returned)
		frame.phase = .File_Next
		return true
	case .File_Foreign:
		if data.returned == 0 || (kind != .Semicolon && kind != .EOF && !((frame.file.scope == .Block || frame.file.scope == .Do) && kind == .Close_Brace) && !(frame.file.scope == .Do && kind == .Kw_Else)) {data.handoff = true; return true}
		children := [?]int{data.returned}
		region := expression_node(data, .Region, frame.separator, data.position, children[:])
		file_append(data, &frame.first, &frame.last, region)
		frame.phase = .File_Next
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
	case .File_When_Condition:
		if data.returned == 0 {data.handoff = true; return true}
		children := [?]int{data.returned}
		region := expression_node(data, .Value_Region, frame.file.condition_start, data.position, children[:])
		condition_children := [?]int{region}
		frame.file.condition = expression_node(data, .Condition, frame.file.condition_start, data.position, condition_children[:])
		file_when_block(data, frame, false, snapshot)
		return true
	case .File_When_Then:
		frame.file.then_branch = data.returned
		if data.position + 1 < data.end && data.tokens[data.position].synthetic && data.tokens[data.position + 1].kind == .Kw_Else {data.position += 1}
		if expression_peek(data) != .Kw_Else {
			file_when_done(data, frame, 0)
			return true
		}
		frame.file.else_operator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		if expression_peek(data) == .Kw_When {
			frame.phase = .File_When_Else
			expression_push(data, 0, false, false)
			nested := &data.frames[data.depth - 1]
			nested.file.scope = .When
			file_when_start(data, nested)
		} else {
			file_when_block(data, frame, true, snapshot)
		}
		return true
	case .File_When_Else:
		file_when_done(data, frame, data.returned)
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
