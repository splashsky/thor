package parser

import "../source"
import "../lexer"
import "../syntax"
import "../diagnostic"

@(require_results)
measure_body :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool) -> (Body_Result, Expression_Error) {
	result, error := measure_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, .Body)
	return Body_Result{result.node_count, result.diagnostic_count, result.region_count, result.expression, result.has_errors}, error
}

@(require_results)
parse_body :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool, nodes: []syntax.Node, messages: []diagnostic.Message) -> (Body_Result, Expression_Error) {
	result, error := parse_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, .Body, nodes, messages)
	return Body_Result{result.node_count, result.diagnostic_count, result.region_count, result.expression, result.has_errors}, error
}

@(private="package")
Statement_List_Role :: enum {Left, Right, Values, Return, Using, File_Values}

@(private="package")
Statement_Context :: enum {Procedure, Foreign_File, Foreign_Procedure, Foreign_When_File, Foreign_When_Procedure}

@(private="package")
Statement_Frame :: struct {
	prefix, names, colon, type_node, operator, left: int,
	name_count, list_start, list_first, list_last, list_count, item_start: int,
	role: Statement_List_Role,
	header, iteration, loop_header: bool,
	scope: Statement_Context,
	// Set once a file-placement finding fires for this statement.
	// Nested statements inherit it through `statement_push` so only
	// the outermost violation reports, matching the reference.
	placement_reported: bool,
}

@(private="package", require_results)
statement_header_separator :: proc "contextless" (data: ^Expression_Data) -> bool {
	if expression_peek(data) != .Semicolon {return false}
	return !data.tokens[data.position].synthetic || data.position + 1 >= data.end || data.tokens[data.position + 1].kind != .Open_Brace
}

@(private="package")
statement_push :: proc(data: ^Expression_Data, header := false, iteration := false, loop_header := false, scope := Statement_Context.Procedure) {
	placement := false
	if data.depth > 0 {placement = data.frames[data.depth - 1].statement.placement_reported}
	expression_push(data, 0, false, false)
	data.frames[data.depth - 1].phase = .Statement_Start
	data.frames[data.depth - 1].statement.header = header
	data.frames[data.depth - 1].statement.iteration = iteration
	data.frames[data.depth - 1].statement.loop_header = loop_header
	data.frames[data.depth - 1].statement.scope = scope
	data.frames[data.depth - 1].statement.placement_reported = placement
}

@(private="package")
statement_block_push :: proc(data: ^Expression_Data, scope: Statement_Context) {
	statement_push(data, scope = scope)
	data.frames[data.depth - 1].phase = .Statement_Block_Next
	data.position += 1
}

@(private="package", require_results)
statement_assignment :: proc "contextless" (kind: lexer.Kind) -> bool {
	#partial switch kind {
	case .Assign, .Add_Assign, .Subtract_Assign, .Multiply_Assign, .Divide_Assign,
	     .Remainder_Assign, .Modulo_Assign, .And_Assign, .Or_Assign, .Xor_Assign,
	     .And_Not_Assign, .Shift_Left_Assign, .Shift_Right_Assign,
	     .Logical_And_Assign, .Logical_Or_Assign: return true
	}
	return false
}

@(private="package", require_results)
statement_end :: proc "contextless" (kind: lexer.Kind) -> bool {
	return kind == .Semicolon || kind == .Close_Brace || kind == .EOF
}

@(private="package", require_results)
statement_operand :: proc "contextless" (kind: lexer.Kind) -> bool {
	#partial switch kind {
	case .Identifier, .Kw_Context, .Kw_Proc, .Kw_Asm, .Kw_Using,
	     .Integer, .Float, .Imaginary, .Rune, .String, .Raw_String,
	     .Multiline_String, .Multiline_Raw_String, .Open_Paren, .Pointer,
	     .Add, .Subtract, .Xor, .Not, .And, .Multiply, .Increment, .Decrement:
		return true
	}
	return false
}

