package semantic

import "../diagnostic"
import "../source"
import "../syntax"

Retained_Foreign_Thread_Local :: enum {
	None,
	Default,
	Global_Dynamic,
	Local_Dynamic,
	Initial_Exec,
	Local_Exec,
}

@(require_results)
retained_check_foreign_variable_thread_local :: proc(input: Retained_Check_Input, symbol: Symbol_ID, report: ^Uncovered_Report) -> (model: Retained_Foreign_Thread_Local, valid: bool, failure: Error) {
	member, member_error := retained_foreign_registered_member(input, symbol, report)
	if member_error != .None {return .None, false, member_error}
	if member.kind != .Variable {return .None, false, .Invalid_Kind}
	if member.declaration.collected.value_index != 0 {return .None, false, .Invalid_Value}
	declaration, declaration_error := syntax.node(input.tree, input.node)
	if declaration_error != .None {return .None, false, .Invalid_Value}
	parent, parent_error := syntax.node(input.tree, declaration.parent)
	if parent_error != .None {return .None, false, .Invalid_Value}
	if parent.kind != .Attributed_Declaration {return .None, true, .None}
	list, list_error := syntax.first_child(input.tree, declaration.parent)
	if list_error != .None || list == 0 {return .None, false, .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	if list_node_error != .None || list_node.kind != .Attribute_List {return .None, false, .Invalid_Value}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .None, false, .Invalid_Value}
	has_initializer := false
	part, part_error := syntax.first_child(input.tree, input.node)
	if part_error != .None {return .None, false, .Invalid_Value}
	for part != 0 {
		part_node, part_node_error := syntax.node(input.tree, part)
		if part_node_error != .None {return .None, false, .Invalid_Value}
		if part_node.kind == .Expression_List {has_initializer = true}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return .None, false, .Invalid_Value}
	}
	sink := input.diagnostics
	saved: Retained_Diagnostic_Sink
	if sink != nil {saved = sink^}
	complete := false
	defer if !complete && failure != .Diagnostic_Limit && sink != nil {sink^ = saved}
	valid = true
	seen := false
	group, group_error := syntax.first_child(input.tree, list)
	if group_error != .None {return .None, false, .Invalid_Value}
	for group != 0 {
		group_node, group_node_error := syntax.node(input.tree, group)
		operator, operator_error := syntax.first_child(input.tree, group)
		if group_node_error != .None || group_node.kind != .Attribute_Group ||
		   operator_error != .None || operator == 0 {return .None, false, .Invalid_Value}
		contents, contents_error := syntax.next_sibling(input.tree, operator)
		if contents_error != .None || contents == 0 {return .None, false, .Invalid_Value}
		contents_node, contents_node_error := syntax.node(input.tree, contents)
		if contents_node_error != .None {return .None, false, .Invalid_Value}
		single := contents_node.kind == .Name
		entry := contents
		if !single {
			if contents_node.kind != .Attribute_Argument_List {return .None, false, .Invalid_Value}
			entry, contents_error = syntax.first_child(input.tree, contents)
			if contents_error != .None {return .None, false, .Invalid_Value}
		}
		for entry != 0 {
			entry_node, entry_error := syntax.node(input.tree, entry)
			if entry_error != .None {return .None, false, .Invalid_Value}
			name := entry
			if !single {
				if entry_node.kind != .Attribute_Entry {return .None, false, .Invalid_Value}
				name, entry_error = syntax.first_child(input.tree, entry)
				if entry_error != .None || name == 0 {return .None, false, .Invalid_Value}
			}
			name_node, name_error := syntax.node(input.tree, name)
			if name_error != .None || name_node.kind != .Name || name_node.span.end < name_node.span.start ||
			   name_node.span.end > u64(len(view.text)) {return .None, false, .Invalid_Value}
			if view.text[int(name_node.span.start):int(name_node.span.end)] == "thread_local" {
				if seen {
					if sink == nil {return .None, false, retained_uncovered_node(input, report)}
					if error := retained_attribute_diagnostic(input, entry_node.span, "thread_local", true, false); error != .None {
						return .None, false, error
					}
					valid = false
				} else {
					seen = true
					value := syntax.Node_ID(0)
					if !single {
						value_operator, value_operator_error := syntax.next_sibling(input.tree, name)
						if value_operator_error != .None {return .None, false, .Invalid_Value}
						if value_operator != 0 {
							operator_node, operator_node_error := syntax.node(input.tree, value_operator)
							value, value_operator_error = syntax.next_sibling(input.tree, value_operator)
							if operator_node_error != .None || operator_node.kind != .Operator || value_operator_error != .None || value == 0 {
								return .None, false, .Invalid_Value
							}
							next, next_error := syntax.next_sibling(input.tree, value)
							if next_error != .None || next != 0 {return .None, false, .Invalid_Value}
						}
					}
					is_string := false
					written := ""
					if value != 0 {
						region, region_error := syntax.node(input.tree, value)
						expression, expression_error := syntax.first_child(input.tree, value)
						if region_error != .None || region.kind != .Value_Region || expression_error != .None || expression == 0 {
							return .None, false, .Invalid_Value
						}
						next, next_error := syntax.next_sibling(input.tree, expression)
						if next_error != .None || next != 0 {return .None, false, .Invalid_Value}
						nested := input
						nested.node, nested.expected_type = expression, 0
						before := 0
						if sink != nil {before = sink.message_count}
						operand, check_error := check_retained_expression(nested, report)
						if check_error != .None {return .None, false, check_error}
						if sink != nil && sink.message_count != before {return .None, false, retained_uncovered_node(nested, report)}
						data := (^Retained_Checker_Data)(input.checker)
						if operand.mode != .Constant || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
							return .None, false, retained_uncovered_node(nested, report)
						}
						exact := data.values[int(operand.exact) - 1].value
						is_string = exact.kind == .String
						if is_string {written = exact.string_value}
					}
					message := ""
					if has_initializer {
						message = "A thread local variable declaration cannot have initialization values"
					} else if value != 0 && !is_string {
						message = "Expected either no value or a string for 'thread_local'"
					} else if value == 0 || written == "default" {
						model = .Default
					} else {
						switch written {
						case "globaldynamic": model = .Global_Dynamic
						case "localdynamic": model = .Local_Dynamic
						case "initialexec": model = .Initial_Exec
						case "localexec": model = .Local_Exec
						case:
							if sink == nil {return .None, false, retained_uncovered_node(input, report)}
							prefix, suffix := "Invalid thread local model '", "'. Valid models:"
							if len(written) > max(int) - len(prefix) - len(suffix) {return .None, false, .Too_Large}
							buffer := make([]u8, len(prefix) + len(written) + len(suffix), input.scratch)
							if buffer == nil {return .None, false, .Allocation_Failed}
							at := copy(buffer, prefix)
							at += copy(buffer[at:], written)
							at += copy(buffer[at:], suffix)
							notes := [?]string{"\tdefault", "\tglobaldynamic", "\tlocaldynamic", "\tinitialexec", "\tlocalexec"}
							error := retained_record_diagnostic(sink, diagnostic.Message{
								code = "SEM070", severity = .Error, primary = entry_node.span,
								message = string(buffer[:at]), notes = notes[:],
							})
							delete(buffer, input.scratch)
							if error != .None {return .None, false, error}
							valid = false
						}
					}
					if message != "" {
						if sink == nil {return .None, false, retained_uncovered_node(input, report)}
						if error := retained_record_diagnostic(sink, diagnostic.Message{
							code = "SEM070", severity = .Error, primary = entry_node.span, message = message,
						}); error != .None {return .None, false, error}
						valid = false
					}
				}
			}
			if single {break}
			entry, entry_error = syntax.next_sibling(input.tree, entry)
			if entry_error != .None {return .None, false, .Invalid_Value}
		}
		group, group_error = syntax.next_sibling(input.tree, group)
		if group_error != .None {return .None, false, .Invalid_Value}
	}
	complete = true
	return model, valid, .None
}
