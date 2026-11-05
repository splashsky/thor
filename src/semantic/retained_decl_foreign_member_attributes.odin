package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_foreign_variable_attribute_known :: proc(name: string) -> bool {
	switch name {
	case "private", "tag", "static", "rodata", "thread_local", "require", "export",
	     "linkage", "link_name", "link_prefix", "link_suffix", "link_section":
		return true
	}
	return false
}

@(private="package", require_results)
retained_foreign_export_attribute :: proc(input: Retained_Check_Input, name: syntax.Node_ID, entry: syntax.Node, single: bool, report: ^Uncovered_Report) -> (bool, bool, Error) {
	if single {return true, true, .None}
	operator, operator_error := syntax.next_sibling(input.tree, name)
	if operator_error != .None {return false, false, .Invalid_Value}
	if operator == 0 {return true, true, .None}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   operator_node.tokens.end != operator_node.tokens.start + 1 {return false, false, .Invalid_Value}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Assign {return false, false, .Invalid_Value}
	region, region_error := syntax.next_sibling(input.tree, operator)
	if region_error != .None || region == 0 {return false, false, .Invalid_Value}
	region_node, region_node_error := syntax.node(input.tree, region)
	expression, expression_error := syntax.first_child(input.tree, region)
	next, next_error := syntax.next_sibling(input.tree, region)
	if region_node_error != .None || region_node.kind != .Value_Region ||
	   expression_error != .None || expression == 0 || next_error != .None || next != 0 {
		return false, false, .Invalid_Value
	}
	next, next_error = syntax.next_sibling(input.tree, expression)
	expression_node, expression_node_error := syntax.node(input.tree, expression)
	if next_error != .None || next != 0 || expression_node_error != .None {return false, false, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = expression, 0
	before := 0
	if input.diagnostics != nil {before = input.diagnostics.message_count}
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return false, false, check_error}
	data := (^Retained_Checker_Data)(input.checker)
	if input.diagnostics != nil && input.diagnostics.message_count != before ||
	   operand.mode != .Constant || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
		return false, false, retained_uncovered_node(nested, report)
	}
	value := data.values[int(operand.exact) - 1].value
	if value.kind == .Bool {return value.boolean, true, .None}
	if input.diagnostics == nil {return false, false, retained_uncovered_node(nested, report)}
	if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM070", severity = .Error, primary = expression_node.span,
		message = "Expected either a boolean or no parameter for 'export'",
	}); diagnostic_error != .None {return false, false, diagnostic_error}
	custom := false
	for attribute in input.options.custom_attributes {
		if attribute == "export" {custom = true; break}
	}
	if !custom {
		if diagnostic_error := retained_attribute_diagnostic(input, entry.span, "export", false, false); diagnostic_error != .None {
			return false, false, diagnostic_error
		}
	}
	return false, false, .None
}

@(private="package", require_results)
retained_foreign_deferred_attribute :: proc(input: Retained_Check_Input, name: syntax.Node_ID, single: bool, report: ^Uncovered_Report) -> (Symbol_ID, Error) {
	if single {return 0, retained_uncovered_node(input, report)}
	operator, operator_error := syntax.next_sibling(input.tree, name)
	if operator_error != .None {return 0, .Invalid_Value}
	if operator == 0 {return 0, retained_uncovered_node(input, report)}
	value, value_error := syntax.next_sibling(input.tree, operator)
	if value_error != .None || value == 0 {return 0, .Invalid_Value}
	region, region_error := syntax.node(input.tree, value)
	expression, expression_error := syntax.first_child(input.tree, value)
	next, next_error := syntax.next_sibling(input.tree, value)
	if region_error != .None || region.kind != .Value_Region || expression_error != .None || expression == 0 ||
	   next_error != .None || next != 0 {return 0, .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, expression)
	if next_error != .None || next != 0 {return 0, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = expression, 0
	before := 0
	if input.diagnostics != nil {before = input.diagnostics.message_count}
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return 0, check_error}
	if input.diagnostics != nil && input.diagnostics.message_count != before {
		return 0, retained_uncovered_node(nested, report)
	}
	if operand.mode != .Value || operand.symbol == 0 {return 0, retained_uncovered_node(nested, report)}
	data := (^Retained_Checker_Data)(input.checker)
	kind, kind_error := symbol_kind(data.artifact, operand.symbol)
	if kind_error != .None {return 0, kind_error}
	if kind != .Procedure {return 0, retained_uncovered_node(nested, report)}
	return operand.symbol, .None
}

