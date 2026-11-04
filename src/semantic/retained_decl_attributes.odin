package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package", require_results)
retained_attribute_diagnostic :: proc(input: Retained_Check_Input, span: source.Span, name: string, duplicate, forbidden: bool) -> Error {
	if input.diagnostics == nil {return .Uncovered_Construct}
	prefix, suffix := "Unknown attribute element name '", "'"
	if duplicate {
		prefix = "Previous declaration of '"
	} else if forbidden {
		prefix, suffix = "@(", ") is not supported for compile time constant value declarations"
	}
	note_prefix := "\tDid you forget to use the build flag '-ignore-unknown-attributes' or '-custom-attribute:"
	note_suffix := "'?"
	if len(name) > max(int) - len(prefix) - len(suffix) {return .Too_Large}
	message_size := len(prefix) + len(name) + len(suffix)
	note_size := 0
	if !duplicate && !forbidden {
		if len(name) > max(int) - len(note_prefix) - len(note_suffix) {return .Too_Large}
		note_size = len(note_prefix) + len(name) + len(note_suffix)
	}
	if note_size > max(int) - message_size {return .Too_Large}
	buffer := make([]u8, message_size + note_size, input.scratch)
	if buffer == nil {return .Allocation_Failed}
	defer delete(buffer, input.scratch)
	at := copy(buffer, prefix)
	at += copy(buffer[at:], name)
	at += copy(buffer[at:], suffix)
	finding := diagnostic.Message{code = "SEM039", severity = .Error, primary = span, message = string(buffer[:at])}
	notes: [1]string
	if note_size != 0 {
		start := at
		at += copy(buffer[at:], note_prefix)
		at += copy(buffer[at:], name)
		at += copy(buffer[at:], note_suffix)
		notes[0] = string(buffer[start:at])
		finding.notes = notes[:]
	}
	return retained_record_diagnostic(input.diagnostics, finding)
}

@(private="package", require_results)
retained_constant_tag_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, span: source.Span) -> (bool, Error) {
	if input.diagnostics == nil {return false, retained_uncovered_node(input, report)}
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM040", severity = .Error, primary = span,
		message = "Expected a string value for 'tag'",
	})
	return false, error
}

@(private="package", require_results)
retained_constant_tag :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, name: syntax.Node_ID, span: source.Span, single: bool) -> (bool, Error) {
	value := syntax.Node_ID(0)
	if !single {
		operator, operator_error := syntax.next_sibling(input.tree, name)
		if operator_error != .None {return false, .Invalid_Value}
		if operator != 0 {
			operator_node, node_error := syntax.node(input.tree, operator)
			value, operator_error = syntax.next_sibling(input.tree, operator)
			if node_error != .None || operator_node.kind != .Operator || operator_error != .None || value == 0 {
				return false, .Invalid_Value
			}
			next, next_error := syntax.next_sibling(input.tree, value)
			if next_error != .None || next != 0 {return false, .Invalid_Value}
		}
	}
	if value == 0 {return retained_constant_tag_error(input, report, span)}
	region, region_error := syntax.node(input.tree, value)
	expression, expression_error := syntax.first_child(input.tree, value)
	if region_error != .None || region.kind != .Value_Region ||
	   expression_error != .None || expression == 0 {return false, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, expression)
	if next_error != .None || next != 0 {return false, .Invalid_Value}
	node, node_error := syntax.node(input.tree, expression)
	if node_error != .None {return false, .Invalid_Value}
	if node.kind == .Literal_Expression {
		if u64(node.tokens.end) != u64(node.tokens.start) + 1 {return false, .Invalid_Value}
		token, token_error := syntax.token(input.tree, node.tokens.start)
		if token_error != .None {return false, .Invalid_Value}
		#partial switch token.kind {
		case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String, .Rune:
			if input.text_reader.decode == nil {return false, retained_uncovered_node(input, report)}
		case .Integer, .Float, .Imaginary:
			if input.number_reader.decode == nil {return false, retained_uncovered_node(input, report)}
		case: return false, retained_uncovered_node(input, report)
		}
	} else if input.text_reader.decode == nil || input.number_reader.decode == nil {
		return false, retained_uncovered_node(input, report)
	}
	value_input := input
	value_input.node, value_input.expected_type = expression, 0
	operand, error := check_retained_expression(value_input, report)
	if error != .None {return false, error}
	data := (^Retained_Checker_Data)(input.checker)
	if operand.mode != .Constant || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
		return false, retained_uncovered_node(input, report)
	}
	if data.values[int(operand.exact) - 1].value.kind != .String {
		return retained_constant_tag_error(input, report, span)
	}
	return true, .None
}