@(private="package", require_results)
expected_separator_message :: proc "contextless" (kind: lexer.Kind) -> string {
	prefix :: "Syntax Error: Expected ';', got "
	#partial switch kind {
	case .Identifier: return prefix + "identifier"
	case .Integer: return prefix + "integer"
	case .Float: return prefix + "float"
	case .Imaginary: return prefix + "imaginary"
	case .Rune: return prefix + "rune"
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String: return prefix + "string"
	case .Kw_Import: return prefix + "import"
	case .Kw_Foreign: return prefix + "foreign"
	case .Kw_Package: return prefix + "package"
	case .Kw_Typeid: return prefix + "typeid"
	case .Kw_Where: return prefix + "where"
	case .Kw_Else: return prefix + "else"
	case .Kw_For: return prefix + "for"
	case .Kw_Switch: return prefix + "switch"
	case .Kw_Do: return prefix + "do"
	case .Kw_Case: return prefix + "case"
	case .Kw_Break: return prefix + "break"
	case .Kw_Continue: return prefix + "continue"
	case .Kw_Fallthrough: return prefix + "fallthrough"
	case .Kw_Defer: return prefix + "defer"
	case .Kw_Return: return prefix + "return"
	case .Kw_Proc: return prefix + "proc"
	case .Kw_Struct: return prefix + "struct"
	case .Kw_Union: return prefix + "union"
	case .Kw_Enum: return prefix + "enum"
	case .Kw_Map: return prefix + "map"
	case .Kw_Dynamic: return prefix + "dynamic"
	case .Kw_Cast: return prefix + "cast"
	case .Kw_Distinct: return prefix + "distinct"
	case .Kw_Using: return prefix + "using"
	case .Kw_Context: return prefix + "context"
	case .Kw_Asm: return prefix + "asm"
	case .Assign: return prefix + "="
	case .Hash: return prefix + "#"
	case .At: return prefix + "@"
	case .Dollar: return prefix + "$"
	case .Add_Assign: return prefix + "+="
	case .Undefined: return prefix + "---"
	case .Open_Bracket: return prefix + "["
	case .Close_Bracket: return prefix + "]"
	case .Open_Brace: return prefix + "{"
	case .Colon: return prefix + ":"
	}
	return ""
}

@(private="package")
statement_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame, node: int) {
	if frame.statement.header {expression_finish(data, node); return}
	kind := expression_peek(data)
	if kind == .Semicolon {
		data.position += 1
	} else if data.recovery_separator_end == data.position && data.position > 0 {
		data.recovery_separator_end = 0
	} else if !statement_end(kind) {
		message := expected_separator_message(kind)
		if message == "" || data.position == 0 {
			expression_message(data, "PAR048", "The statement needs a separator before the next tokens.", "Start the next statement on a new line or add ';'.")
		} else {
			expression_message(data, "PAR048", message, "Start the next statement on a new line or add ';'.")
			span := data.tokens[data.position - 1].span
			data.messages[data.result.diagnostic_count - 1].primary = source.Span{span.file, span.end, span.end}
		}
	}
	expression_finish(data, node)
}

// Reports one procedure-scope foreign finding at an exact point
// span. The wording is reference-exact (including its prefix) under
// a dedicated code; measurement counts it through the shared path.
@(private="package")
statement_foreign_message :: proc(data: ^Expression_Data, code, message, help: string, span: source.Span) {
	data.messages[data.result.diagnostic_count] = diagnostic.Message{code = code, severity = .Error, primary = span, message = message, help = help}
	data.result.diagnostic_count += 1
	data.result.has_errors = true
}

// Reference-measured per-kind nouns for file-placement findings. Both
// the foreign grammar and the file outline report these with the shared
// `PAR117` code; only the span differs per emitter. Kinds without a
// file-scope noun (`do`, `using`, `else`, and general expressions)
// return "" and keep their own findings.
@(private="package", require_results)
file_placement_message :: proc "contextless" (kind: lexer.Kind) -> string {
	#partial switch kind {
	case .Kw_If:
		return "Syntax Error: You cannot use an if statement in the file scope"
	case .Kw_For:
		return "Syntax Error: You cannot use a for statement in the file scope"
	case .Kw_Switch:
		return "Syntax Error: You cannot use a switch statement in the file scope"
	case .Kw_Return:
		return "Syntax Error: You cannot use a return statement in the file scope"
	case .Kw_Defer:
		return "Syntax Error: You cannot use a defer statement in the file scope"
	case .Open_Brace:
		return "Syntax Error: You cannot use a block statement in the file scope"
	}
	return ""
}

