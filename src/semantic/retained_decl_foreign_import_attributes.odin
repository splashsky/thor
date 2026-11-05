package semantic

import "../diagnostic"
import "../source"
import "../syntax"

Retained_Foreign_Import_Attributes :: struct {
	exported, required, ignore_duplicates: bool,
	priority_index: i64,
	extra_linker_flags: Exact_ID,
}

@(private="package", require_results)
retained_foreign_import_attribute_value :: proc(input: Retained_Check_Input, name: syntax.Node_ID, single: bool, report: ^Uncovered_Report) -> (Exact_ID, bool, Error) {
	if single {return 0, false, .None}
	operator, operator_error := syntax.next_sibling(input.tree, name)
	if operator_error != .None {return 0, false, .Invalid_Value}
	if operator == 0 {return 0, false, .None}
	operator_node, node_error := syntax.node(input.tree, operator)
	region, region_error := syntax.next_sibling(input.tree, operator)
	if node_error != .None || operator_node.kind != .Operator || region_error != .None || region == 0 {
		return 0, false, .Invalid_Value
	}
	if u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return 0, false, .Invalid_Value}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Assign || token.span != operator_node.span {return 0, false, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, region)
	region_node, region_node_error := syntax.node(input.tree, region)
	if next_error != .None || next != 0 || region_node_error != .None {return 0, false, .Invalid_Value}
	expression := region
	if region_node.kind == .Value_Region {
		expression, next_error = syntax.first_child(input.tree, region)
		if next_error != .None || expression == 0 {return 0, false, .Invalid_Value}
		next, next_error = syntax.next_sibling(input.tree, expression)
		if next_error != .None || next != 0 {return 0, false, .Invalid_Value}
	} else if !retained_is_expression(region_node.kind) {
		return 0, false, .Invalid_Value
	}
	nested := input
	nested.node, nested.expected_type = expression, 0
	before := 0
	if input.diagnostics != nil {before = input.diagnostics.message_count}
	operand, error := check_retained_expression(nested, report)
	if error != .None {return 0, false, error}
	data := (^Retained_Checker_Data)(input.checker)
	if (input.diagnostics != nil && input.diagnostics.message_count != before) ||
	   operand.mode != .Constant || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
		return 0, false, retained_uncovered_node(nested, report)
	}
	return operand.exact, true, .None
}

@(private="package", require_results)
retained_foreign_import_attribute_message :: proc(input: Retained_Check_Input, span: source.Span, prefix, name, suffix: string, report: ^Uncovered_Report) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	if len(name) > max(int) - len(prefix) || len(suffix) > max(int) - len(prefix) - len(name) {
		return .Too_Large
	}
	buffer := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
	if buffer == nil {return .Allocation_Failed}
	defer delete(buffer, input.scratch)
	at := copy(buffer, prefix)
	at += copy(buffer[at:], name)
	at += copy(buffer[at:], suffix)
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM100", severity = .Error, primary = span, message = string(buffer[:at]),
	})
}