@(private="package", require_results)
retained_foreign_member_attributes :: proc(input: Retained_Check_Input, member: Retained_Foreign_Member, block: Retained_Foreign_Block_Attributes, local_require_results, is_static, is_export: ^bool, deferred_kind: ^Retained_Foreign_Deferred_Kind, deferred_procedure: ^Symbol_ID, report: ^Uncovered_Report) -> (require_results, valid: bool, failure: Error) {
	if local_require_results == nil || is_static == nil || is_export == nil || deferred_kind == nil || deferred_procedure == nil {return false, false, .Invalid_Value}
	local_require_results^ = false
	is_static^ = false
	is_export^ = false
	deferred_kind^, deferred_procedure^ = .None, 0
	require_results, valid = block.require_results && member.kind == .Procedure, true
	declaration, declaration_error := syntax.node(input.tree, input.node)
	if declaration_error != .None {return false, false, .Invalid_Value}
	parent, parent_error := syntax.node(input.tree, declaration.parent)
	if parent_error != .None {return false, false, .Invalid_Value}
	if parent.kind != .Attributed_Declaration {return require_results, true, .None}
	list, list_error := syntax.first_child(input.tree, declaration.parent)
	if list_error != .None || list == 0 {return false, false, .Invalid_Value}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return false, false, .Invalid_Value}
	private, file_private, supported, visibility_error := retained_attributed_visibility(input.tree, list, view.text, input.text_reader)
	if visibility_error != .None {return false, false, visibility_error}
	if !supported {return false, false, retained_uncovered_node(input, report)}
	seen_require, seen_tag, seen_static, seen_export := false, false, false, false
	unknown_names: [dynamic]string
	unknown_names.allocator = input.scratch
	defer delete(unknown_names)
	group, group_error := syntax.first_child(input.tree, list)
	if group_error != .None {return false, false, .Invalid_Value}
	for group != 0 {
		group_node, group_node_error := syntax.node(input.tree, group)
		operator, operator_error := syntax.first_child(input.tree, group)
		if group_node_error != .None || group_node.kind != .Attribute_Group || operator_error != .None || operator == 0 {
			return false, false, .Invalid_Value
		}
		contents, contents_error := syntax.next_sibling(input.tree, operator)
		if contents_error != .None || contents == 0 {return false, false, .Invalid_Value}
		contents_node, contents_node_error := syntax.node(input.tree, contents)
		if contents_node_error != .None {return false, false, .Invalid_Value}
		single := contents_node.kind == .Name
		entry := contents
		if !single {
			if contents_node.kind != .Attribute_Argument_List {return false, false, .Invalid_Value}
			entry, contents_error = syntax.first_child(input.tree, contents)
			if contents_error != .None {return false, false, .Invalid_Value}
		}
		for entry != 0 {
			entry_node, entry_error := syntax.node(input.tree, entry)
			if entry_error != .None {return false, false, .Invalid_Value}
			name := entry
			if !single {
				if entry_node.kind != .Attribute_Entry {return false, false, .Invalid_Value}
				name, entry_error = syntax.first_child(input.tree, entry)
				if entry_error != .None || name == 0 {return false, false, .Invalid_Value}
			}
			name_node, name_error := syntax.node(input.tree, name)
			if name_error != .None || name_node.kind != .Name || name_node.span.file != view.file ||
			   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
				return false, false, .Invalid_Value
			}
			spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
			if member.kind == .Variable && !retained_foreign_variable_attribute_known(spelling) {
				if spelling == "builtin" {
					if input.runtime_scope == 0 {return false, false, retained_uncovered_node(input, report)}
					data := (^Retained_Checker_Data)(input.checker)
					artifact, artifact_error := artifact_data(data.artifact)
					if artifact_error != .None {return false, false, artifact_error}
					if u64(input.runtime_scope) > u64(len(artifact.scopes)) ||
					   artifact.scopes[int(input.runtime_scope) - 1].kind != .Package {
						return false, false, .Invalid_Scope
					}
					if artifact.scopes[int(input.scope) - 1].parent == input.runtime_scope {
						return false, false, retained_uncovered_node(input, report)
					}
				}
				duplicate := false
				for previous in unknown_names {if previous == spelling {duplicate = true; break}}
				if !duplicate && append(&unknown_names, spelling) != 1 {return false, false, .Allocation_Failed}
				custom := false
				for attribute in input.options.custom_attributes {
					if attribute == spelling {custom = true; break}
				}
				if duplicate || !custom {
					if input.diagnostics == nil {return false, false, retained_uncovered_node(input, report)}
					if error := retained_attribute_diagnostic(input, entry_node.span, spelling, duplicate, false); error != .None {
						return false, false, error
					}
					valid = false
				}
				if single {break}
				entry, contents_error = syntax.next_sibling(input.tree, entry)
				if contents_error != .None {return false, false, .Invalid_Value}
				continue
			}
			switch spelling {
			case "link_name", "link_prefix", "link_suffix":
			case "export":
				if member.kind != .Procedure {return false, false, retained_uncovered_node(input, report)}
				if seen_export {
					if input.diagnostics == nil {return false, false, retained_uncovered_node(input, report)}
					if error := retained_attribute_diagnostic(input, entry_node.span, spelling, true, false); error != .None {
						return false, false, error
					}
					valid = false
				} else {
					seen_export = true
					exported, accepted, export_error := retained_foreign_export_attribute(input, name, entry_node, single, report)
					if export_error != .None {return false, false, export_error}
					is_export^ = exported
					if !accepted {valid = false}
				}
			case "static":
				if member.kind != .Variable {return false, false, retained_uncovered_node(input, report)}
				if seen_static {
					if input.diagnostics == nil {return false, false, retained_uncovered_node(input, report)}
					if error := retained_attribute_diagnostic(input, entry_node.span, spelling, true, false); error != .None {
						return false, false, error
					}
					valid = false
				} else {
					seen_static = true
					is_static^ = true
					if !single {
						value, value_error := syntax.next_sibling(input.tree, name)
						if value_error != .None {return false, false, .Invalid_Value}
						if value != 0 {
							if input.diagnostics == nil {return false, false, retained_uncovered_node(input, report)}
							if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
								code = "SEM070", severity = .Error, primary = entry_node.span,
								message = "'static' does not have any parameters",
							}); error != .None {return false, false, error}
							valid = false
						}
					}
				}
			case "private":
				if private && block.private && (block.file_private || !file_private) {
					if input.diagnostics == nil {return false, false, retained_uncovered_node(input, report)}
					if error := retained_attribute_diagnostic(input, entry_node.span, spelling, true, false); error != .None {
						return false, false, error
					}
					valid = false
				}
			case "tag":
				if seen_tag {
					if input.diagnostics == nil {return false, false, retained_uncovered_node(input, report)}
					if error := retained_attribute_diagnostic(input, entry_node.span, spelling, true, false); error != .None {
						return false, false, error
					}
					valid = false
				} else {
					seen_tag = true
					accepted, tag_error := retained_constant_tag(input, report, name, entry_node.span, single)
					if tag_error != .None {return false, false, tag_error}
					if !accepted {valid = false}
				}
			case "require_results":
				if member.kind != .Procedure {return false, false, retained_uncovered_node(input, report)}
				if seen_require {
					if input.diagnostics == nil {return false, false, retained_uncovered_node(input, report)}
					if error := retained_attribute_diagnostic(input, entry_node.span, spelling, true, false); error != .None {
						return false, false, error
					}
					valid = false
				} else {
					seen_require = true
					local_require_results^ = true
					require_results = true
					if !single {
						value, value_error := syntax.next_sibling(input.tree, name)
						if value_error != .None {return false, false, .Invalid_Value}
						if value != 0 {
							if input.diagnostics == nil {return false, false, retained_uncovered_node(input, report)}
							if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
								code = "SEM070", severity = .Error, primary = entry_node.span,
								message = "Expected no value for 'require_results'",
							}); error != .None {return false, false, error}
							valid = false
						}
					}
				}
			case "thread_local":
				if member.kind != .Variable {return false, false, retained_uncovered_node(input, report)}
			case "deferred_none", "deferred_in", "deferred_out", "deferred_in_out",
			     "deferred_in_by_ptr", "deferred_out_by_ptr", "deferred_in_out_by_ptr":
				if member.kind != .Procedure || deferred_kind^ != .None {
					return false, false, retained_uncovered_node(input, report)
				}
				target, target_error := retained_foreign_deferred_attribute(input, name, single, report)
				if target_error != .None {return false, false, target_error}
				deferred_procedure^ = target
				switch spelling {
				case "deferred_none": deferred_kind^ = .No_Arguments
				case "deferred_in": deferred_kind^ = .Inputs
				case "deferred_out": deferred_kind^ = .Outputs
				case "deferred_in_out": deferred_kind^ = .Inputs_And_Outputs
				case "deferred_in_by_ptr": deferred_kind^ = .Inputs_By_Pointer
				case "deferred_out_by_ptr": deferred_kind^ = .Outputs_By_Pointer
				case "deferred_in_out_by_ptr": deferred_kind^ = .Inputs_And_Outputs_By_Pointer
				}
			case:
				blocked := input
				blocked.node = entry
				return false, false, retained_uncovered_node(blocked, report)
			}
			if single {break}
			entry, entry_error = syntax.next_sibling(input.tree, entry)
			if entry_error != .None {return false, false, .Invalid_Value}
		}
		group, group_error = syntax.next_sibling(input.tree, group)
		if group_error != .None {return false, false, .Invalid_Value}
	}
	return require_results, valid, .None
}