// Consumes one `foreign import` item as a procedure-body statement,
// reporting the procedure-placement finding. Blank names take the
// illegal-name shape at the name point; anything else takes the
// placement shape at the name point (`foreign` when nameless).
// Single paths consume one token and brace lists match; the
// statement itself is dropped since checking never runs past the
// finding. Always handles `foreign import` in procedure scope.
@(private="package")
statement_foreign_import :: proc(data: ^Expression_Data, frame: ^Expression_Frame, snapshot: source.Snapshot, start, import_idx: int) -> bool {
	i := import_idx + 1
	name := -1
	if i < data.end && data.tokens[i].kind == .Identifier {
		name = i
		i += 1
	}
	point := name if name >= 0 else start
	blank := false
	if name >= 0 {
		view, _ := source.view(snapshot)
		span := data.tokens[name].span
		if u64(span.end) <= u64(len(view.text)) && span.start <= span.end {
			blank = view.text[span.start:span.end] == "_"
		}
	}
	at := data.tokens[point].span
	at.end = at.start
	if blank {
		statement_foreign_message(data, "PAR145", "Syntax Error: Illegal foreign import name: '_'", "Choose a library name or omit the explicit name.", at)
	} else {
		statement_foreign_message(data, "PAR144", "Syntax Error: You cannot use foreign import within a procedure. This must be done at the file scope", "Move the foreign import to the file scope.", at)
	}
	if i < data.end && data.tokens[i].kind == .Open_Brace {
		depth := 0
		for i < data.end {
			kind := data.tokens[i].kind
			if kind == .Open_Brace {
				depth += 1
			}
			if kind == .Close_Brace {
				depth -= 1
			}
			i += 1
			if depth == 0 {
				break
			}
		}
	} else if i < data.end && !statement_end(data.tokens[i].kind) {
		i += 1
	}
	data.position = i
	expression_finish(data, 0)
	return true
}

// Parses one `foreign` block as a procedure-body statement: the
// header operator, the optional library name, and a token-only
// body region for the foreign-body entry with its own counted
// obligation. Anything malformed answers false so the caller
// keeps the handoff path.
@(private="package")
statement_foreign_block :: proc(data: ^Expression_Data, frame: ^Expression_Frame, start, at: int) -> bool {
	at := at
	name := 0
	if at < data.end && data.tokens[at].kind == .Identifier {
		name = expression_node(data, .Name, at, at + 1)
		at += 1
		if at < data.end && data.tokens[at].synthetic && at + 1 < data.end && data.tokens[at + 1].kind == .Open_Brace {
			at += 1
		}
	}
	if at >= data.end || data.tokens[at].kind != .Open_Brace {
		return false
	}
	open := at
	depth := 0
	for at < data.end {
		kind := data.tokens[at].kind
		if kind == .Open_Brace {
			depth += 1
		}
		if kind == .Close_Brace {
			depth -= 1
		}
		at += 1
		if depth == 0 {
			break
		}
	}
	if depth != 0 {
		return false
	}
	operator := expression_node(data, .Operator, start, start + 1)
	body := expression_node(data, .Foreign_Body_Region, open, at)
	data.result.region_count += 1
	children := [?]int{operator, name, body}
	node := expression_node(data, .Foreign_Block_Declaration, start, at, children[:])
	data.position = at
	statement_complete(data, frame, node)
	return true
}

