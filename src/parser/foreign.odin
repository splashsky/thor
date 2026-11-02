package parser

import "../source"
import "../lexer"
import "../syntax"
import "../diagnostic"

@(require_results)
measure_foreign :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool) -> (Foreign_Result, Expression_Error) {
	result, error := measure_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, .Foreign)
	return Foreign_Result{result.node_count, result.diagnostic_count, result.region_count, result.expression, result.has_errors}, error
}

@(require_results)
parse_foreign :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool, nodes: []syntax.Node, messages: []diagnostic.Message) -> (Foreign_Result, Expression_Error) {
	result, error := parse_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, .Foreign, nodes, messages)
	return Foreign_Result{result.node_count, result.diagnostic_count, result.region_count, result.expression, result.has_errors}, error
}

@(private="package")
Foreign_Frame :: struct {
	operator, import_operator, name, list_start, first, last, item_start: int,
	multiple, file_item: bool,
}

@(private="package")
foreign_import_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	f := &frame.foreign_declaration
	if f.first == 0 && f.multiple {
		expression_message(data, "PAR112", "A foreign import needs at least one path.", "Write a quoted path or a nonempty braced list of paths.", int(data.nodes[f.name - 1].node.tokens.start) if f.name != 0 else frame.start)
	}
	list := 0
	if f.multiple || f.first != 0 {list = expression_list_node(data, .Foreign_Path_List, f.list_start, data.position, f.first)}
	children := [?]int{f.operator, f.import_operator, f.name, list}
	declaration := expression_node(data, .Foreign_Import_Declaration, frame.start, data.position, children[:])
	expression_finish(data, declaration)
}

@(private="package")
foreign_paths_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	if expression_peek(data) == .Close_Brace {
		data.position += 1
	} else {
		expression_message(data, "PAR113", "The foreign path list needs a closing '}'.", "Separate paths with commas and close the list with '}'.")
	}
	foreign_import_complete(data, frame)
}

@(private="package")
foreign_block :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	f := &frame.foreign_declaration
	if data.position + 1 < data.end && data.tokens[data.position].synthetic && data.tokens[data.position + 1].kind == .Open_Brace {data.position += 1}
	body := 0
	if expression_peek(data) == .Open_Brace {
		start := data.position
		if f.file_item {
			f.item_start = start
			frame.phase = .Foreign_Body
			statement_block_push(data, .Foreign_File)
			return
		}
		depth := 0
		for data.position < data.end {
			kind := data.tokens[data.position].kind
			if kind == .Open_Brace {depth += 1}
			if kind == .Close_Brace {depth -= 1}
			data.position += 1
			if depth == 0 {break}
		}
		if depth != 0 {expression_message(data, "PAR114", "The foreign block needs a closing '}'.", "Close the foreign declarations with '}'.")}
		body = expression_node(data, .Foreign_Body_Region, start, data.position)
		data.result.region_count += 1
	} else {
		expression_message(data, "PAR114", "The foreign block needs an opening '{'.", "Put the foreign declarations in braces.")
	}
	children := [?]int{f.operator, f.name, body}
	declaration := expression_node(data, .Foreign_Block_Declaration, frame.start, data.position, children[:])
	expression_finish(data, declaration)
}

@(private="package", require_results)
expression_foreign_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	f := &frame.foreign_declaration
	#partial switch frame.phase {
	case .Foreign_Start:
		if kind != .Kw_Foreign {
			expression_message(data, "PAR109", "A foreign declaration must start with 'foreign'.", "Write 'foreign' before an import or a declaration block.")
			expression_finish(data, 0)
			return true
		}
		f.operator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		if expression_peek(data) == .Kw_Import {
			f.import_operator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			if expression_peek(data) == .Identifier {
				point := data.position
				f.name = expression_node(data, .Name, point, point + 1)
				view, _ := source.view(snapshot)
				span := data.tokens[point].span
				if view.text[int(span.start):int(span.end)] == "_" {
					expression_message(data, "PAR111", "A foreign import cannot use the blank identifier as its name.", "Choose a library name or omit the explicit name.")
				}
				data.position += 1
			}
			f.list_start = data.position
			if expression_peek(data) == .Open_Brace {
				f.multiple = true
				data.position += 1
				frame.phase = .Foreign_Path_Next
			} else {
				if is_import_string(expression_peek(data)) {
					f.first = expression_node(data, .Literal_Expression, data.position, data.position + 1)
					data.position += 1
				} else {
					expression_message(data, "PAR112", "A single foreign import path must be quoted.", "Write a quoted path, or put path expressions in braces.")
				}
				foreign_import_complete(data, frame)
			}
		} else if expression_peek(data) == .Identifier || expression_peek(data) == .Open_Brace {
			if expression_peek(data) == .Identifier {
				f.name = expression_node(data, .Name, data.position, data.position + 1)
				data.position += 1
			}
			foreign_block(data, frame)
		} else {
			expression_message(data, "PAR110", "The foreign declaration needs an import or a declaration block.", "Write 'import' and a path, or an optional library name followed by braces.")
			children := [?]int{f.operator}
			expression_finish(data, expression_node(data, .Foreign_Block_Declaration, frame.start, data.position, children[:]))
		}
		return true
	case .Foreign_Path_Next:
		if kind == .Close_Brace || kind == .EOF {
			foreign_paths_complete(data, frame)
		} else {
			f.item_start = data.position
			frame.phase = .Foreign_Path_Value
			expression_push(data, 1, false, false)
		}
		return true
	case .Foreign_Path_Value:
		value := data.returned
		if value != 0 {
			if f.first == 0 {f.first = value} else {data.nodes[f.last - 1].next = value}
			f.last = value
		}
		if data.position == f.item_start && kind != .Close_Brace && kind != .EOF {data.position += 1}
		if expression_peek(data) == .Comma {
			data.position += 1
			frame.phase = .Foreign_Path_Next
		} else if expression_peek(data) == .Semicolon {
			point := data.position
			data.position += 1
			if !data.tokens[point].synthetic || expression_peek(data) != .Close_Brace {
				expression_message(data, "PAR113", "Foreign import paths need a comma between them.", "Add a comma after the preceding path.", point)
			}
			frame.phase = .Foreign_Path_Next
		} else {
			foreign_paths_complete(data, frame)
		}
		return true
	case .Foreign_Body:
		if data.returned == 0 {data.handoff = true; return true}
		body_children := [?]int{data.returned}
		body := expression_node(data, .Foreign_Body_Region, f.item_start, data.position, body_children[:])
		children := [?]int{f.operator, f.name, body}
		declaration := expression_node(data, .Foreign_Block_Declaration, frame.start, data.position, children[:])
		expression_finish(data, declaration)
		return true
	}
	return false
}
