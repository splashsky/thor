package parser

import "../source"
import "../lexer"

@(private="package", require_results)
polymorphic_identifier :: proc(data: ^Expression_Data, snapshot: source.Snapshot) -> int {
	if expression_peek(data) == .Identifier {
		view, _ := source.view(snapshot)
		span := data.tokens[data.position].span
		if span.end - span.start == 1 && view.text[int(span.start)] == '_' {
			expression_message(data, "PAR074", "A polymorphic name cannot be '_'.", "Write a non-blank identifier after '$'.")
		}
		name := expression_node(data, .Name, data.position, data.position + 1)
		data.position += 1
		return name
	}
	expression_message(data, "PAR074", "The '$' marker needs an identifier after it.", "Write a name after '$'.")
	kind := expression_peek(data)
	if kind == .EOF || kind == .Close_Paren || kind == .Close_Bracket || kind == .Close_Brace || kind == .Open_Brace || kind == .Comma || kind == .Colon || kind == .Semicolon || kind == .Kw_Case {return 0}
	invalid := expression_node(data, .Invalid, data.position, data.position + 1)
	data.position += 1
	return invalid
}

@(private="package", require_results)
polymorphic_name :: proc(data: ^Expression_Data, snapshot: source.Snapshot) -> int {
	start := data.position
	marker := expression_node(data, .Operator, data.position, data.position + 1)
	data.position += 1
	name := polymorphic_identifier(data, snapshot)
	children := [?]int{marker, name}
	return expression_node(data, .Polymorphic_Name, start, data.position, children[:])
}

@(private="package", require_results)
expression_polymorphic_operand :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	if kind != .Dollar && !(kind == .Kw_Typeid && frame.typeid_specialization) {return false}
	frame.constructor = .Polymorphic_Type if kind == .Dollar else .Typeid_Specialization
	frame.operator = expression_node(data, .Operator if kind == .Dollar else .Identifier_Expression, data.position, data.position + 1)
	data.position += 1
	if kind == .Dollar {frame.first = polymorphic_identifier(data, snapshot)}
	if expression_peek(data) == .Divide {
		frame.separator = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		frame.phase = .Polymorphic_Specialization
		type_push(data, frame.allow_newlines, stop_hash = frame.stop_hash)
	} else {
		frame.left = frame.operator
		if kind == .Dollar {
			children := [?]int{frame.operator, frame.first}
			frame.left = expression_node(data, .Polymorphic_Type, frame.start, data.position, children[:])
		}
		frame.phase = .Tail
		frame.postfix = true
	}
	return true
}

@(private="package")
procedure_where_value :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	frame.phase = .Procedure_Constraint
	data.returned = 0
	kind := expression_peek(data)
	if kind == .Undefined || kind == .EOF || kind == .Close_Paren || kind == .Close_Brace || kind == .Semicolon || kind == .Kw_Case {
		expression_message(data, "PAR076", "The 'where' clause needs a constraint expression.", "Write a condition after 'where' and after every separating comma.")
	} else {
		expression_push(data, 1, false, false, header_context = true, stop_in = true, constraint_operand = true, stop_hash = !frame.procedure.record_parameters)
	}
}

@(private="package")
procedure_where_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	p := &frame.procedure
	p.where_start = data.position
	p.where_operator = expression_node(data, .Operator, data.position, data.position + 1)
	data.position += 1
	procedure_where_value(data, frame)
}

@(private="package", require_results)
expression_polymorphic_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	#partial switch frame.phase {
	case .Polymorphic_Specialization:
		children := [?]int{frame.operator, frame.first, frame.separator, data.returned}
		frame.left = expression_node(data, frame.constructor, frame.start, data.position, children[:])
		frame.phase = .Tail
		frame.postfix = true
		return true
	case .Procedure_Constraint:
		p := &frame.procedure
		value := data.returned
		if value != 0 {
			if p.where_last == 0 {p.where_first = value} else {data.nodes[p.where_last - 1].next = value}
			p.where_last = value
		}
		if kind == .Comma {
			data.position += 1
			procedure_where_value(data, frame)
		} else {
			list := 0
			if p.where_first != 0 {list = expression_list_node(data, .Expression_List, p.where_start + 1, data.position, p.where_first)}
			children := [?]int{p.where_operator, list}
			p.where_clause = expression_node(data, .Where_Clause, p.where_start, data.position, children[:])
			frame.phase = .Aggregate_Header if p.record_parameters else .Procedure_After_Results
		}
		return true
	}
	return false
}
