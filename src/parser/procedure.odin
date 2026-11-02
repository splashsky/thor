package parser

import "../lexer"
import "../source"

@(private="package")
Procedure_Frame :: struct {
	operator, convention, parameters, arrow, results: int,
	list_start, first, last, item_start, name_count: int,
	prefix, names, colon, variadic, type_node, equal: int,
	prefix_kinds: bit_set[Parameter_Prefix_Kind],
	where_clause, where_operator, where_start, where_first, where_last: int,
	result_list, named, seen_variadic: bool,
	asm_template: bool,
	polymorphic_names: bool,
	record_parameters, record_names_seen, record_dollar_names: bool,
	tags: Procedure_Tag_Frame,
}

@(private="package", require_results)
procedure_prefix_end :: proc "contextless" (data: ^Expression_Data, start: int) -> int {
	i := start
	for i < data.end {
		if data.tokens[i].kind == .Kw_Using {i += 1} else if data.tokens[i].kind == .Hash && i + 1 < data.end {i += 2} else {break}
		for i < data.end && data.tokens[i].synthetic {i += 1}
	}
	return i
}

@(private="package", require_results)
procedure_named_list :: proc "contextless" (data: ^Expression_Data, parameter_prefixes := false) -> bool {
	i := procedure_prefix_end(data, data.position) if parameter_prefixes else data.position
	if !parameter_prefixes && i < data.end && data.tokens[i].kind == .Kw_Using {i += 1}
	for i < data.end {
		if data.tokens[i].kind == .Dollar {i += 1}
		if i == data.end || data.tokens[i].kind != .Identifier {return false}
		i += 1
		if i == data.end {return false}
		if data.tokens[i].kind == .Colon {return true}
		if data.tokens[i].kind != .Comma {return false}
		i += 1
		if parameter_prefixes {
			i = procedure_prefix_end(data, i)
		}
		if i < data.end && data.tokens[i].kind == .Colon {return true}
	}
	return false
}

@(private="package")
procedure_list_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, results: bool) {
	p := &frame.procedure
	p.list_start = data.position
	p.first, p.last = 0, 0
	p.result_list, p.seen_variadic = results, false
	data.position += 1
	p.named = procedure_named_list(data, true)
	frame.phase = .Procedure_Next
}

@(private="package", require_results)
expression_procedure_operand :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind) -> bool {
	if kind != .Kw_Proc {return false}
	p := &frame.procedure
	p.operator = expression_node(data, .Operator, data.position, data.position + 1)
	data.position += 1
	#partial switch expression_peek(data) {
	case .Open_Brace:
		if frame.type_context {
			data.handoff = true
			return true
		}
		p.list_start = data.position
		p.first, p.last = 0, 0
		data.position += 1
		frame.phase = .Procedure_Group_Next
		return true
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String:
		p.convention = expression_node(data, .Calling_Convention, data.position, data.position + 1)
		data.position += 1
	}
	if expression_peek(data) == .Open_Paren {
		procedure_list_start(data, frame, false)
	} else {
		expression_message(data, "PAR036", "The procedure signature needs a parameter list.", "Write parameters in parentheses, or use '()' for no parameters.")
		frame.phase = .Procedure_After_Results
	}
	return true
}

@(private="package")
procedure_list_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	p := &frame.procedure
	procedure_unnamed_prefixes(data, frame)
	if expression_peek(data) == .Close_Paren {
		data.position += 1
	} else {
		expression_message(data, "PAR037", "The declaration list needs a closing ')'.", "Close the parameter or result list with ')'.")
		if data.position < data.end && expression_peek(data) != .Kw_Case {data.position += 1}
	}
	list := expression_list_node(data, .Result_List if p.result_list else .Parameter_List, p.list_start, data.position, p.first)
	if p.record_parameters {
		p.parameters = list
		if p.first == 0 || !p.named {
			expression_message(data, "PAR078", "A record parameter list needs at least one named parameter.", "Write a named parameter, or omit the parentheses.", p.list_start)
		}
		frame.phase = .Aggregate_Header
	} else if p.result_list {
		p.results = list
		frame.phase = .Procedure_After_Results
	} else {
		p.parameters = list
		frame.phase = .Procedure_After_Parameters
	}
}

