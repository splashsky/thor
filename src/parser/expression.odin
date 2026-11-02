package parser

import "../source"
import "../lexer"
import "../syntax"
import "../diagnostic"
import "core:mem"

@(private="package")
Expression_Node :: struct {
	node: syntax.Node,
	first, next, parent: int,
	output_id: syntax.Node_ID,
}

@(private="package")
Expression_Phase :: enum {
	Operand, Tail, Unary, Group, Binary, Middle, Last,
	Call_Next, Call_Argument, Call_Value,
	Index_Start, Index_First, Index_Last,
	Type_Element, Type_Header, Type_Capacity, Type_Map_Key,
	Type_Directive_Value,
	Matrix_Row, Matrix_Column, Bit_Set_Domain, Bit_Set_Backing,
	Bit_Field_Field_Type, Bit_Field_Width,
	Cast_Type, Cast_Value, Assert_Type,
	Aggregate_Base, Aggregate_Header, List_Next, List_Item, List_Value,
	Aggregate_Tag_Start, Aggregate_Tag_Value,
	Field_Type, Field_Default,
	Procedure_Next, Procedure_Parameter_Type, Procedure_Default,
	Procedure_After_Parameters, Procedure_Single_Result, Procedure_After_Results,
	Procedure_Body,
	Procedure_Group_Next, Procedure_Group_Entry,
	Polymorphic_Specialization, Procedure_Constraint,
	Statement_Start, Statement_Block_Next, Statement_Block_Append,
	Statement_List, Statement_Declaration_Type, Statement_Defer, Statement_Label,
	Attribute_Start, Attribute_Next, Attribute_Value, Attribute_Attach, Attribute_Declaration,
	Foreign_Start, Foreign_Path_Next, Foreign_Path_Value, Foreign_Body,
	Conditional_Initial, Conditional_Value, Conditional_Then, Conditional_Else,
	Loop_Initial, Loop_Condition, Loop_Post, Loop_Iteration, Loop_Body,
	Statement_Iteration,
	Statement_Directive_Call,
	Checking_Value, Checking_Statement,
	Control_Statement, Partial_Value,
	Call_Policy_Value, Call_Policy_Statement,
	Attribute_Group_Next, Attribute_Group_Value,
	Unroll_Argument_Next, Unroll_Argument, Unroll_Argument_Value, Unroll_Input, Unroll_Body,
	Asm_Group_Next, Asm_Group_Value,
	Switch_Initial, Switch_Value, Switch_Binding_Value,
	Switch_Next, Switch_Case_Value, Switch_Body_Next, Switch_Body_Append, Switch_Recovery,
	File_Next, File_Type, File_Value, File_Attribute, File_Foreign,
	File_When_Condition, File_When_Then, File_When_Else,
}

@(private="package")
Expression_Frame :: struct {
	phase: Expression_Phase,
	minimum: int,
	start, left, operator, middle, separator: int,
	list_start, first, last, argument, argument_start, spread: int,
	allow_newlines, allow_ranges, postfix, seen_spread, type_context, header_context, stop_in: bool,
	typeid_specialization, constraint_operand, stop_hash: bool,
	directive_call_only: bool,
	named_fields: bool,
	constructor: syntax.Kind,
	field_type, field_equal: int,
	procedure: Procedure_Frame,
	statement: Statement_Frame,
	conditional: Conditional_Frame,
	loop: Loop_Frame,
	switch_statement: Switch_Frame,
	tags: Aggregate_Tag_Frame,
	attributes: Attribute_Frame,
	foreign_declaration: Foreign_Frame,
	type_directive: Type_Directive_Frame,
	checking: Checking_Frame,
	control: Control_Directive_Frame,
	call_policy: Call_Policy_Frame,
	attribute_group: Constrained_Group_Frame,
	unroll: Unroll_Frame,
	assembly: Asm_Frame,
	file: File_Frame,
}

@(private="package")
Grammar_Context :: enum {Value, Value_List, Type, Body, Foreign, Foreign_Body_File, Foreign_Body_Procedure, Attribute_Group, File}

@(private="package")
Expression_Data :: struct {
	allocator: mem.Allocator,
	capacity: int,
	nodes: []Expression_Node,
	frames: []Expression_Frame,
	messages: []diagnostic.Message,
	tokens: []Input_Token,
	position, end, used, depth, returned, root, recovery_separator_end: int,
	allow_ranges, handoff: bool,
	entry: Grammar_Context,
	result: Expression_Result,
}

