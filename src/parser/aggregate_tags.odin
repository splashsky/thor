package parser

import "../source"
import "../lexer"

@(private="package")
Aggregate_Tag_Kind :: enum {
	Unknown, Packed, All_Or_None, Raw_Union, Simple,
	Align, Min_Field_Align, Max_Field_Align, No_Nil, Shared_Nil, Maybe,
}

@(private="package")
Aggregate_Tag_Frame :: struct {
	first, last, list, start, end, item_start, hash, name: int,
	current: Aggregate_Tag_Kind,
	seen: bit_set[Aggregate_Tag_Kind],
	checked, duplicate, deprecated: bool,
}

@(private="package", require_results)
aggregate_tag_kind :: proc "contextless" (name: string) -> (Aggregate_Tag_Kind, bool) {
	switch name {
	case "packed": return .Packed, false
	case "all_or_none": return .All_Or_None, false
	case "raw_union": return .Raw_Union, false
	case "simple": return .Simple, false
	case "align": return .Align, false
	case "min_field_align": return .Min_Field_Align, false
	case "field_align": return .Min_Field_Align, true
	case "max_field_align": return .Max_Field_Align, false
	case "no_nil": return .No_Nil, false
	case "shared_nil": return .Shared_Nil, false
	case "maybe": return .Maybe, false
	}
	return .Unknown, false
}

@(private="package")
aggregate_tags_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	t := &frame.tags
	if t.checked || t.first == 0 {return}
	t.checked = true
	t.list = expression_list_node(data, .Aggregate_Tag_List, t.start, t.end, t.first)
	if .Raw_Union in t.seen && .All_Or_None in t.seen {
		expression_message(data, "PAR089", "A structure cannot use both '#raw_union' and '#all_or_none'.", "Choose one of these tags.", int(data.nodes[frame.operator - 1].node.tokens.start))
	}
	if .No_Nil in t.seen && .Shared_Nil in t.seen {
		expression_message(data, "PAR089", "A union cannot use both '#no_nil' and '#shared_nil'.", "Choose one nil policy for the union.")
	}
}

@(private="package")
aggregate_tag_append :: proc(data: ^Expression_Data, frame: ^Expression_Frame, value: int) {
	t := &frame.tags
	children := [?]int{t.hash, t.name, value}
	tag := expression_node(data, .Aggregate_Tag, t.item_start, data.position, children[:])
	if t.first == 0 {t.first = tag} else {data.nodes[t.last - 1].next = tag}
	t.last = tag
	t.end = data.position
	frame.phase = .Aggregate_Header
}

@(private="package", require_results)
expression_aggregate_tag_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	t := &frame.tags
	#partial switch frame.phase {
	case .Aggregate_Tag_Start:
		t.item_start = data.position
		if t.first == 0 {t.start = data.position}
		t.hash = expression_node(data, .Operator, data.position, data.position + 1)
		data.position += 1
		t.name, t.current, t.duplicate = 0, .Unknown, false
		t.deprecated = false
		if expression_peek(data) == .Identifier {
			view, _ := source.view(snapshot)
			span := data.tokens[data.position].span
			t.current, t.deprecated = aggregate_tag_kind(view.text[int(span.start):int(span.end)])
			t.name = expression_node(data, .Name, data.position, data.position + 1)
			data.position += 1
		} else {
			expression_message(data, "PAR086", "A header tag needs an identifier after '#'.", "Write the tag name after '#'.")
		}
		allowed := t.current == .Align || (frame.constructor == .Struct_Type && (t.current == .Packed || t.current == .All_Or_None || t.current == .Raw_Union || t.current == .Simple || t.current == .Min_Field_Align || t.current == .Max_Field_Align)) || (frame.constructor == .Union_Type && (t.current == .No_Nil || t.current == .Shared_Nil || t.current == .Maybe))
		at := t.item_start + 1
		if !allowed && t.name != 0 {
			expression_message(data, "PAR087", "This tag is not valid for this aggregate type.", "Use a tag defined for this structure or union header.", at)
		} else if allowed {
			t.duplicate = t.current in t.seen
			if t.duplicate {
				help := "Remove the repeated tag."
				if t.current == .Min_Field_Align {help = "Keep one minimum-alignment tag; '#field_align' and '#min_field_align' name the same setting."}
				expression_message(data, "PAR088", "This header tag has already been specified.", help, at)
			}
			t.seen += {t.current}
			if t.current == .Maybe {
				expression_message(data, "PAR092", "The '#maybe' tag is not valid for a union.", "Remove '#maybe' from the union header.", at)
			}
		}
		if allowed && t.deprecated && !t.duplicate {
			expression_message(data, "PAR091", "Syntax Warning: #field_align has been deprecated in favour of #min_field_align", "Use '#min_field_align' with a parenthesized expression.", at, severity = .Warning)
			data.messages[data.result.diagnostic_count - 1].primary.end = data.tokens[at].span.start
		}
		if allowed && (t.current == .Align || t.current == .Min_Field_Align || t.current == .Max_Field_Align) {
			frame.phase = .Aggregate_Tag_Value
			data.returned = 0
			if !frame.type_context || expression_peek(data) != .Open_Brace {
				expression_push(data, 1, false, false, header_context = true, stop_in = true, stop_hash = true)
			}
		} else {
			aggregate_tag_append(data, frame, 0)
		}
		return true
	case .Aggregate_Tag_Value:
		if data.returned != 0 && data.nodes[data.returned - 1].node.kind != .Parenthesized_Expression && !t.duplicate && !t.deprecated {
			expression_message(data, "PAR090", "This header tag needs parentheses around its expression.", "Wrap the expression after the tag in parentheses.", t.item_start + 1, severity = .Warning)
		}
		aggregate_tag_append(data, frame, data.returned)
		return true
	}
	return false
}