@(private="package")
procedure_parameter_append :: proc(data: ^Expression_Data, frame: ^Expression_Frame, value: int) {
	p := &frame.procedure
	if data.position == p.item_start && data.position < data.end && expression_peek(data) != .Open_Brace {data.position += 1}
	if p.name_count > 1 && value != 0 {
		expression_message(data, "PAR039", "A default value must belong to a single parameter or result.", "Give each name its own declaration and default value.", p.item_start)
	}
	if p.variadic != 0 {
		if p.record_parameters {
			expression_message(data, "PAR079", "A record parameter cannot be variadic.", "Declare each record parameter separately.", p.item_start)
		} else if p.name_count > 1 || p.seen_variadic || p.result_list {
			expression_message(data, "PAR040", "This variadic declaration is not valid in the signature.", "Use one variadic parameter with one name, and no variadic results.", p.item_start)
		}
		p.seen_variadic = true
	} else if p.seen_variadic && value == 0 {
		expression_message(data, "PAR040", "A parameter after a variadic parameter needs a default value.", "Move the parameter before the variadic parameter, or give it a default value.", p.item_start)
	}
	tag := 0
	#partial switch expression_peek(data) {
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String:
		expression_message(data, "PAR041", "A parameter or result cannot have a field tag.", "Use field tags on structure fields.")
		tag = expression_node(data, .Literal_Expression, data.position, data.position + 1)
		data.position += 1
	}
	children := [?]int{p.prefix, p.names, p.colon, p.type_node, p.equal, value, tag}
	item := expression_node(data, .Parameter_Declaration, p.item_start, data.position, children[:])
	if p.last == 0 {p.first = item} else {data.nodes[p.last - 1].next = item}
	p.last = item
	kind := expression_peek(data)
	if kind == .Comma {
		data.position += 1
		frame.phase = .Procedure_Next
	} else if kind == .Close_Paren || kind == .EOF || kind == .Close_Bracket || kind == .Close_Brace || kind == .Arrow || kind == .Open_Brace || kind == .Kw_Case {
		procedure_list_complete(data, frame)
	} else if kind == .Semicolon {
		point := data.position
		data.position += 1
		if !data.tokens[point].synthetic || expression_peek(data) != .Close_Paren {
			message := "Syntax Error: Expected a comma, got a newline" if data.tokens[point].synthetic else "Syntax Error: Expected a comma, got a ;"
			expression_message(data, "PAR038", message, "Add a comma after the preceding parameter or result.", point)
			data.messages[data.result.diagnostic_count - 1].primary.end = data.messages[data.result.diagnostic_count - 1].primary.start
		}
		frame.phase = .Procedure_Next
	} else if kind == .Colon || kind == .Hash || kind == .Dollar || kind == .At || kind == .Kw_Where {
		data.handoff = true
	} else {
		expression_message(data, "PAR038", "The signature list needs a comma between declarations.", "Separate parameter or result declarations with a comma.")
		frame.phase = .Procedure_Next
	}
}