// Parses one `foreign` item as a procedure-body statement. Imports
// report the procedure-placement finding; blocks match into a
// token-only region. Anything else (including foreign scopes, which
// keep their entry) answers false so the caller keeps the handoff
// path.
@(private="package")
statement_foreign :: proc(data: ^Expression_Data, frame: ^Expression_Frame, snapshot: source.Snapshot) -> bool {
	s := &frame.statement
	if s.scope != .Procedure {
		return false
	}
	// Attributed blocks keep the handoff path so the attachment
	// survives opaquely instead of parsing unattributed: any `@`
	// after the previous separator marks one. (The attribute
	// parses on its own frame, so only the tokens tell.)
	j := data.position - 1
	for j >= 0 {
		kind := data.tokens[j].kind
		if kind == .At {
			return false
		}
		if kind == .Open_Brace || kind == .Close_Brace || (kind == .Semicolon && !data.tokens[j].synthetic) {
			break
		}
		j -= 1
	}
	start := data.position
	i := start + 1
	for i < data.end && data.tokens[i].kind == .Semicolon && data.tokens[i].synthetic {
		i += 1
	}
	if i < data.end && data.tokens[i].kind == .Kw_Import {
		return statement_foreign_import(data, frame, snapshot, start, i)
	}
	return statement_foreign_block(data, frame, start, i)
}

@(private="package")
statement_list_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, role: Statement_List_Role) {
	s := &frame.statement
	s.role, s.list_start, s.item_start = role, data.position, data.position
	s.list_first, s.list_last, s.list_count = 0, 0, 0
	frame.phase = .Statement_List
	expression_push(data, 1, false, false, header_context = s.header, stop_in = s.loop_header)
}

@(private="package")
statement_declaration_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame, values: int) {
	s := &frame.statement
	if values != 0 {
		constant := data.tokens[int(data.nodes[s.operator - 1].node.tokens.start)].kind == .Colon
		if s.list_count > s.name_count {
			expression_message(data, "PAR050", "The declaration has more values than names.", "Add a name for each value, or remove the extra values.")
		} else if constant && s.list_count < s.name_count {
			expression_message(data, "PAR050", "Every constant needs its own value.", "Provide a value for each declared name.")
		}
	}
	children := [?]int{s.prefix, s.names, s.colon, s.type_node, s.operator, values}
	node := expression_node(data, .Local_Declaration if s.scope == .Procedure else .Foreign_Value_Declaration, frame.start, data.position, children[:])
	statement_complete(data, frame, node)
}

@(private="package")
statement_initializer :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	s := &frame.statement
	kind := expression_peek(data)
	if s.scope != .Procedure || kind == .Colon {
		child := data.nodes[s.names - 1].first
		for child != 0 {
			node := &data.nodes[child - 1]
			if node.node.kind != .Name {
				expression_message(data, "PAR052", "A declaration name must be an identifier.", "Use a plain name before the declaration's ':'.", int(node.node.tokens.start))
			}
			child = node.next
		}
	}
	if kind == .Colon || kind == .Assign {
		s.operator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		statement_list_start(data, frame, .Values)
	} else {
		if s.type_node == 0 {
			expression_message(data, "PAR046", "The declaration needs a type or an initial value.", "Write a type after ':', or use ':=' or '::' followed by a value.")
		}
		statement_declaration_complete(data, frame, 0)
	}
}

@(private="package")
statement_declaration_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, list: int, snapshot: source.Snapshot) {
	s := &frame.statement
	if !s.header && data.position + 1 < data.end {
		next := data.tokens[data.position + 1].kind
		if next == .Hash {next = control_directive_label(data, snapshot, data.position + 1)}
		if label_attachment(next) || label_invalid_attachment(next) {
			label_start(data, frame, list, next)
			return
		}
	}
	s.names, s.name_count = list, s.list_count
	data.nodes[list - 1].node.kind = .Name_List
	child := data.nodes[list - 1].first
	for child != 0 {
		node := &data.nodes[child - 1]
		if node.node.kind == .Identifier_Expression && data.tokens[int(node.node.tokens.start)].kind == .Identifier {
			node.node.kind = .Name
		}
		child = node.next
	}
	s.colon = expression_node(data, .Operator, data.position, data.position + 1)
	data.position += 1
	kind := expression_peek(data)
	if kind == .Colon || kind == .Assign || statement_end(kind) {
		statement_initializer(data, frame)
	} else {
		frame.phase = .Statement_Declaration_Type
		type_push(data, false)
	}
}