@(require_results)
create_expression_workspace :: proc(token_capacity: int, allocator: mem.Allocator) -> (Expression_Workspace, Expression_Error) {
	if token_capacity < 1 {
		return nil, .Invalid_Capacity
	}
	if token_capacity > (max(int) - 8) / 2 || u64(token_capacity) > (u64(max(u32)) - 8) / 2 {
		return nil, .Too_Large
	}
	count := 2 * token_capacity + 8
	if count > max(int) / size_of(Expression_Node) || count > max(int) / size_of(Expression_Frame) || count > max(int) / size_of(diagnostic.Message) {
		return nil, .Too_Large
	}
	if allocator.procedure == nil {
		return nil, .Invalid_Allocator
	}
	data, data_error := new(Expression_Data, allocator)
	if data_error != nil || data == nil {
		return nil, .Allocation_Failed
	}
	data.allocator = allocator
	data.capacity = token_capacity
	workspace := Expression_Workspace(data)
	succeeded := false
	defer if !succeeded {destroy_expression_workspace(&workspace)}
	nodes, node_error := make([]Expression_Node, count, allocator)
	if node_error != nil || len(nodes) != count {return nil, .Allocation_Failed}
	data.nodes = nodes
	frames, frame_error := make([]Expression_Frame, count, allocator)
	if frame_error != nil || len(frames) != count {return nil, .Allocation_Failed}
	data.frames = frames
	messages, message_error := make([]diagnostic.Message, count, allocator)
	if message_error != nil || len(messages) != count {return nil, .Allocation_Failed}
	data.messages = messages
	succeeded = true
	return workspace, .None
}

destroy_expression_workspace :: proc(workspace: ^Expression_Workspace) {
	if workspace == nil || workspace^ == nil {return}
	data := (^Expression_Data)(workspace^)
	allocator := data.allocator
	delete(data.nodes, allocator)
	delete(data.frames, allocator)
	delete(data.messages, allocator)
	free(data, allocator)
	workspace^ = nil
}

@(require_results)
expression_workspace_capacity :: proc(workspace: Expression_Workspace) -> (int, bool) {
	if workspace == nil {return 0, false}
	return (^Expression_Data)(workspace).capacity, true
}

@(private="package", require_results)
expression_precedence :: proc "contextless" (kind: lexer.Kind, allow_ranges: bool) -> int {
	#partial switch kind {
	case .Kw_Or_Else, .Question, .Kw_If, .Kw_When: return 1
	case .Range_Half, .Range_Full: return 2 if allow_ranges else 0
	case .Logical_Or: return 3
	case .Logical_And: return 4
	case .Equal, .Not_Equal, .Less, .Greater, .Less_Equal, .Greater_Equal: return 5
	case .Add, .Subtract, .Or, .Xor, .Kw_In, .Kw_Not_In: return 6
	case .Multiply, .Divide, .Remainder, .Modulo, .And, .And_Not, .Shift_Left, .Shift_Right: return 7
	}
	return 0
}

@(private="package", require_results)
expression_unary :: proc "contextless" (kind: lexer.Kind) -> bool {
	#partial switch kind {
	case .Add, .Subtract, .Xor, .And, .Not, .Double_Star, .Multiply, .Kw_Auto_Cast: return true
	}
	return false
}

@(private="package", require_results)
expression_literal :: proc "contextless" (kind: lexer.Kind) -> bool {
	#partial switch kind {
	case .Integer, .Float, .Imaginary, .Rune, .String, .Raw_String, .Multiline_String, .Multiline_Raw_String, .Undefined: return true
	}
	return false
}

@(private="package")
expression_message :: proc(data: ^Expression_Data, code, message, help: string, at := -1, severity := diagnostic.Severity.Error) {
	index := data.position if at < 0 else at
	data.messages[data.result.diagnostic_count] = diagnostic.Message{
		code = code, severity = severity, primary = data.tokens[index].span,
		message = message, help = help,
	}
	data.result.diagnostic_count += 1
	if severity == .Error {data.result.has_errors = true}
}

@(private="package")
expression_missing_operand :: proc(data: ^Expression_Data) {
	expression_message(data, "PAR013", "Syntax Error: Expected an operand", "Write a value, name, or parenthesized expression.")
	message := &data.messages[data.result.diagnostic_count - 1]
	message.primary.end = message.primary.start
}