@(private="package")
procedure_parameter_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, snapshot: source.Snapshot) {
	p := &frame.procedure
	p.item_start = data.position
	p.prefix, p.names, p.colon, p.variadic, p.type_node, p.equal, p.name_count = 0, 0, 0, 0, 0, 0, 0
	p.polymorphic_names = false
	p.prefix, p.prefix_kinds = procedure_prefixes(data, snapshot, p.result_list, p.record_parameters)
	if data.handoff {return}
	if p.named {
		start := data.position
		first, last := 0, 0
		for expression_peek(data) == .Identifier || expression_peek(data) == .Dollar || expression_peek(data) == .Hash || expression_peek(data) == .Kw_Using {
			prefix_start := data.position
			prefix := 0
			if expression_peek(data) == .Hash || expression_peek(data) == .Kw_Using {
				prefix, _ = procedure_prefixes(data, snapshot, p.result_list, p.record_parameters, check_permission = false)
				if data.handoff {return}
				if p.first != 0 {
					expression_message(data, "PAR104", "A prefix on a shared name must precede this declaration's first name.", "Move the prefix before the first name, or write a separate declaration.", prefix_start)
				}
			}
			if expression_peek(data) != .Identifier && expression_peek(data) != .Dollar {
				expression_message(data, "PAR103", "A prefix in this name list needs a name after it.", "Write the parameter or result name after the prefix.")
				children := [?]int{prefix}
				entry := expression_node(data, .Prefixed_Name, prefix_start, data.position, children[:])
				if last == 0 {first = entry} else {data.nodes[last - 1].next = entry}
				last = entry
				break
			}
			polymorphic := expression_peek(data) == .Dollar
			name := polymorphic_name(data, snapshot) if polymorphic else expression_node(data, .Name, data.position, data.position + 1)
			if !polymorphic {data.position += 1}
			if p.record_parameters {
				if p.record_names_seen && p.record_dollar_names != polymorphic {
					expression_message(data, "PAR079", "Record parameters cannot mix names with and without '$'.", "Use the same kind of name throughout the record parameter list.", int(data.nodes[name - 1].node.tokens.start))
				}
				if !p.record_names_seen {p.record_dollar_names = polymorphic}
				p.record_names_seen = true
			}
			if !p.record_parameters && p.name_count > 0 && p.polymorphic_names != polymorphic {
				expression_message(data, "PAR075", "A name list cannot mix parameters with and without '$'.", "Use the same kind of name throughout this declaration.", int(data.nodes[name - 1].node.tokens.start))
			}
			if polymorphic && p.result_list {
				expression_message(data, "PAR075", "A result name cannot start with '$'.", "Write a plain result name before ':'.", int(data.nodes[name - 1].node.tokens.start))
			}
			p.polymorphic_names = p.polymorphic_names || polymorphic
			if prefix != 0 {
				children := [?]int{prefix, name}
				name = expression_node(data, .Prefixed_Name, prefix_start, data.position, children[:])
			}
			if last == 0 {first = name} else {data.nodes[last - 1].next = name}
			last = name
			p.name_count += 1
			if expression_peek(data) != .Comma {break}
			data.position += 1
		}
		if first == 0 {data.handoff = true; return}
		if data.tokens[data.position - 1].kind == .Comma {
			expression_message(data, "PAR033", "A field name list cannot end with a comma before ':'.", "Remove the comma before ':'.", data.position - 1)
		}
		p.names = expression_list_node(data, .Name_List, start, data.position, first)
		if .Using in p.prefix_kinds && p.name_count > 1 {
			expression_message(data, "PAR035", "A 'using' field must have a single name.", "Write a separate declaration for each embedded value.", start)
		}
		if expression_peek(data) == .Colon {
			p.colon = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
		} else {
			expression_message(data, "PAR038", "Named parameters and results need ':' before their type or default value.", "Write 'name: type' or 'name := value'.")
		}
	}
	if expression_peek(data) == .Range {
		p.variadic = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
	}
	frame.phase = .Procedure_Parameter_Type
	data.returned = 0
	if !p.named || expression_peek(data) != .Assign {type_push(data, false, !p.result_list)}
}

@(private="package")
procedure_signature_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	p := &frame.procedure
	procedure_tags_complete(data, frame)
	if p.asm_template {
		asm_signature_complete(data, frame)
		return
	}
	children := [?]int{p.operator, p.convention, p.parameters, p.arrow, p.results, p.where_clause, p.tags.list}
	frame.left = expression_node(data, .Procedure_Type, frame.start, data.position, children[:])
	if !frame.type_context {
		if data.position + 1 < data.end && data.tokens[data.position].synthetic && (data.tokens[data.position + 1].kind == .Open_Brace || data.tokens[data.position + 1].kind == .Undefined) {
			data.position += 1
		}
		body := 0
		if p.where_clause != 0 && expression_peek(data) != .Open_Brace {
			expression_message(data, "PAR077", "A procedure with 'where' constraints needs a defined body in braces.", "Write a body in braces after the constraints.", int(data.nodes[p.where_operator - 1].node.tokens.start))
		}
		if expression_peek(data) == .Undefined {
			body = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
		} else if expression_peek(data) == .Open_Brace {
			if data.entry == .File {
				frame.phase = .Procedure_Body
				statement_push(data)
				return
			}
			start := data.position
			depth := 0
			for data.position < data.end {
				kind := data.tokens[data.position].kind
				if kind == .Open_Brace {depth += 1}
				if kind == .Close_Brace {depth -= 1}
				data.position += 1
				if depth == 0 {break}
			}
			if depth != 0 {
				expression_message(data, "PAR043", "The procedure body needs a closing '}'.", "Close the body with '}'.")
			}
			body = expression_node(data, .Region, start, data.position)
			data.result.region_count += 1
		}
		if body != 0 {
			parts := [?]int{frame.left, body}
			frame.left = expression_node(data, .Procedure_Expression, frame.start, data.position, parts[:])
		} else if p.tags.body_required {
			expression_message(data, "PAR098", "A procedure type cannot have suffix tags.", "Put these tags on a procedure definition with a body or a permitted '---' marker.", int(data.nodes[p.operator - 1].node.tokens.start))
		}
	} else {
		if p.where_clause != 0 {
			expression_message(data, "PAR077", "A procedure type cannot have 'where' constraints.", "Put the constraints on a procedure definition with a body.", int(data.nodes[p.where_operator - 1].node.tokens.start))
		}
		if p.tags.body_required {
			expression_message(data, "PAR098", "A procedure type cannot have suffix tags.", "Put these tags on a procedure definition with a body or a permitted '---' marker.", int(data.nodes[p.operator - 1].node.tokens.start))
		}
	}
	frame.phase = .Tail
	frame.postfix = true
}

