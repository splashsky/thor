package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package", require_results)
retained_foreign_link_text :: proc(text: string, empty_ok: bool) -> (bool, bool) {
	if len(text) == 0 {return empty_ok, true}
	for byte, index in text {
		if byte >= 0x80 {return false, false}
		if index == 0 {
			letter := byte >= 'A' && byte <= 'Z' || byte >= 'a' && byte <= 'z'
			if !letter && byte != '-' && byte != '$' && byte != '.' && byte != '_' && byte != ':' {
				return false, true
			}
		} else if byte < 0x20 || byte > 0x7e {
			return false, true
		}
	}
	return true, true
}

@(private="package", require_results)
retained_foreign_link_string :: proc(data: ^Retained_Checker_Data, id: Exact_ID) -> (string, Error) {
	if id == 0 {return "", .None}
	if u64(id) > u64(len(data.values)) {return "", .Invalid_Value}
	value := data.values[int(id) - 1].value
	if value.kind != .String {return "", .Invalid_Value}
	return value.string_value, .None
}

@(private="package", require_results)
retained_foreign_link_value :: proc(input: Retained_Check_Input, name: syntax.Node_ID, single: bool, report: ^Uncovered_Report) -> (string, bool, Error) {
	value := syntax.Node_ID(0)
	if !single {
		operator, operator_error := syntax.next_sibling(input.tree, name)
		if operator_error != .None {return "", false, .Invalid_Value}
		if operator != 0 {
			operator_node, node_error := syntax.node(input.tree, operator)
			value, operator_error = syntax.next_sibling(input.tree, operator)
			if node_error != .None || operator_node.kind != .Operator || operator_error != .None || value == 0 {
				return "", false, .Invalid_Value
			}
			next, next_error := syntax.next_sibling(input.tree, value)
			if next_error != .None || next != 0 {return "", false, .Invalid_Value}
		}
	}
	if value == 0 {return "", false, .None}
	region, region_error := syntax.node(input.tree, value)
	expression, expression_error := syntax.first_child(input.tree, value)
	if region_error != .None || region.kind != .Value_Region || expression_error != .None || expression == 0 {
		return "", false, .Invalid_Value
	}
	next, next_error := syntax.next_sibling(input.tree, expression)
	if next_error != .None || next != 0 {return "", false, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = expression, 0
	before := 0
	if input.diagnostics != nil {before = input.diagnostics.message_count}
	operand, error := check_retained_expression(nested, report)
	if error != .None {return "", false, error}
	if input.diagnostics != nil && input.diagnostics.message_count != before {
		return "", false, retained_uncovered_node(nested, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	if operand.mode != .Constant || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
		return "", false, retained_uncovered_node(nested, report)
	}
	exact := data.values[int(operand.exact) - 1].value
	if exact.kind != .String {return "", false, .None}
	return exact.string_value, true, .None
}

@(require_results)
retained_check_foreign_member_link_name :: proc(input: Retained_Check_Input, symbol: Symbol_ID, attributes: Retained_Foreign_Block_Attributes, report: ^Uncovered_Report) -> (name: Exact_ID, valid: bool, failure: Error) {
	member, member_error := retained_foreign_registered_member(input, symbol, report)
	if member_error != .None {return 0, false, member_error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, false, artifact_error}
	prefix, prefix_error := retained_foreign_link_string(data, attributes.link_prefix)
	if prefix_error != .None {return 0, false, prefix_error}
	suffix, suffix_error := retained_foreign_link_string(data, attributes.link_suffix)
	if suffix_error != .None {return 0, false, suffix_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return 0, false, .Invalid_Value}
	source_name := member_name(artifact, artifact.symbols[int(symbol) - 1])
	if source_name == "_" {return 0, false, retained_uncovered_node(input, report)}
	sink := input.diagnostics
	saved: Retained_Diagnostic_Sink
	if sink != nil {saved = sink^}
	complete := false
	defer if !complete && failure != .Diagnostic_Limit && sink != nil {sink^ = saved}
	valid = true
	attribute_diagnostics := member.declaration.collected.value_index == 0
	seen_name, seen_prefix, seen_suffix := false, false, false
	explicit_name := ""
	local_prefix, local_suffix := "", ""
	declaration, declaration_error := syntax.node(input.tree, input.node)
	if declaration_error != .None {return 0, false, .Invalid_Value}
	parent, parent_error := syntax.node(input.tree, declaration.parent)
	if parent_error != .None {return 0, false, .Invalid_Value}
	if parent.kind == .Attributed_Declaration {
		list, list_error := syntax.first_child(input.tree, declaration.parent)
		if list_error != .None || list == 0 {return 0, false, .Invalid_Value}
		list_node, list_node_error := syntax.node(input.tree, list)
		if list_node_error != .None || list_node.kind != .Attribute_List {return 0, false, .Invalid_Value}
		group, group_error := syntax.first_child(input.tree, list)
		if group_error != .None {return 0, false, .Invalid_Value}
		for group != 0 {
			group_node, group_node_error := syntax.node(input.tree, group)
			operator, operator_error := syntax.first_child(input.tree, group)
			if group_node_error != .None || group_node.kind != .Attribute_Group ||
			   operator_error != .None || operator == 0 {return 0, false, .Invalid_Value}
			contents, contents_error := syntax.next_sibling(input.tree, operator)
			if contents_error != .None || contents == 0 {return 0, false, .Invalid_Value}
			contents_node, contents_node_error := syntax.node(input.tree, contents)
			if contents_node_error != .None {return 0, false, .Invalid_Value}
			single := contents_node.kind == .Name
			entry := contents
			if !single {
				if contents_node.kind != .Attribute_Argument_List {return 0, false, .Invalid_Value}
				entry, contents_error = syntax.first_child(input.tree, contents)
				if contents_error != .None {return 0, false, .Invalid_Value}
			}
			for entry != 0 {
				entry_node, entry_error := syntax.node(input.tree, entry)
				if entry_error != .None {return 0, false, .Invalid_Value}
				attribute := entry
				if !single {
					if entry_node.kind != .Attribute_Entry {return 0, false, .Invalid_Value}
					attribute, entry_error = syntax.first_child(input.tree, entry)
					if entry_error != .None || attribute == 0 {return 0, false, .Invalid_Value}
				}
				attribute_node, attribute_error := syntax.node(input.tree, attribute)
				if attribute_error != .None || attribute_node.kind != .Name ||
				   attribute_node.span.end < attribute_node.span.start || attribute_node.span.end > u64(len(view.text)) {
					return 0, false, .Invalid_Value
				}
				spelling := view.text[int(attribute_node.span.start):int(attribute_node.span.end)]
				if spelling == "link_name" || spelling == "link_prefix" || spelling == "link_suffix" {
					duplicate := seen_name
					if spelling == "link_prefix" {duplicate = seen_prefix}
					if spelling == "link_suffix" {duplicate = seen_suffix}
					if duplicate {
						if attribute_diagnostics {
							if sink == nil {return 0, false, retained_uncovered_node(input, report)}
							if error := retained_attribute_diagnostic(input, entry_node.span, spelling, true, false); error != .None {
								return 0, false, error
							}
						}
						valid = false
					} else {
						if spelling == "link_name" {seen_name = true}
						if spelling == "link_prefix" {seen_prefix = true}
						if spelling == "link_suffix" {seen_suffix = true}
						written, is_string, value_error := retained_foreign_link_value(input, attribute, single, report)
						if value_error != .None {return 0, false, value_error}
						if !is_string {
							if attribute_diagnostics {
								if error := retained_feature_attribute_error(input, report, entry_node.span, "Expected a string value for '", spelling, "'"); error != .None {
									return 0, false, error
								}
							}
							valid = false
						} else {
							if spelling == "link_name" {explicit_name = written}
							if spelling == "link_prefix" {prefix, local_prefix = written, written}
							if spelling == "link_suffix" {suffix, local_suffix = written, written}
							accepted, covered := retained_foreign_link_text(written, spelling != "link_name")
							if !covered {return 0, false, retained_uncovered_node(input, report)}
							if !accepted {
								if attribute_diagnostics {
									head := "Invalid link name: "
									if spelling == "link_prefix" {head = "Invalid link prefix: "}
									if spelling == "link_suffix" {head = "Invalid link suffix: "}
									if error := retained_feature_attribute_error(input, report, entry_node.span, head, written, ""); error != .None {
										return 0, false, error
									}
								}
								valid = false
							}
						}
					}
				}
				if single {break}
				entry, entry_error = syntax.next_sibling(input.tree, entry)
				if entry_error != .None {return 0, false, .Invalid_Value}
			}
			group, group_error = syntax.next_sibling(input.tree, group)
			if group_error != .None {return 0, false, .Invalid_Value}
		}
	}
	if explicit_name != "" {
		span := artifact.symbols[int(symbol) - 1].span
		span.end = span.start
		for conflict in ([?]struct {value, message: string}{
			{local_prefix, "'link_name' and 'link_prefix' cannot be used together"},
			{local_suffix, "'link_name' and 'link_suffix' cannot be used together"},
		}) {
			if conflict.value == "" {continue}
			if sink == nil {return 0, false, retained_uncovered_node(input, report)}
			if error := retained_record_diagnostic(sink, diagnostic.Message{
				code = "SEM070", severity = .Error, primary = span, message = conflict.message,
			}); error != .None {return 0, false, error}
			valid = false
		}
		prefix, source_name, suffix = "", explicit_name, ""
	}
	if len(prefix) > max(int) - len(source_name) || len(suffix) > max(int) - len(prefix) - len(source_name) {
		return 0, false, .Too_Large
	}
	buffer := make([]u8, len(prefix) + len(source_name) + len(suffix), input.scratch)
	if buffer == nil {return 0, false, .Allocation_Failed}
	at := copy(buffer, prefix)
	at += copy(buffer[at:], source_name)
	at += copy(buffer[at:], suffix)
	name, failure = retained_store_exact(data, 0, exact_string(string(buffer[:at])))
	delete(buffer, input.scratch)
	if failure != .None {return 0, false, failure}
	complete = true
	return name, valid, .None
}