@(private="package", require_results)
expression_group_closing_message :: proc(data: ^Expression_Data) -> string {
	prefix :: "Syntax Error: Expected ')', got '"
	#partial switch data.tokens[data.position].kind {
	case .EOF: return prefix + "EOF'"
	case .Semicolon: return prefix + "newline'" if data.tokens[data.position].synthetic else prefix + ";'"
	case .Kw_Package: return prefix + "package'"
	case .Kw_Foreign: return prefix + "foreign'"
	case .Kw_Import: return prefix + "import'"
	case .Kw_If: return prefix + "if'"
	case .Kw_For: return prefix + "for'"
	case .Kw_When: return prefix + "when'"
	case .Kw_Return: return prefix + "return'"
	case .Kw_Switch: return prefix + "switch'"
	case .Kw_Defer: return prefix + "defer'"
	case .Kw_Using: return prefix + "using'"
	case .Kw_Break: return prefix + "break'"
	case .Kw_Continue: return prefix + "continue'"
	case .Kw_Fallthrough: return prefix + "fallthrough'"
	case .Hash: return prefix + "#'"
	}
	return ""
}

@(private="package", require_results)
expression_node :: proc(data: ^Expression_Data, kind: syntax.Kind, start, end: int, children: []int = nil) -> int {
	id := data.used + 1
	span := data.tokens[start].span
	span.end = span.start
	if end > start {span.end = data.tokens[end - 1].span.end}
	data.nodes[data.used] = Expression_Node{node = {kind, 0, span, {syntax.Token_Index(start), syntax.Token_Index(end)}}}
	data.used += 1
	last := 0
	for child in children {
		if child == 0 {continue}
		if last == 0 {
			data.nodes[id - 1].first = child
		} else {
			data.nodes[last - 1].next = child
		}
		data.nodes[child - 1].parent = id
		data.nodes[child - 1].next = 0
		last = child
	}
	return id
}

@(private="package")
expression_push :: proc(data: ^Expression_Data, minimum: int, allow_newlines, allow_ranges: bool, type_context := false, header_context := false, stop_in := false, constraint_operand := false, stop_hash := false) {
	data.frames[data.depth] = Expression_Frame{minimum = minimum, start = data.position, allow_newlines = allow_newlines, allow_ranges = allow_ranges, type_context = type_context, header_context = header_context, stop_in = stop_in, constraint_operand = constraint_operand, stop_hash = stop_hash}
	data.depth += 1
}

@(private="package")
expression_finish :: proc(data: ^Expression_Data, node: int) {
	data.returned = node
	data.depth -= 1
}

@(private="package", require_results)
expression_peek :: proc "contextless" (data: ^Expression_Data) -> lexer.Kind {
	return .EOF if data.position == data.end else data.tokens[data.position].kind
}

