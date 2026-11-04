package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"

Retained_Foreign_Block_Attributes :: struct {
	default_convention: string,
	require_results: bool,
	private, file_private: bool,
	link_prefix, link_suffix: Exact_ID,
}

@(private="package", require_results)
retained_foreign_link_affix :: proc(text: string) -> (string, bool, bool) {
	for i in 0..<len(text) {
		if text[i] >= 0x80 {return "", false, false}
	}
	start, end := 0, len(text)
	for end > 0 && (text[end-1] == ' ' || text[end-1] >= 9 && text[end-1] <= 13) {end -= 1}
	for end > 0 && text[end-1] == 0 {end -= 1}
	for start < end && (text[start] == ' ' || text[start] >= 9 && text[start] <= 13) {start += 1}
	trimmed := text[start:end]
	for index in 0..<len(trimmed) {
		byte := trimmed[index]
		if index == 0 {
			letter := byte >= 'A' && byte <= 'Z' || byte >= 'a' && byte <= 'z'
			if !letter && byte != '-' && byte != '$' && byte != '.' && byte != '_' && byte != ':' {
				return trimmed, false, true
			}
		} else if byte < 0x20 || byte > 0x7e {
			return trimmed, false, true
		}
	}
	return trimmed, true, true
}

@(require_results)
retained_check_foreign_block_attributes :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (attributes: Retained_Foreign_Block_Attributes, ok: bool, failure: Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, false, error}
	if node.kind != .Foreign_Block_Declaration {return {}, false, .Invalid_Value}
	if !target.valid_description(input.description) {return {}, false, retained_uncovered_node(input, report)}
	namespace, namespace_error := retained_when_namespace_item(input.tree, input.node)
	if namespace_error != .None {return {}, false, namespace_error}
	if !namespace {return {}, false, retained_uncovered_node(input, report)}
	matched_file := false
	for file in input.declaration_files {
		if file.file != node.span.file {continue}
		if matched_file || file.scope != input.scope || file.tree != input.tree || file.snapshot != input.snapshot {
			return {}, false, .Invalid_Value
		}
		matched_file = true
	}
	if !matched_file {return {}, false, retained_uncovered_node(input, report)}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return {}, false, .Invalid_Value}
	parent := node.parent
	if parent != 0 {
		parent_node, parent_error := syntax.node(input.tree, parent)
		if parent_error != .None {return {}, false, .Invalid_Value}
		if parent_node.kind == .Region {parent = parent_node.parent}
	}
	if parent == 0 {return {}, false, .Invalid_Value}
	parent_node, parent_error := syntax.node(input.tree, parent)
	if parent_error != .None {return {}, false, .Invalid_Value}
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
	result: Retained_Foreign_Block_Attributes
	seen := false
	seen_prefix, seen_suffix, seen_tag := false, false, false
	seen_require_results := false
	seen_private := false
	valid := true
	group, group_error := syntax.first_child(input.tree, list)
	if group_error != .None {return {}, false, .Invalid_Value}
	for group != 0 {
		group_node, group_node_error := syntax.node(input.tree, group)
		operator, operator_error := syntax.first_child(input.tree, group)
		if group_node_error != .None || group_node.kind != .Attribute_Group ||
		   operator_error != .None || operator == 0 {return {}, false, .Invalid_Value}
		contents, contents_error := syntax.next_sibling(input.tree, operator)
		if contents_error != .None || contents == 0 {return {}, false, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, contents)
		if next_error != .None || next != 0 {return {}, false, .Invalid_Value}
		contents_node, contents_node_error := syntax.node(input.tree, contents)
		if contents_node_error != .None {return {}, false, .Invalid_Value}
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
			if spelling == "private" {
				if seen_private {
					if sink == nil {return {}, false, retained_uncovered_node(input, report)}
					diagnostic_error := retained_attribute_diagnostic(input, entry_node.span, spelling, true, false)
					if diagnostic_error != .None {return {}, false, diagnostic_error}
					valid = false
				} else {
					seen_private = true
					result.private = true
					if !single {
						op, op_error := syntax.next_sibling(input.tree, name)
						if op_error != .None {return {}, false, .Invalid_Value}
						if op != 0 {
							operator_node, operator_node_error := syntax.node(input.tree, op)
							value, value_error := syntax.next_sibling(input.tree, op)
							if operator_node_error != .None || operator_node.kind != .Operator || value_error != .None || value == 0 {
								return {}, false, .Invalid_Value
							}
							next, next_error = syntax.next_sibling(input.tree, value)
							if next_error != .None || next != 0 {return {}, false, .Invalid_Value}
							region, region_error := syntax.node(input.tree, value)
							expression, expression_error := syntax.first_child(input.tree, value)
							if region_error != .None || region.kind != .Value_Region || expression_error != .None || expression == 0 {
								return {}, false, .Invalid_Value
							}
							next, next_error = syntax.next_sibling(input.tree, expression)
							expression_node, expression_node_error := syntax.node(input.tree, expression)
							if next_error != .None || next != 0 || expression_node_error != .None {return {}, false, .Invalid_Value}
							nested := input
							nested.node, nested.expected_type = expression, 0
							before := 0
							if sink != nil {before = sink.message_count}
							operand, check_error := check_retained_expression(nested, report)
							if check_error != .None {return {}, false, check_error}
							data := (^Retained_Checker_Data)(input.checker)
							if (sink != nil && sink.message_count != before) || operand.mode != .Constant ||
							   operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
								return {}, false, retained_uncovered_node(nested, report)
							}
							exact := data.values[int(operand.exact)-1].value
							if exact.kind == .String && (exact.string_value == "file" || exact.string_value == "package") {
								result.file_private = exact.string_value == "file"
							} else {
								if sink == nil {return {}, false, retained_uncovered_node(input, report)}
								diagnostic_error := retained_record_diagnostic(sink, diagnostic.Message{
									code = "SEM070", severity = .Error, primary = expression_node.span,
									message = "'private'  expects no parameter, or a string literal containing \"file\" or \"package\"",
								})
								if diagnostic_error != .None {return {}, false, diagnostic_error}
								valid = false
							}
						}
					}
				}
				if single {break}
				entry, entry_error = syntax.next_sibling(input.tree, entry)
				if entry_error != .None {return {}, false, .Invalid_Value}
				continue
			}
			if spelling == "require_results" {
				if seen_require_results {
					if sink == nil {return {}, false, retained_uncovered_node(input, report)}
					diagnostic_error := retained_attribute_diagnostic(input, entry_node.span, spelling, true, false)
					if diagnostic_error != .None {return {}, false, diagnostic_error}
					valid = false
				} else {
					seen_require_results = true
					result.require_results = true
					if !single {
						op, op_error := syntax.next_sibling(input.tree, name)
						if op_error != .None {return {}, false, .Invalid_Value}
						if op != 0 {
							operator_node, operator_node_error := syntax.node(input.tree, op)
							value, value_error := syntax.next_sibling(input.tree, op)
							if operator_node_error != .None || operator_node.kind != .Operator || value_error != .None || value == 0 {
								return {}, false, .Invalid_Value
							}
							next, next_error = syntax.next_sibling(input.tree, value)
							if next_error != .None || next != 0 {return {}, false, .Invalid_Value}
							region, region_error := syntax.node(input.tree, value)
							expression, expression_error := syntax.first_child(input.tree, value)
							if region_error != .None || region.kind != .Value_Region || expression_error != .None || expression == 0 {
								return {}, false, .Invalid_Value
							}
							next, next_error = syntax.next_sibling(input.tree, expression)
							if next_error != .None || next != 0 {return {}, false, .Invalid_Value}
							if sink == nil {return {}, false, retained_uncovered_node(input, report)}
							diagnostic_error := retained_record_diagnostic(sink, diagnostic.Message{
								code = "SEM070", severity = .Error, primary = entry_node.span,
								message = "Expected no value for 'require_results'",
							})
							if diagnostic_error != .None {return {}, false, diagnostic_error}
							valid = false
							nested := input
							nested.node, nested.expected_type = expression, 0
							before := sink.message_count
							operand, check_error := check_retained_expression(nested, report)
							if check_error != .None {return {}, false, check_error}
							if sink.message_count != before || operand.mode != .Constant || operand.exact == 0 {
								return {}, false, retained_uncovered_node(nested, report)
							}
						}
					}
				}
				if single {break}
				entry, entry_error = syntax.next_sibling(input.tree, entry)
				if entry_error != .None {return {}, false, .Invalid_Value}
				continue
			}
			if spelling != "default_calling_convention" && spelling != "link_prefix" && spelling != "link_suffix" && spelling != "tag" {
				return {}, false, retained_uncovered_node(input, report)
			}
			duplicate := seen
			if spelling == "link_prefix" {duplicate = seen_prefix}
			if spelling == "link_suffix" {duplicate = seen_suffix}
			if spelling == "tag" {duplicate = seen_tag}
			if duplicate {
				if sink == nil {return {}, false, retained_uncovered_node(input, report)}
				diagnostic_error := retained_attribute_diagnostic(input, entry_node.span, spelling, true, false)
				if diagnostic_error != .None {return {}, false, diagnostic_error}
				valid = false
			} else {
				if spelling == "default_calling_convention" {seen = true}
				if spelling == "link_prefix" {seen_prefix = true}
				if spelling == "link_suffix" {seen_suffix = true}
				if spelling == "tag" {seen_tag = true}
				value := syntax.Node_ID(0)
				if !single {
					op, op_error := syntax.next_sibling(input.tree, name)
					if op_error != .None {return {}, false, .Invalid_Value}
					if op != 0 {
						op_node, op_node_error := syntax.node(input.tree, op)
						value, op_error = syntax.next_sibling(input.tree, op)
						if op_node_error != .None || op_node.kind != .Operator || op_error != .None || value == 0 {
							return {}, false, .Invalid_Value
						}
						next, next_error = syntax.next_sibling(input.tree, value)
						if next_error != .None || next != 0 {return {}, false, .Invalid_Value}
					}
				}
				is_string := false
				written := ""
				if value != 0 {
					region, region_error := syntax.node(input.tree, value)
					expression, expression_error := syntax.first_child(input.tree, value)
					if region_error != .None || region.kind != .Value_Region || expression_error != .None || expression == 0 {
						return {}, false, .Invalid_Value
					}
					next, next_error = syntax.next_sibling(input.tree, expression)
					if next_error != .None || next != 0 {return {}, false, .Invalid_Value}
					nested := input
					nested.node, nested.expected_type = expression, 0
					before := 0
					if sink != nil {before = sink.message_count}
					operand, check_error := check_retained_expression(nested, report)
					if check_error != .None {return {}, false, check_error}
					if sink != nil && sink.message_count != before {return {}, false, retained_uncovered_node(nested, report)}
					data := (^Retained_Checker_Data)(input.checker)
					if operand.mode != .Constant || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
						return {}, false, retained_uncovered_node(nested, report)
					}
					exact := data.values[int(operand.exact)-1].value
					is_string = exact.kind == .String
					if is_string {written = exact.string_value}
				}
				if !is_string {
					if sink == nil {return {}, false, retained_uncovered_node(input, report)}
					diagnostic_error: Error
					if spelling == "default_calling_convention" {
						diagnostic_error = retained_record_diagnostic(sink, diagnostic.Message{
							code = "SEM070", severity = .Error, primary = entry_node.span,
							message = "Expected a string value for 'default_calling_convention'",
						})
					} else if spelling == "tag" {
						_, diagnostic_error = retained_constant_tag_error(input, report, entry_node.span)
					} else {
						diagnostic_error = retained_feature_attribute_error(input, report, entry_node.span, "Expected a string value for '", spelling, "'")
					}
					if diagnostic_error != .None {return {}, false, diagnostic_error}
					valid = false
				} else if spelling == "default_calling_convention" {
					convention, convention_error := retained_proc_convention(written, input.description)
					if written == "" {convention_error = .Invalid_Value}
					if convention_error == .Invalid_Kind {return {}, false, retained_uncovered_node(input, report)}
					if convention_error == .Invalid_Value {
						diagnostic_error := retained_feature_attribute_error(input, report, entry_node.span, "Unknown procedure calling convention: '", written, "'")
						if diagnostic_error != .None {return {}, false, diagnostic_error}
						valid = false
					} else if convention_error != .None {
						return {}, false, convention_error
					} else {
						result.default_convention = "odin" if convention == "" else convention
					}
				} else if spelling != "tag" {
					trimmed, accepted, covered := retained_foreign_link_affix(written)
					if !covered {return {}, false, retained_uncovered_node(input, report)}
					if !accepted {
						prefix := "Invalid link prefix: '" if spelling == "link_prefix" else "Invalid link suffix: '"
						diagnostic_error := retained_feature_attribute_error(input, report, entry_node.span, prefix, trimmed, "'")
						if diagnostic_error != .None {return {}, false, diagnostic_error}
						valid = false
					} else {
						data := (^Retained_Checker_Data)(input.checker)
						exact, exact_error := retained_store_exact(data, 0, exact_string(trimmed))
						if exact_error != .None {return {}, false, exact_error}
						if spelling == "link_prefix" {result.link_prefix = exact} else {result.link_suffix = exact}
					}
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
