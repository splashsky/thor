package parser

import "../source"

@(private="package")
Parameter_Prefix_Kind :: enum {
	Unknown, Type_Directive, Using, No_Alias, No_Capture, C_Vararg,
	Const, Any_Int, Subtype, By_Ptr, No_Broadcast,
}

@(private="package", require_results)
parameter_prefix_kind :: proc "contextless" (name: string) -> Parameter_Prefix_Kind {
	if type_directive_kind(name) != .Unknown {return .Type_Directive}
	switch name {
	case "no_alias": return .No_Alias
	case "no_capture": return .No_Capture
	case "c_vararg": return .C_Vararg
	case "const": return .Const
	case "any_int": return .Any_Int
	case "subtype": return .Subtype
	case "by_ptr": return .By_Ptr
	case "no_broadcast": return .No_Broadcast
	}
	return .Unknown
}

@(private="package", require_results)
procedure_prefixes :: proc(data: ^Expression_Data, snapshot: source.Snapshot, result_list, record_parameters: bool, check_permission := true) -> (int, bit_set[Parameter_Prefix_Kind]) {
	kinds: bit_set[Parameter_Prefix_Kind]
	start := data.position
	first, last := 0, 0
	repeated: bit_set[Parameter_Prefix_Kind]
	for expression_peek(data) == .Hash || expression_peek(data) == .Kw_Using {
		point := data.position
		is_using := expression_peek(data) == .Kw_Using
		kind := Parameter_Prefix_Kind.Using if is_using else .Unknown
		if !is_using && data.position + 1 < data.end && data.tokens[data.position + 1].kind == .Identifier {
			view, _ := source.view(snapshot)
			span := data.tokens[data.position + 1].span
			kind = parameter_prefix_kind(view.text[int(span.start):int(span.end)])
			if kind == .Type_Directive {
				if !check_permission {data.handoff = true; return 0, {}}
				break
			}
		}
		operator := expression_node(data, .Operator, point, point + 1)
		data.position += 1
		name := 0
		if !is_using {
			if expression_peek(data) == .Identifier {
				name = expression_node(data, .Name, data.position, data.position + 1)
				data.position += 1
				if kind == .Unknown {
					expression_message(data, "PAR100", "This parameter prefix is not recognized.", "Use a parameter prefix defined by the language grammar.", point)
				}
			} else {
				expression_message(data, "PAR099", "A parameter prefix needs an identifier after '#'.", "Write the prefix name after '#'.", point)
			}
		}
		if kind != .Unknown {
			seen := kind in kinds
			if seen && kind not_in repeated {
				expression_message(data, "PAR102", "This declaration repeats a parameter prefix.", "Remove the repeated prefix.", point)
				repeated += {kind}
			}
			kinds += {kind}
			if check_permission && !seen && is_using && record_parameters {
				expression_message(data, "PAR079", "A record parameter cannot use 'using'.", "Write the parameter name and type without 'using'.", point)
			} else if check_permission && !seen && is_using && result_list {
				expression_message(data, "PAR044", "A result declaration cannot use 'using'.", "Write the result name and type without 'using'.", point)
			} else if check_permission && !seen && !is_using && (result_list || record_parameters || kind == .Subtype) {
				expression_message(data, "PAR101", "This prefix is not allowed in this declaration list.", "Remove the prefix from this declaration.", point)
			}
		}
		children := [?]int{operator, name}
		entry := expression_node(data, .Parameter_Prefix, point, data.position, children[:])
		if first == 0 {first = entry} else {data.nodes[last - 1].next = entry}
		last = entry
		for data.position < data.end && data.tokens[data.position].synthetic {data.position += 1}
	}
	if first == 0 {return 0, kinds}
	return expression_list_node(data, .Parameter_Prefix_List, start, data.position, first), kinds
}

@(private="package")
procedure_unnamed_prefixes :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	p := &frame.procedure
	if p.named || p.first == p.last {return}
	for item := p.first; item != 0; item = data.nodes[item - 1].next {
		prefix := data.nodes[item - 1].first
		if prefix == 0 || data.nodes[prefix - 1].node.kind != .Parameter_Prefix_List {continue}
		for entry := data.nodes[prefix - 1].first; entry != 0; entry = data.nodes[entry - 1].next {
			operator := data.nodes[entry - 1].first
			point := int(data.nodes[operator - 1].node.tokens.start)
			if data.tokens[point].kind == .Kw_Using {
				expression_message(data, "PAR035", "An unnamed 'using' parameter must be the only parameter in its list.", "Give each parameter its own name and type declaration.", point)
				break
			}
		}
	}
}