@(private="package")
expression_parse :: proc(data: ^Expression_Data, snapshot: source.Snapshot) {
	if data.entry == .File {
		expression_push(data, 0, false, false)
		data.frames[data.depth - 1].phase = .File_Next
	} else if data.entry == .Foreign_Body_File || data.entry == .Foreign_Body_Procedure {
		if expression_peek(data) != .Open_Brace {
			expression_message(data, "PAR118", "The foreign declaration body needs an opening '{'.", "Enclose the declarations in braces.")
			return
		}
		scope := Statement_Context.Foreign_File if data.entry == .Foreign_Body_File else Statement_Context.Foreign_Procedure
		statement_block_push(data, scope)
	} else if data.entry == .Foreign {
		expression_push(data, 0, false, false)
		data.frames[data.depth - 1].phase = .Foreign_Start
	} else if data.entry == .Body {
		if expression_peek(data) != .Open_Brace {
			expression_message(data, "PAR045", "A statement body needs an opening '{'.", "Enclose the statements in '{' and '}'.")
			return
		}
		statement_push(data)
	} else if data.entry == .Attribute_Group {
		constrained_group_push(data)
	} else if data.entry == .Value_List {
		statement_push(data)
		statement_list_start(data, &data.frames[data.depth - 1], .File_Values)
	} else {
		expression_push(data, 8 if data.entry == .Type else 1, false, data.allow_ranges, data.entry == .Type)
	}
	for data.depth > 0 && !data.handoff {
		frame := &data.frames[data.depth - 1]
		if expression_skips_newlines(frame) {
			for data.position < data.end && data.tokens[data.position].synthetic {data.position += 1}
		}
		kind := expression_peek(data)
		if expression_file_phase(data, frame, kind, snapshot) {continue}
		if expression_foreign_phase(data, frame, kind, snapshot) {continue}
		if expression_polymorphic_phase(data, frame, kind) {continue}
		if expression_switch_phase(data, frame, kind) {continue}
		if expression_loop_phase(data, frame, kind, snapshot) {continue}
		if expression_conditional_phase(data, frame, kind, snapshot) {continue}
		if expression_attribute_phase(data, frame, kind) {continue}
		if expression_unroll_phase(data, frame, kind, snapshot) {continue}
		if expression_control_directive_phase(data, frame, kind, snapshot) {continue}
		if expression_checking_phase(data, frame, kind, snapshot) {continue}
		if expression_call_policy_phase(data, frame, kind, snapshot) {continue}
		if expression_attribute_group_phase(data, frame, kind) {continue}
		if expression_basic_directive_statement(data, frame, kind, snapshot) {continue}
		if expression_statement_phase(data, frame, kind, snapshot) {continue}
		if expression_asm_phase(data, frame, kind) {continue}
		if expression_procedure_phase(data, frame, kind, snapshot) {continue}
		if expression_aggregate_tag_phase(data, frame, kind, snapshot) {continue}
		if expression_aggregate_phase(data, frame, kind) {continue}
		if expression_specialized_phase(data, frame, kind) {continue}
		if expression_type_phase(data, frame, kind) {continue}
		if expression_type_directive_phase(data, frame) {continue}
		if expression_postfix_phase(data, frame, kind) {continue}
		#partial switch frame.phase {
		case .Operand:
			frame.start = data.position
			if frame.stop_hash && kind == .Hash && !frame.type_context && !frame.constraint_operand {
				expression_message(data, "PAR013", "The header tag needs an expression before the next tag.", "Write a parenthesized expression after the tag.")
				expression_finish(data, 0)
				continue
			}
			if expression_polymorphic_operand(data, frame, kind, snapshot) {continue}
			if frame.header_context && !frame.constraint_operand && frame.minimum == 1 && kind == .Open_Brace {
				expression_message(data, "PAR013", "The expression needs an operand before the branch body.", "Write a value before '{'.")
				expression_finish(data, 0)
				continue
			}
			if expression_procedure_operand(data, frame, kind) {continue}
			if expression_asm_operand(data, frame, kind) {continue}
			if expression_aggregate_operand(data, frame, kind) {continue}
			if expression_type_operand(data, frame, kind) {continue}
			if expression_specialized_operand(data, frame, kind) {continue}
			if expression_type_directive_operand(data, frame, kind, snapshot) {continue}
			if expression_basic_directive_operand(data, frame, kind, snapshot) {continue}
			if expression_checking_operand(data, frame, kind, snapshot) {continue}
			if expression_control_directive_operand(data, frame, kind, snapshot) {continue}
		if expression_call_policy_operand(data, frame, kind, snapshot) {continue}
			if frame.type_context && (((expression_unary(kind) && kind != .Multiply) || kind == .Dot) || kind == .Open_Brace) {
				expression_message(data, "PAR025", "Syntax Error: Expected a type", "Write a type name or a type constructor.")
				if kind != .Open_Brace && data.position < data.end {data.position += 1}
				expression_finish(data, 0)
				continue
			}
			if expression_unary(kind) {
				frame.operator = expression_node(data, .Operator, data.position, data.position + 1)
				frame.phase = .Unary
				data.position += 1
				if kind == .Not {
					for data.position < data.end && data.tokens[data.position].synthetic {data.position += 1}
				}
				expression_push(data, 8, frame.allow_newlines, frame.allow_ranges, header_context = frame.header_context, stop_in = frame.stop_in, constraint_operand = frame.constraint_operand, stop_hash = frame.stop_hash)
			} else if kind == .Open_Paren {
				data.position += 1
				frame.phase = .Group
				expression_push(data, 1, true, frame.allow_ranges)
			} else if expression_literal(kind) || kind == .Identifier || kind == .Kw_Context || kind == .Kw_Typeid {
				node_kind := syntax.Kind.Literal_Expression if expression_literal(kind) else syntax.Kind.Identifier_Expression
				frame.left = expression_node(data, node_kind, data.position, data.position + 1)
				data.position += 1
				frame.phase = .Tail
				frame.postfix = true
			} else if kind == .Dot && data.position + 1 < data.end && data.tokens[data.position + 1].kind == .Identifier {
				op := expression_node(data, .Operator, data.position, data.position + 1)
				name := expression_node(data, .Name, data.position + 1, data.position + 2)
				children := [?]int{op, name}
				data.position += 2
				frame.left = expression_node(data, .Implicit_Selector_Expression, frame.start, data.position, children[:])
				frame.phase = .Tail
			} else if kind == .EOF || kind == .Close_Paren || kind == .Close_Bracket || kind == .Close_Brace || kind == .Comma || kind == .Colon || kind == .Semicolon || kind == .Kw_Else || kind == .Kw_Case {
				if frame.type_context {
					expression_message(data, "PAR025", "A type is needed here.", "Write a type name or a type constructor.")
				} else {
					expression_missing_operand(data)
					for data.position < data.end {
						k := data.tokens[data.position].kind
						if k == .Semicolon || k == .Kw_Case || k == .Kw_Package || k == .Kw_Foreign || k == .Kw_Import || k == .Kw_If || k == .Kw_For || k == .Kw_When || k == .Kw_Return || k == .Kw_Switch || k == .Kw_Defer || k == .Kw_Using || k == .Kw_Break || k == .Kw_Continue || k == .Kw_Fallthrough || k == .Hash {break}
						data.position += 1
					}
				}
				expression_finish(data, 0)
			} else if kind == .Increment || kind == .Decrement {
				expression_message(data, "PAR017", "Increment and decrement operators cannot be used in expressions.", "Use an assignment to change the value.")
				data.position += 1
			} else if kind == .Assign || kind == .Range {
				expression_missing_operand(data)
				data.position += 1
			} else if kind == .Kw_Defer || kind == .Kw_Return || kind == .Kw_Break || kind == .Kw_Continue || kind == .Kw_Fallthrough || kind == .Kw_If || kind == .Kw_When || kind == .Kw_For || kind == .Kw_Switch {
				// Control statements can never start a value operand
				// (Odin has no if/for/switch/when expressions):
				// report and skip the keyword instead of handing off
				// silently, which used to fail the pipeline with no
				// finding at all. Skipping mirrors the neighbouring
				// recovery branches and guarantees progress. Type
				// context keeps the opaque handoff so declarations,
				// headers, and opaque directives stay distinct.
				if !frame.type_context {
					expression_missing_operand(data)
					data.position += 1
					expression_finish(data, 0)
				} else {
					data.handoff = true
				}
			} else {
				data.handoff = true
			}
		case .Unary:
			children := [?]int{frame.operator, data.returned}
			frame.left = expression_node(data, .Unary_Expression, frame.start, data.position, children[:])
			frame.phase = .Tail
			frame.postfix = false
		case .Group:
			if kind == .Close_Paren {
				data.position += 1
			} else {
				message := expression_group_closing_message(data)
				if message != "" {
					expression_message(data, "PAR015", message, "Close the expression with ')'.")
					data.messages[data.result.diagnostic_count - 1].primary.end = data.messages[data.result.diagnostic_count - 1].primary.start
				} else {
					expression_message(data, "PAR015", "The parenthesized expression needs a closing ')'.", "Close the expression with ')'.")
				}
				if data.position < data.end {
					separator := data.tokens[data.position].kind == .Semicolon
					data.position += 1
					if separator {data.recovery_separator_end = data.position}
				}
			}
			children := [?]int{data.returned}
			frame.left = expression_node(data, .Parenthesized_Expression, frame.start, data.position, children[:])
			frame.phase = .Tail
			frame.postfix = true
		case .Binary:
			op := data.tokens[int(data.nodes[frame.operator - 1].node.tokens.start)].kind
			node_kind := syntax.Kind.Binary_Expression
			if op == .Kw_Or_Else {node_kind = .Or_Else_Expression}
			if op == .Range_Half || op == .Range_Full {node_kind = .Range_Expression}
			children := [?]int{frame.left, frame.operator, data.returned}
			frame.left = expression_node(data, node_kind, frame.start, data.position, children[:])
			frame.phase = .Tail
			frame.postfix = false
		case .Middle:
			frame.middle = data.returned
			op := data.tokens[int(data.nodes[frame.operator - 1].node.tokens.start)].kind
			expected := lexer.Kind.Colon if op == .Question else lexer.Kind.Kw_Else
			if kind == expected {
				frame.separator = expression_node(data, .Operator, data.position, data.position + 1)
				data.position += 1
			} else {
				expression_message(data, "PAR016", "The conditional expression needs its alternative separator.", "Use ':' after a '?' branch, or 'else' after an 'if' or 'when' condition.")
			}
			frame.phase = .Last
			expression_push(data, 1, frame.allow_newlines, frame.allow_ranges, header_context = frame.header_context, stop_in = frame.stop_in, constraint_operand = frame.constraint_operand, stop_hash = frame.stop_hash)
		case .Last:
			children := [?]int{frame.left, frame.operator, frame.middle, frame.separator, data.returned}
			frame.left = expression_node(data, .Conditional_Expression, frame.start, data.position, children[:])
			frame.phase = .Tail
			frame.postfix = false
		case .Tail:
			if kind == .Open_Brace && !frame.type_context && !frame.header_context && frame.postfix && expression_literal_type(data, frame.left) {
				frame.constructor = .Composite_Expression
				frame.operator, frame.middle = 0, 0
				expression_body_start(data, frame)
				continue
			}
			if frame.postfix && expression_postfix_tail(data, frame, kind) {continue}
			precedence := expression_precedence(kind, frame.allow_ranges)
			if frame.stop_in && (kind == .Kw_In || kind == .Kw_Not_In) {precedence = 0}
			if precedence >= frame.minimum {
				frame.operator = expression_node(data, .Operator, data.position, data.position + 1)
				data.position += 1
				if kind == .Question || kind == .Kw_If || kind == .Kw_When {
					frame.phase = .Middle
					expression_push(data, 1, frame.allow_newlines, frame.allow_ranges, header_context = frame.header_context, stop_in = frame.stop_in, constraint_operand = frame.constraint_operand, stop_hash = frame.stop_hash)
				} else {
					frame.phase = .Binary
					expression_push(data, precedence + 1, frame.allow_newlines, frame.allow_ranges, header_context = frame.header_context, stop_in = frame.stop_in, constraint_operand = frame.constraint_operand, stop_hash = frame.stop_hash)
				}
			} else if kind == .Hash && !frame.stop_hash {
				data.handoff = true
			} else {
				expression_finish(data, frame.left)
			}
		}
	}
}