@(private="package", require_results)
expression_procedure_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	p := &frame.procedure
	#partial switch frame.phase {
	case .Procedure_Group_Next, .Procedure_Group_Entry:
		return expression_procedure_group_phase(data, frame, kind)
	case .Procedure_Body:
		if data.returned == 0 {data.handoff = true; return true}
		start := int(data.nodes[data.returned - 1].node.tokens.start)
		children := [?]int{data.returned}
		body := expression_node(data, .Region, start, data.position, children[:])
		parts := [?]int{frame.left, body}
		frame.left = expression_node(data, .Procedure_Expression, frame.start, data.position, parts[:])
		frame.phase = .Tail
		frame.postfix = true
		return true
	case .Procedure_Next:
		if kind == .Close_Paren || kind == .EOF || kind == .Close_Bracket || kind == .Close_Brace || kind == .Arrow || kind == .Kw_Case {
			procedure_list_complete(data, frame)
		} else if kind == .Comma || kind == .Semicolon || kind == .Colon || kind == .Kw_Else {
			expression_message(data, "PAR025", "A parameter or result declaration is needed here.", "Write a type or named declaration between separators.")
			data.position += 1
		} else {
			procedure_parameter_start(data, frame, snapshot)
		}
		return true
	case .Procedure_Parameter_Type:
		p.type_node = data.returned
		if !p.record_parameters && p.type_node != 0 && data.nodes[p.type_node - 1].node.kind == .Typeid_Specialization && !p.polymorphic_names {
			expression_message(data, "PAR075", "A specialized 'typeid' parameter needs a '$' name.", "Add '$' to the parameter name.", int(data.nodes[p.type_node - 1].node.tokens.start))
		}
		if p.variadic != 0 {
			children := [?]int{p.variadic, p.type_node}
			start := int(data.nodes[p.variadic - 1].node.tokens.start)
			p.type_node = expression_node(data, .Variadic_Type, start, data.position, children[:])
		}
		if kind == .Assign {
			if !p.named {
				expression_message(data, "PAR042", "A default value needs a named parameter or result.", "Write 'name: type = value' or 'name := value'.")
			}
			p.equal = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			frame.phase = .Procedure_Default
			expression_push(data, 1, false, false)
		} else {
			procedure_parameter_append(data, frame, 0)
		}
		return true
	case .Procedure_Default:
		procedure_parameter_append(data, frame, data.returned)
		return true
	case .Procedure_After_Parameters:
		if kind == .Arrow {
			p.arrow = expression_node(data, .Operator, data.position, data.position + 1)
			data.position += 1
			next := expression_peek(data)
			if next == .Open_Paren {
				procedure_list_start(data, frame, true)
			} else if next == .Not {
				marker := expression_node(data, .Operator, data.position, data.position + 1)
				data.position += 1
				children := [?]int{marker}
				p.results = expression_node(data, .Result_List, data.position - 1, data.position, children[:])
				frame.phase = .Procedure_After_Results
			} else {
				p.item_start = data.position
				frame.phase = .Procedure_Single_Result
				type_push(data, false, stop_hash = true)
			}
		} else {
			frame.phase = .Procedure_After_Results
		}
		return true
	case .Procedure_Single_Result:
		if p.item_start < data.position {
			children := [?]int{data.returned}
			item := expression_node(data, .Parameter_Declaration, p.item_start, data.position, children[:])
			p.results = expression_list_node(data, .Result_List, p.item_start, data.position, item)
		}
		frame.phase = .Procedure_After_Results
		return true
	case .Procedure_After_Results:
		if p.where_clause == 0 && frame.allow_newlines {
			for data.position < data.end && data.tokens[data.position].synthetic {data.position += 1}
		}
		if expression_peek(data) == .Semicolon && data.tokens[data.position].synthetic && data.position + 1 < data.end && data.tokens[data.position + 1].kind == .Kw_Where && p.tags.first == 0 {data.position += 1}
		if expression_peek(data) == .Kw_Where && p.where_clause == 0 && p.tags.first == 0 {
			procedure_where_start(data, frame)
		} else if expression_peek(data) == .Hash {
			procedure_tag_start(data, frame, snapshot)
		} else if expression_peek(data) == .Kw_Do {
			data.handoff = true
		} else {
			procedure_signature_complete(data, frame)
		}
		return true
	}
	return false
}