@(require_results)
retained_check_foreign_import_attributes :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (result: Retained_Foreign_Import_Attributes, valid: bool, failure: Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, false, error}
	if node.kind != .Foreign_Import_Declaration {return {}, false, .Invalid_Value}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return {}, false, .Invalid_Value}
	parent := node.parent
	parent_node, parent_error := syntax.node(input.tree, parent)
	if parent_error != .None {return {}, false, .Invalid_Value}
	if parent_node.kind == .Region {
		parent = parent_node.parent
		parent_node, parent_error = syntax.node(input.tree, parent)
		if parent_error != .None {return {}, false, .Invalid_Value}
	}
	if parent_node.kind != .Attributed_Declaration {return {}, true, .None}
	list, list_error := syntax.first_child(input.tree, parent)
	if list_error != .None || list == 0 {return {}, false, .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	if list_node_error != .None || list_node.kind != .Attribute_List {return {}, false, .Invalid_Value}
	sink := input.diagnostics
	saved: Retained_Diagnostic_Sink
	if sink != nil {saved = sink^}
	complete := false
	defer if !complete && failure != .Diagnostic_Limit && sink != nil {sink^ = saved}
	seen: [dynamic]string
	defer delete(seen)
	seen.allocator = input.scratch
	valid = true
	group, group_error := syntax.first_child(input.tree, list)
	if group_error != .None {return {}, false, .Invalid_Value}
	for group != 0 {
		group_node, group_node_error := syntax.node(input.tree, group)
		operator, operator_error := syntax.first_child(input.tree, group)
		if group_node_error != .None || group_node.kind != .Attribute_Group || operator_error != .None || operator == 0 {
			return {}, false, .Invalid_Value
		}
		contents, contents_error := syntax.next_sibling(input.tree, operator)
		if contents_error != .None || contents == 0 {return {}, false, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, contents)
		contents_node, contents_node_error := syntax.node(input.tree, contents)
		if next_error != .None || next != 0 || contents_node_error != .None {return {}, false, .Invalid_Value}
		single := contents_node.kind == .Name
		entry := contents
		if !single {
			if contents_node.kind != .Attribute_Argument_List {return {}, false, .Invalid_Value}
			entry, contents_error = syntax.first_child(input.tree, contents)
			if contents_error != .None {return {}, false, .Invalid_Value}
		}
		for entry != 0 {
			entry_node, entry_error := syntax.node(input.tree, entry)
			if entry_error != .None {return {}, false, .Invalid_Value}
			name := entry
			if !single {
				if entry_node.kind != .Attribute_Entry {return {}, false, .Invalid_Value}
				name, entry_error = syntax.first_child(input.tree, entry)
				if entry_error != .None || name == 0 {return {}, false, .Invalid_Value}
			}
			name_node, name_error := syntax.node(input.tree, name)
			if name_error != .None || name_node.kind != .Name || name_node.span.file != view.file ||
			   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
				return {}, false, .Invalid_Value
			}
			spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
			duplicate := false
			for previous in seen {if previous == spelling {duplicate = true; break}}
			if duplicate {
				if sink == nil {return {}, false, retained_uncovered_node(input, report)}
				if e := retained_attribute_diagnostic(input, entry_node.span, spelling, true, false); e != .None {return {}, false, e}
				valid = false
			} else {
				if append(&seen, spelling) != 1 {return {}, false, .Allocation_Failed}
				switch spelling {
				case "export":
					result.exported = true
				case "require", "force", "ignore_duplicates":
					has_value := false
					if !single {
						value, value_error := syntax.next_sibling(input.tree, name)
						if value_error != .None {return {}, false, .Invalid_Value}
						has_value = value != 0
					}
					if spelling == "ignore_duplicates" {result.ignore_duplicates = true} else {result.required = true}
					if has_value || spelling == "force" {
						prefix, suffix := "Expected no parameter for '", "'"
						message_name := spelling
						if !has_value {prefix, message_name, suffix = "'force' was replaced with 'require'", "", ""}
						if e := retained_foreign_import_attribute_message(input, entry_node.span, prefix, message_name, suffix, report); e != .None {return {}, false, e}
						valid = false
					}
				case "tag", "priority_index", "extra_linker_flags":
					exact, has_value, value_error := retained_foreign_import_attribute_value(input, name, single, report)
					if value_error != .None {return {}, false, value_error}
					data := (^Retained_Checker_Data)(input.checker)
					accepted := has_value
					value: Exact_Value
					if accepted {
						value = data.values[int(exact) - 1].value
						accepted = value.kind == .Integer if spelling == "priority_index" else value.kind == .String
					}
					if !accepted {
						prefix := "Expected an integer value for '" if spelling == "priority_index" else "Expected a string value for '"
						if e := retained_foreign_import_attribute_message(input, entry_node.span, prefix, spelling, "'", report); e != .None {return {}, false, e}
						valid = false
					} else if spelling == "priority_index" {
						index, known := parse_decimal_i64(value.components[0].text)
						if !known {return {}, false, retained_uncovered_node(input, report)}
						result.priority_index = index
					} else if spelling == "extra_linker_flags" {
						flags := value.string_value
						for byte in flags {if byte >= 0x80 {return {}, false, retained_uncovered_node(input, report)}}
						start, end := 0, len(flags)
						for start < end && (flags[start] == ' ' || flags[start] >= 9 && flags[start] <= 13) {start += 1}
						for end > start && (flags[end-1] == ' ' || flags[end-1] >= 9 && flags[end-1] <= 13) {end -= 1}
						if start != end {
							trimmed, store_error := retained_store_exact(data, 0, exact_string(flags[start:end]))
							if store_error != .None {return {}, false, store_error}
							result.extra_linker_flags = trimmed
						}
					}
				case:
					return {}, false, retained_uncovered_node(input, report)
				}
			}
			if single {break}
			entry, entry_error = syntax.next_sibling(input.tree, entry)
			if entry_error != .None {return {}, false, .Invalid_Value}
		}
		group, group_error = syntax.next_sibling(input.tree, group)
		if group_error != .None {return {}, false, .Invalid_Value}
	}
	complete = true
	return result, valid, .None
}