@(private="package", require_results)
measure_grammar :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors, allow_ranges: bool, entry: Grammar_Context) -> (Expression_Result, Expression_Error) {
	validation := syntax.validate_tokens(snapshot, tokens)
	if validation == .Invalid_Source {return {}, .Invalid_Source}
	if validation != .None {return {}, .Invalid_Stream}
	if range.start > range.end || u64(range.end) >= u64(len(tokens)) {return {}, .Invalid_Range}
	if workspace == nil {return {}, .Invalid_Workspace}
	data := (^Expression_Data)(workspace)
	if u64(range.end - range.start) > u64(data.capacity) {return {}, .Insufficient_Workspace}
	data.tokens = tokens
	defer data.tokens = nil
	data.position, data.end = int(range.start), int(range.end)
	data.used, data.depth, data.returned, data.root, data.recovery_separator_end = 0, 0, 0, 0, 0
	data.allow_ranges, data.handoff = allow_ranges, false
	data.entry = entry
	data.result = Expression_Result{has_errors = upstream_has_errors}
	for token in tokens[int(range.start):int(range.end)] {data.result.has_errors = data.result.has_errors || token.kind == .Invalid}
	inherited_errors := data.result.has_errors
	expression_parse(data, snapshot)
	expression := data.returned
	tail := 0
	if entry == .File {
		if data.handoff || expression == 0 {
			data.used = 0
			data.result = Expression_Result{has_errors = inherited_errors}
			return data.result, .None
		}
		data.root = expression
		data.result.node_count = data.used
		data.result.expression = 1
		return data.result, .None
	}
	if data.handoff {
		data.used = 0
		data.result = Expression_Result{region_count = 1, has_errors = inherited_errors}
		expression = expression_node(data, .Region, int(range.start), int(range.end))
	} else {
		if data.position < data.end && (expression != 0 || data.result.diagnostic_count == 0) {
			if entry == .Foreign_Body_File || entry == .Foreign_Body_Procedure {
				expression_message(data, "PAR119", "Unexpected tokens follow the foreign declaration body.", "End the body at its closing '}'.")
			} else if entry == .Foreign {
				expression_message(data, "PAR115", "Unexpected tokens follow the foreign declaration.", "End the declaration after its path or closing '}'.")
			} else if entry == .Body {
				expression_message(data, "PAR053", "Unexpected tokens follow the statement body.", "End the body at its closing '}'.")
			} else if entry == .Type {
				expression_message(data, "PAR026", "Unexpected tokens follow the type.", "Remove the extra tokens, or group a type-producing expression in parentheses.")
			} else if entry == .Attribute_Group {
				expression_message(data, "PAR107", "The attribute group needs a closing parenthesis.", "Separate entries with commas and close the group with ')'.")
			} else {
				expression_message(data, "PAR014", "Unexpected tokens follow the expression.", "Separate values with a comma, or remove the extra tokens.")
			}
		}
		if data.position < data.end {tail = expression_node(data, .Invalid, data.position, data.end)}
		if expression != 0 {data.result.expression = 3}
	}
	children := [?]int{expression, tail}
	region_kind := syntax.Kind.Value_Region
	switch entry {
	case .Value, .Value_List:
	case .Type: region_kind = .Type_Region
	case .Body: region_kind = .Body_Region
	case .Foreign: region_kind = .Declaration_Region
	case .Foreign_Body_File, .Foreign_Body_Procedure: region_kind = .Foreign_Body_Region
	case .Attribute_Group: region_kind = .Attribute_Group
	case .File:
	}
	data.root = expression_node(data, region_kind, int(range.start), int(range.end), children[:])
	data.result.node_count = data.used + 1
	return data.result, .None
}

