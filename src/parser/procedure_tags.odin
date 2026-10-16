package parser

import "../source"

@(private="package")
Procedure_Tag_Kind :: enum {
	Unknown, Optional_Ok, Optional_Allocator_Error, Require_Results,
	Bounds_Check, No_Bounds_Check, Type_Assert, No_Type_Assert,
}

@(private="package")
Procedure_Tag_Frame :: struct {
	first, last, list, start, end: int,
	seen: bit_set[Procedure_Tag_Kind],
	body_required: bool,
}

@(private="package", require_results)
procedure_tag_kind :: proc "contextless" (name: string) -> Procedure_Tag_Kind {
	#partial switch checking_kind(name) {
	case .Bounds_Check: return .Bounds_Check
	case .No_Bounds_Check: return .No_Bounds_Check
	case .Type_Assert: return .Type_Assert
	case .No_Type_Assert: return .No_Type_Assert
	}
	switch name {
	case "optional_ok": return .Optional_Ok
	case "optional_allocator_error": return .Optional_Allocator_Error
	case "require_results": return .Require_Results
	}
	return .Unknown
}

@(private="package")
procedure_tag_start :: proc(data: ^Expression_Data, frame: ^Expression_Frame, snapshot: source.Snapshot) {
	t := &frame.procedure.tags
	start := data.position
	if t.first == 0 {t.start = start}
	hash := expression_node(data, .Operator, data.position, data.position + 1)
	data.position += 1
	name := 0
	if expression_peek(data) == .Identifier {
		view, _ := source.view(snapshot)
		span := data.tokens[data.position].span
		kind := procedure_tag_kind(view.text[int(span.start):int(span.end)])
		name = expression_node(data, .Name, data.position, data.position + 1)
		data.position += 1
		if kind == .Unknown {
			expression_message(data, "PAR094", "This procedure suffix tag is not recognized.", "Use a procedure suffix tag defined by the language grammar.", start)
		} else {
			if kind in t.seen {
				expression_message(data, "PAR095", "This procedure tag has already been specified.", "Remove the repeated tag.", start)
			}
			t.seen += {kind}
			if kind == .Require_Results {
				expression_message(data, "PAR097", "The '#require_results' spelling is not a procedure suffix tag.", "Write '@(require_results)' on the declaration.", start)
			} else {t.body_required = true}
		}
	} else {
		expression_message(data, "PAR093", "A procedure suffix tag needs an identifier after '#'.", "Write the procedure tag name after '#'.")
	}
	children := [?]int{hash, name}
	tag := expression_node(data, .Procedure_Tag, start, data.position, children[:])
	if t.first == 0 {t.first = tag} else {data.nodes[t.last - 1].next = tag}
	t.last = tag
	t.end = data.position
}

@(private="package")
procedure_tags_complete :: proc(data: ^Expression_Data, frame: ^Expression_Frame) {
	t := &frame.procedure.tags
	if t.first == 0 {return}
	t.list = expression_list_node(data, .Procedure_Tag_List, t.start, t.end, t.first)
	if .Bounds_Check in t.seen && .No_Bounds_Check in t.seen {
		expression_message(data, "PAR096", "A procedure cannot use both '#bounds_check' and '#no_bounds_check'.", "Choose one bounds-checking policy.")
	}
	if .Type_Assert in t.seen && .No_Type_Assert in t.seen {
		expression_message(data, "PAR096", "A procedure cannot use both '#type_assert' and '#no_type_assert'.", "Choose one type-assertion checking policy.")
	}
}