@(private="package")
statement_list_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame, snapshot: source.Snapshot) {
	s := &frame.statement
	list := 0
	if s.list_start < data.position {
		list = expression_list_node(data, .Expression_List, s.list_start, data.position, s.list_first)
	}
	#partial switch s.role {
	case .Left, .Using:
		kind := expression_peek(data)
		if kind == .Kw_In && s.iteration && s.role == .Left {
			s.left = list
			s.operator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			frame.phase = .Statement_Iteration
			expression_push(data, 1, false, true, header_context = true, stop_in = true)
		} else if kind == .Colon && list != 0 {
			statement_declaration_start(data, frame, list, snapshot)
		} else if statement_assignment(kind) && s.role == .Left {
			s.left = list
			s.operator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			statement_list_start(data, frame, .Right)
		} else {
			if s.role == .Left && s.list_count > 1 {
				expression_message(data, "PAR049", "A statement needs one expression unless it assigns values.", "Use an assignment, or separate the expressions into statements.")
			}
			children := [?]int{s.prefix, list}
			node := expression_node(data, .Using_Statement if s.role == .Using else .Expression_Statement, frame.start, data.position, children[:])
			statement_complete(data, frame, node)
		}
	case .Right:
		children := [?]int{s.left, s.operator, list}
		node := expression_node(data, .Assignment_Statement, frame.start, data.position, children[:])
		if (s.scope == .Foreign_File || s.scope == .Foreign_When_File) && !s.placement_reported {
			s.placement_reported = true
			token := int(data.nodes[s.operator - 1].node.tokens.start)
			span := data.tokens[token].span
			statement_foreign_message(data, "PAR117", "Syntax Error: You cannot use a simple statement in the file scope", "Put executable statements inside a procedure.", source.Span{span.file, span.start, span.start})
		}
		statement_complete(data, frame, node)
	case .Values:
		statement_declaration_complete(data, frame, list)
	case .Return:
		children := [?]int{s.operator, list}
		node := expression_node(data, .Return_Statement, frame.start, data.position, children[:])
		statement_complete(data, frame, node)
	case .File_Values:
		expression_finish(data, list)
	}
}