@(private="package", require_results)
parse_grammar :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors, allow_ranges: bool, entry: Grammar_Context, nodes: []syntax.Node, messages: []diagnostic.Message) -> (Expression_Result, Expression_Error) {
	required, error := measure_grammar(snapshot, tokens, range, workspace, upstream_has_errors, allow_ranges, entry)
	if error != .None {return required, error}
	if len(nodes) < required.node_count || len(messages) < required.diagnostic_count {return required, .Insufficient_Buffers}
	if entry == .File && required.node_count == 0 {return required, .None}
	data := (^Expression_Data)(workspace)
	view, _ := source.view(snapshot)
	nodes[0] = syntax.Node{kind = .File, span = {view.file, 0, u64(len(view.text))}, tokens = {0, syntax.Token_Index(len(tokens))}}
	current := data.root
	if entry == .File {
		data.nodes[current - 1].output_id = 1
		current = data.nodes[current - 1].first
	}
	output_id := syntax.Node_ID(2)
	for current != 0 {
		temporary := &data.nodes[current - 1]
		temporary.output_id = output_id
		value := temporary.node
		value.parent = 1
		if temporary.parent != 0 {value.parent = data.nodes[temporary.parent - 1].output_id}
		nodes[int(output_id) - 1] = value
		output_id += 1
		if temporary.first != 0 {
			current = temporary.first
		} else {
			for current != 0 && data.nodes[current - 1].next == 0 {current = data.nodes[current - 1].parent}
			if current != 0 {current = data.nodes[current - 1].next}
		}
	}
	copy(messages, data.messages[:required.diagnostic_count])
	return required, .None
}

@(require_results)
measure_expression :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors, allow_ranges: bool) -> (Expression_Result, Expression_Error) {
	return measure_grammar(snapshot, tokens, range, workspace, upstream_has_errors, allow_ranges, .Value)
}

@(require_results)
parse_expression :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors, allow_ranges: bool, nodes: []syntax.Node, messages: []diagnostic.Message) -> (Expression_Result, Expression_Error) {
	return parse_grammar(snapshot, tokens, range, workspace, upstream_has_errors, allow_ranges, .Value, nodes, messages)
}

@(require_results)
parse_value_list :: proc(snapshot: source.Snapshot, tokens: []Input_Token, range: syntax.Token_Range, workspace: Expression_Workspace, upstream_has_errors: bool, nodes: []syntax.Node, messages: []diagnostic.Message) -> (Expression_Result, Expression_Error) {
	return parse_grammar(snapshot, tokens, range, workspace, upstream_has_errors, false, .Value_List, nodes, messages)
}