@(require_results)
retained_check_constant_attributes :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (bool, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return false, error}
	if node.kind != .Attributed_Declaration {return false, .Invalid_Value}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return false, .Invalid_Value}
	list, list_error := syntax.first_child(input.tree, input.node)
	if list_error != .None || list == 0 {return false, .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	declaration, declaration_error := syntax.next_sibling(input.tree, list)
	if list_node_error != .None || list_node.kind != .Attribute_List ||
	   declaration_error != .None || declaration == 0 {return false, .Invalid_Value}
	declaration_node, declaration_node_error := syntax.node(input.tree, declaration)
	next, next_error := syntax.next_sibling(input.tree, declaration)
	if declaration_node_error != .None || declaration_node.kind != .Value_Declaration ||
	   next_error != .None || next != 0 {return false, .Invalid_Value}
	seen := make([dynamic]string, 0, 0, input.scratch)
	defer delete(seen)
	sink := input.diagnostics
	message_count, label_count, note_count, text_count := 0, 0, 0, 0
	if sink != nil {
		message_count, label_count, note_count, text_count = sink.message_count, sink.label_count, sink.note_count, sink.text_count
	}
	complete := false
	defer if !complete && sink != nil {
		sink.message_count, sink.label_count, sink.note_count, sink.text_count = message_count, label_count, note_count, text_count
	}
	valid := true
	group, group_error := syntax.first_child(input.tree, list)
	if group_error != .None {return false, .Invalid_Value}
	for group != 0 {
		group_node, group_node_error := syntax.node(input.tree, group)
		if group_node_error != .None || group_node.kind != .Attribute_Group {return false, .Invalid_Value}
		operator, operator_error := syntax.first_child(input.tree, group)
		if operator_error != .None || operator == 0 {return false, .Invalid_Value}
		operator_node, operator_node_error := syntax.node(input.tree, operator)
		contents, contents_error := syntax.next_sibling(input.tree, operator)
		if operator_node_error != .None || operator_node.kind != .Operator || contents_error != .None ||
		   contents == 0 {return false, .Invalid_Value}
		next, next_error = syntax.next_sibling(input.tree, contents)
		if next_error != .None || next != 0 {return false, .Invalid_Value}
		contents_node, contents_node_error := syntax.node(input.tree, contents)
		if contents_node_error != .None {return false, .Invalid_Value}
		entry := contents
		single := contents_node.kind == .Name
		if !single {
			if contents_node.kind != .Attribute_Argument_List {return false, .Invalid_Value}
			first_entry, first_entry_error := syntax.first_child(input.tree, contents)
			if first_entry_error != .None {return false, .Invalid_Value}
			entry = first_entry
		}
		for entry != 0 {
			entry_node, entry_node_error := syntax.node(input.tree, entry)
			if entry_node_error != .None {return false, .Invalid_Value}
			name := entry
			if !single {
				if entry_node.kind != .Attribute_Entry {return false, .Invalid_Value}
				first_name, first_name_error := syntax.first_child(input.tree, entry)
				if first_name_error != .None || first_name == 0 {return false, .Invalid_Value}
				name = first_name
			}
			name_node, name_node_error := syntax.node(input.tree, name)
			if name_node_error != .None || name_node.kind != .Name ||
			   name_node.span.file != view.file || name_node.span.end < name_node.span.start ||
			   name_node.span.end > u64(len(view.text)) {return false, .Invalid_Value}
			spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
			duplicate := false
			for previous in seen {if previous == spelling {duplicate = true; break}}
			if !duplicate {
				if reserve(&seen, len(seen) + 1) != nil {return false, .Allocation_Failed}
				append(&seen, spelling)
			}
			forbidden := spelling == "static" || spelling == "thread_local" || spelling == "require" ||
			             spelling == "linkage" || spelling == "link_name" || spelling == "link_prefix" ||
			             spelling == "link_suffix" || spelling == "rodata"
			custom := false
			for attribute in input.options.custom_attributes {
				if attribute == spelling {custom = true; break}
			}
			if !duplicate && spelling == "builtin" && input.runtime_scope != 0 {
				checker := (^Retained_Checker_Data)(input.checker)
				artifact, artifact_error := artifact_data(checker.artifact)
				if artifact_error != .None {return false, artifact_error}
				if input.scope != 0 && u64(input.scope) <= u64(len(artifact.scopes)) &&
				   artifact.scopes[int(input.scope) - 1].kind == .File &&
				   artifact.scopes[int(input.scope) - 1].parent == input.runtime_scope {
					if !single {
						value, value_error := syntax.next_sibling(input.tree, name)
						if value_error != .None {return false, .Invalid_Value}
						if value != 0 {return false, retained_uncovered_node(input, report)}
					}
					if single {break}
					entry, next_error = syntax.next_sibling(input.tree, entry)
					if next_error != .None {return false, .Invalid_Value}
					continue
				}
			}
			if !duplicate && (spelling == "private" || spelling == "builtin") {
				return false, retained_uncovered_node(input, report)
			}
			tag := !duplicate && spelling == "tag"
			if tag {
				accepted, tag_error := retained_constant_tag(input, report, name, entry_node.span, single)
				if tag_error != .None {return false, tag_error}
				if !accepted {valid = false}
			} else if duplicate || forbidden || !custom {
				if sink == nil {return false, retained_uncovered_node(input, report)}
				if diagnostic_error := retained_attribute_diagnostic(input, entry_node.span, spelling, duplicate, forbidden); diagnostic_error != .None {
					return false, diagnostic_error
				}
				valid = false
			}
			if single {break}
			next_entry, next_entry_error := syntax.next_sibling(input.tree, entry)
			if next_entry_error != .None {return false, .Invalid_Value}
			entry = next_entry
		}
		group, group_error = syntax.next_sibling(input.tree, group)
		if group_error != .None {return false, .Invalid_Value}
	}
	complete = true
	return valid, .None
}