@(private="package", require_results)
expression_statement_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	s := &frame.statement
	#partial switch frame.phase {
	case .Statement_Start:
		if s.header {
			statement_list_start(data, frame, .Left)
			return true
		}
		foreign_file_statement(data, frame, kind)
		#partial switch kind {
		case .Open_Brace:
			data.position += 1
			frame.phase = .Statement_Block_Next
		case .Semicolon:
			data.position += 1
			expression_finish(data, expression_node(data, .Empty_Statement, frame.start, data.position))
		case .Kw_Defer:
			s.operator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			frame.phase = .Statement_Defer
			statement_push(data, scope = s.scope)
		case .Kw_Return:
			s.operator = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			foreign_file_return(data, frame)
			if statement_end(expression_peek(data)) || expression_peek(data) == .Kw_Case {
				children := [?]int{s.operator}
				node := expression_node(data, .Return_Statement, frame.start, data.position, children[:])
				statement_complete(data, frame, node)
			} else {
				statement_list_start(data, frame, .Return)
			}
		case .Kw_Break, .Kw_Continue, .Kw_Fallthrough:
			op := expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			label := 0
			if kind != .Kw_Fallthrough && expression_peek(data) == .Identifier {
				label = expression_node(data, .Name, data.position, data.position + 1)
				data.position += 1
			}
			children := [?]int{op, label}
			node := expression_node(data, .Branch_Statement, frame.start, data.position, children[:])
			statement_complete(data, frame, node)
		case .Kw_If, .Kw_When:
			conditional_start(data, frame, kind)
		case .Kw_For:
			loop_start(data, frame)
		case .Kw_Switch:
			switch_start(data, frame)
		case .At:
			frame.phase = .Attribute_Start
		case .Kw_Foreign:
			if statement_foreign(data, frame, snapshot) {
				return true
			}
			data.handoff = true
		case .Kw_Import, .Hash, .Dollar:
			data.handoff = true
		case .EOF, .Close_Brace:
			expression_message(data, "PAR051", "A deferred statement is needed here.", "Write a statement or block after 'defer'.")
			expression_finish(data, 0)
		case:
			if !statement_operand(kind) {
				expression_message(data, "PAR054", "This token cannot start a statement.", "Write a declaration, assignment, call, block, or control statement.")
				data.position += 1
				node := expression_node(data, .Invalid, frame.start, data.position)
				statement_complete(data, frame, node)
				return true
			}
			role := Statement_List_Role.Left
			if kind == .Kw_Using {
				s.prefix = expression_node(data, .Operator, data.position, data.position + 1)
				data.position += 1
				role = .Using
			}
			statement_list_start(data, frame, role)
		}
		return true
	case .Statement_Block_Next:
		if kind == .Close_Brace || kind == .EOF || kind == .Kw_Case {
			if kind == .Close_Brace {data.position += 1} else {
				if foreign_direct_context(s.scope) {
					expression_message(data, "PAR118", "The foreign declaration body needs a closing '}'.", "Close the declarations with '}'.")
				} else {
					expression_message(data, "PAR047", "The statement body needs a closing '}'.", "Close the block with '}'.")
				}
			}
			block_kind := syntax.Kind.Foreign_Declaration_Block if foreign_direct_context(s.scope) else syntax.Kind.Block_Statement
			node := expression_list_node(data, block_kind, frame.start, data.position, frame.first)
			expression_finish(data, node)
		} else if data.tokens[data.position].synthetic {
			data.position += 1
		} else {
			frame.phase = .Statement_Block_Append
			statement_push(data, scope = s.scope)
		}
		return true
	case .Statement_Block_Append:
		child := data.returned
		if foreign_direct_context(s.scope) {foreign_item_check(data, child, s.scope == .Foreign_Procedure)}
		if child != 0 {
			if frame.last == 0 {frame.first = child} else {data.nodes[frame.last - 1].next = child}
			frame.last = child
		}
		frame.phase = .Statement_Block_Next
		return true
	case .Statement_List:
		item := data.returned
		if data.position == s.item_start && data.position < data.end && !statement_end(kind) && kind != .Kw_Case {
			item = expression_node(data, .Invalid, data.position, data.position + 1)
			data.position += 1
		}
		if item != 0 {
			if s.list_last == 0 {s.list_first = item} else {data.nodes[s.list_last - 1].next = item}
			s.list_last = item
			s.list_count += 1
		}
		if expression_peek(data) == .Comma {
			data.position += 1
			next := expression_peek(data)
			if s.role == .Return && (next == .Semicolon || next == .Close_Brace) {
				statement_list_complete(data, frame, snapshot)
			} else {
				s.item_start = data.position
				expression_push(data, 1, false, false, header_context = s.header, stop_in = s.loop_header)
			}
		} else {
			statement_list_complete(data, frame, snapshot)
		}
		return true
	case .Statement_Iteration:
		children := [?]int{s.left, s.operator, data.returned}
		expression_finish(data, expression_node(data, .Iteration_Clause, frame.start, data.position, children[:]))
		return true
	case .Statement_Declaration_Type:
		s.type_node = data.returned
		statement_initializer(data, frame)
		return true
	case .Statement_Label:
		children := [?]int{s.names, data.returned}
		node := expression_node(data, .Labeled_Statement, frame.start, data.position, children[:])
		if expression_peek(data) != .Semicolon && data.position > frame.start && data.tokens[data.position - 1].kind == .Semicolon {
			expression_finish(data, node)
		} else {
			statement_complete(data, frame, node)
		}
		return true
	case .Statement_Defer:
		child := data.returned
		target := statement_policy_target(data, child)
		if target != 0 {
			child_kind := data.nodes[target - 1].node.kind
			if child_kind == .Empty_Statement || child_kind == .Return_Statement || child_kind == .Defer_Statement {
				message := "A deferred statement cannot be empty."
				if child_kind == .Return_Statement {message = "A return statement cannot be deferred."}
				if child_kind == .Defer_Statement {message = "A defer statement cannot be deferred."}
				expression_message(data, "PAR051", message, "Defer a call, assignment, or block.", frame.start)
			}
		}
		children := [?]int{s.operator, child}
		node := expression_node(data, .Defer_Statement, frame.start, data.position, children[:])
		expression_finish(data, node)
		return true
	}
	return false
}
