package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package", require_results)
retained_procedure_attributes :: proc(input: Retained_Check_Input, declaration: syntax.Node_ID, selected: bool, report: ^Uncovered_Report, disabled_false: ^bool = nil, lifecycle: ^Retention_Root_Reason = nil, deferred: ^Retained_Deferred_Procedure = nil, link: ^Retained_Procedure_Link = nil, instrumentation: ^Retained_Instrumentation_Policy = nil, optimization: ^Retained_Procedure_Optimization_Mode = nil, features: ^Retained_Procedure_Features = nil, no_sanitize: ^u8 = nil, cold: ^Retained_Cold_Policy = nil, deprecation: ^Exact_ID = nil) -> (bool, Error) {
	node, error := syntax.node(input.tree, declaration)
	if error != .None || node.parent == 0 {return false, .Invalid_Value}
	parent, parent_error := syntax.node(input.tree, node.parent)
	if parent_error != .None {return false, .Invalid_Value}
	if selected && parent.kind == .Block_Statement {return false, .None}
	if parent.kind != .Attributed_Declaration || parent.parent != 1 && !selected {
		return false, retained_uncovered_node(input, report)
	}
	list, list_error := syntax.first_child(input.tree, node.parent)
	if list_error != .None || list == 0 {return false, .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	after, after_error := syntax.next_sibling(input.tree, list)
	if list_node_error != .None || list_node.kind != .Attribute_List ||
	   after_error != .None || after != declaration {return false, .Invalid_Value}
	after_declaration, declaration_error := syntax.next_sibling(input.tree, declaration)
	if declaration_error != .None || after_declaration != 0 {return false, .Invalid_Value}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return false, .Invalid_Value}
	builtin := false
	private, file_private, supported, visibility_error := retained_attributed_visibility(input.tree, list, view.text, input.text_reader, &builtin)
	if visibility_error == .Uncovered_Construct {return false, retained_uncovered_node(input, report)}
	if visibility_error != .None {return false, visibility_error}
	if !supported {return false, retained_uncovered_node(input, report)}
	if private {
		if check_error := retained_validate_collected_visibility(input, file_private, report); check_error != .None {
			return false, check_error
		}
	}
	if builtin {
		data := (^Retained_Checker_Data)(input.checker)
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return false, artifact_error}
		if input.runtime_scope == 0 || input.scope == 0 || u64(input.scope) > u64(len(artifact.scopes)) ||
		   artifact.scopes[int(input.scope) - 1].kind != .File ||
		   artifact.scopes[int(input.scope) - 1].parent != input.runtime_scope {
			return false, retained_uncovered_node(input, report)
		}
	}
	found, found_private, found_builtin, found_disabled, found_features := false, false, false, false, false
	found_lifecycle := Retention_Root_Reason.Invalid
	found_deferred: Retained_Deferred_Procedure
	found_deprecation := Exact_ID(0)
	nested_instrumentation := Retained_Instrumentation_Policy.Default
	effective_instrumentation := instrumentation
	if effective_instrumentation == nil && input.lexical_body != nil && input.enclosing_procedure != 0 {
		effective_instrumentation = &nested_instrumentation
	}
	group, group_error := syntax.first_child(input.tree, list)
	if group_error != .None {return false, .Invalid_Value}
	for group != 0 {
		group_node, group_node_error := syntax.node(input.tree, group)
		operator, operator_error := syntax.first_child(input.tree, group)
		if group_node_error != .None || group_node.kind != .Attribute_Group ||
		   operator_error != .None || operator == 0 {return false, .Invalid_Value}
		operator_node, operator_node_error := syntax.node(input.tree, operator)
		if operator_node_error != .None || operator_node.kind != .Operator ||
		   operator_node.tokens.end != operator_node.tokens.start + 1 {return false, .Invalid_Value}
		token, token_error := syntax.token(input.tree, operator_node.tokens.start)
		if token_error != .None || token.kind != .At || token.span != operator_node.span {return false, .Invalid_Value}
		contents, contents_error := syntax.next_sibling(input.tree, operator)
		if contents_error != .None || contents == 0 {return false, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, contents)
		if next_error != .None || next != 0 {return false, .Invalid_Value}
		contents_node, contents_node_error := syntax.node(input.tree, contents)
		if contents_node_error != .None {return false, .Invalid_Value}
		single := contents_node.kind == .Name
		item := contents
		if !single {
			if contents_node.kind != .Attribute_Argument_List {return false, retained_uncovered_node(input, report)}
			item, contents_error = syntax.first_child(input.tree, contents)
			if contents_error != .None {return false, .Invalid_Value}
		}
		for item != 0 {
			name := item
			value := syntax.Node_ID(0)
			if !single {
				item_node, item_error := syntax.node(input.tree, item)
				if item_error != .None || item_node.kind != .Attribute_Entry {return false, .Invalid_Value}
				name, item_error = syntax.first_child(input.tree, item)
				if item_error != .None || name == 0 {return false, .Invalid_Value}
				value_error: syntax.Error
				value, value_error = syntax.next_sibling(input.tree, name)
				if value_error != .None {return false, .Invalid_Value}
			}
			name_node, name_error := syntax.node(input.tree, name)
			if name_error != .None || name_node.kind != .Name || name_node.span.file != view.file ||
			   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
				return false, .Invalid_Value
			}
			if name_node.tokens.end != name_node.tokens.start + 1 {return false, .Invalid_Value}
			name_token, name_token_error := syntax.token(input.tree, name_node.tokens.start)
			if name_token_error != .None || name_token.kind != .Identifier || name_token.span != name_node.span {
				return false, .Invalid_Value
			}
			spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
			switch spelling {
			case "require_results":
				if found || value != 0 {return false, retained_uncovered_node(input, report)}
				found = true
			case "private":
				if found_private || !private {return false, retained_uncovered_node(input, report)}
				found_private = true
			case "builtin":
				if found_builtin || !builtin || value != 0 {return false, retained_uncovered_node(input, report)}
				found_builtin = true
			case "deprecated":
				if deprecation == nil || found_deprecation != 0 {return false, retained_uncovered_node(input, report)}
				exact, present, value_error := retained_foreign_import_attribute_value(input, name, single, report)
				if value_error != .None {return false, value_error}
				if !present {return false, retained_uncovered_node(input, report)}
				data := (^Retained_Checker_Data)(input.checker)
				value := data.values[int(exact) - 1].value
				if value.kind != .String || len(value.string_value) == 0 {return false, retained_uncovered_node(input, report)}
				found_deprecation = exact
			case "disabled":
				if disabled_false == nil || found_disabled {return false, retained_uncovered_node(input, report)}
				exact, present, value_error := retained_foreign_import_attribute_value(input, name, single, report)
				if value_error != .None {return false, value_error}
				if !present {return false, retained_uncovered_node(input, report)}
				data := (^Retained_Checker_Data)(input.checker)
				checked := data.values[int(exact) - 1].value
				if checked.kind != .Bool || checked.boolean {return false, retained_uncovered_node(input, report)}
				found_disabled = true
				disabled_false^ = true
			case "init", "fini":
				if lifecycle == nil || found_lifecycle != .Invalid || value != 0 {
					return false, retained_uncovered_node(input, report)
				}
				found_lifecycle = .Initialization if spelling == "init" else .Finalization
			case "deferred_none", "deferred_in", "deferred_out", "deferred_in_out",
			     "deferred_in_by_ptr", "deferred_out_by_ptr", "deferred_in_out_by_ptr":
				if deferred == nil || found_deferred.kind != .None {
					return false, retained_uncovered_node(input, report)
				}
				target, target_error := retained_foreign_deferred_attribute(input, name, single, report)
				if target_error != .None {return false, target_error}
				found_deferred.owner, found_deferred.target = input.retention_owner, target
				switch spelling {
				case "deferred_none": found_deferred.kind = .No_Arguments
				case "deferred_in": found_deferred.kind = .Inputs
				case "deferred_out": found_deferred.kind = .Outputs
				case "deferred_in_out": found_deferred.kind = .Inputs_And_Outputs
				case "deferred_in_by_ptr": found_deferred.kind = .Inputs_By_Pointer
				case "deferred_out_by_ptr": found_deferred.kind = .Outputs_By_Pointer
				case "deferred_in_out_by_ptr": found_deferred.kind = .Inputs_And_Outputs_By_Pointer
				}
			case "require", "export", "link_name", "link_prefix", "link_suffix", "linkage":
				if link_error := retained_procedure_link_attribute(input, name, single, spelling, link, report); link_error != .None {
					return false, link_error
				}
			case "no_instrumentation":
				if instrumentation_error := retained_instrumentation_attribute(input, name, single, effective_instrumentation, report); instrumentation_error != .None {
					return false, instrumentation_error
				}
			case "no_sanitize_address", "no_sanitize_memory", "no_sanitize_thread":
				if no_sanitize == nil {return false, retained_uncovered_node(input, report)}
				bit := u8(1)
				if spelling == "no_sanitize_memory" {bit = 2}
				if spelling == "no_sanitize_thread" {bit = 4}
				if no_sanitize^ & bit != 0 {return false, retained_uncovered_node(input, report)}
				if value != 0 {
					assign, assign_error := syntax.node(input.tree, value)
					argument, argument_error := syntax.next_sibling(input.tree, value)
					if assign_error != .None || assign.kind != .Operator || assign.tokens.end != assign.tokens.start + 1 ||
					   argument_error != .None || argument == 0 {return false, .Invalid_Value}
					assign_token, assign_token_error := syntax.token(input.tree, assign.tokens.start)
					if assign_token_error != .None || assign_token.kind != .Assign || assign_token.span != assign.span {return false, .Invalid_Value}
					argument_node, node_error := syntax.node(input.tree, argument)
					if node_error != .None {return false, .Invalid_Value}
					if argument_node.kind == .Value_Region {
						argument, argument_error = syntax.first_child(input.tree, argument)
						if argument_error != .None || argument == 0 {return false, .Invalid_Value}
						argument_node, node_error = syntax.node(input.tree, argument)
						after_argument, after_argument_error := syntax.next_sibling(input.tree, argument)
						if node_error != .None || after_argument_error != .None || after_argument != 0 {return false, .Invalid_Value}
					}
					if diagnostic_error := retained_foreign_import_attribute_message(
						input, argument_node.span, "'", spelling, "' expects no parameter", report,
					); diagnostic_error != .None {return false, diagnostic_error}
				}
				no_sanitize^ |= bit
			case "optimization_mode":
				if optimization_error := retained_optimization_attribute(input, name, single, optimization, report); optimization_error != .None {
					return false, optimization_error
				}
			case "cold":
				if cold == nil || cold^ != .Unknown {return false, retained_uncovered_node(input, report)}
				exact, present, value_error := retained_foreign_import_attribute_value(input, name, single, report)
				if value_error != .None {return false, value_error}
				cold^ = .Enabled
				if present {
					data := (^Retained_Checker_Data)(input.checker)
					checked := data.values[int(exact) - 1].value
					if checked.kind != .Bool {
						if input.diagnostics == nil {return false, retained_uncovered_node(input, report)}
						entry, entry_error := syntax.node(input.tree, item)
						if entry_error != .None {return false, .Invalid_Value}
						diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
							code = "SEM100", severity = .Error, primary = entry.span,
							message = "Expected a boolean value for 'cold' or no value whatsoever",
						})
						if diagnostic_error != .None {return false, diagnostic_error}
						cold^ = .Disabled
					} else if !checked.boolean {
						cold^ = .Disabled
					}
				}
			case "require_target_feature", "enable_target_feature":
				if features == nil {return false, retained_uncovered_node(input, report)}
				found_features = true
			case:
				return false, retained_uncovered_node(input, report)
			}
			if single {break}
			item, contents_error = syntax.next_sibling(input.tree, item)
			if contents_error != .None {return false, .Invalid_Value}
		}
		group, group_error = syntax.next_sibling(input.tree, group)
		if group_error != .None {return false, .Invalid_Value}
	}
	if found_lifecycle != .Invalid && (found || found_builtin || found_disabled || found_deferred.kind != .None) ||
	   found_deferred.kind != .None && (found || found_builtin || found_disabled) {
		return false, retained_uncovered_node(input, report)
	}
	if lifecycle != nil {lifecycle^ = found_lifecycle}
	if deferred != nil {deferred^ = found_deferred}
	if deprecation != nil {deprecation^ = found_deprecation}
	if found_features {
		feature_input := input
		feature_input.node = node.parent
		checked, valid, feature_error := retained_check_procedure_feature_attributes_internal(feature_input, input.target_feature_mode, report, true)
		if feature_error != .None {return false, feature_error}
		if checked.disabled || checked.enabled != 0 && (input.description.architecture == "wasm32" || input.description.architecture == "wasm64") {
			return false, retained_uncovered_node(input, report)
		}
		if valid {features^ = checked}
	}
	found_link := link != nil && (link.seen_name || link.seen_prefix || link.seen_suffix ||
	                              link.seen_linkage || link.seen_require || link.seen_export)
	if !found && !found_private && !found_builtin && !found_disabled &&
	   found_lifecycle == .Invalid && found_deferred.kind == .None && !found_link &&
	   (effective_instrumentation == nil || effective_instrumentation^ == .Default) &&
	   (optimization == nil || optimization^ == .Default) && !found_features &&
	   (no_sanitize == nil || no_sanitize^ == 0) && (cold == nil || cold^ == .Unknown) && found_deprecation == 0 {
		return false, retained_uncovered_node(input, report)
	}
	if nested_instrumentation != .Default {
		if record_error := retained_record_instrumentation(input.checker, input.retention_owner, nested_instrumentation); record_error != .None {
			return false, record_error
		}
	}
	return found, .None
}

@(private="package", require_results)
retained_record_lifecycle_root :: proc(input: Retained_Check_Input, signature: Type_ID, reason: Retention_Root_Reason, report: ^Uncovered_Report) -> Error {
	if reason != .Initialization && reason != .Finalization {return .Invalid_Kind}
	if input.options.disable_init_fini {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if input.retention_owner == 0 || u64(input.retention_owner) > u64(len(artifact.symbols)) {return .Invalid_Symbol}
	if signature == 0 || u64(signature) > u64(len(artifact.types)) {return .Invalid_Type}
	owner := artifact.symbols[int(input.retention_owner) - 1]
	info := artifact.types[int(signature) - 1]
	if owner.kind != .Procedure || owner.span.file == 0 || is_blank(member_name(artifact, owner)) ||
	   info.kind != .Proc || !info.retained_proc || info.retained_proc_invalid ||
	   info.retained_proc_variadic || info.retained_proc_diverging || info.retained_proc_optional {
		return retained_uncovered_node(input, report)
	}
	convention, convention_ok := conv_canonical(artifact, info.conv_off, info.conv_len)
	if !convention_ok {return .Invalid_Value}
	if convention != "contextless" {return retained_uncovered_node(input, report)}
	for member in artifact.symbols {
		if member.scope == info.params || member.scope == info.results {return retained_uncovered_node(input, report)}
	}
	return artifact_record_retention_root(data.artifact, {symbol = input.retention_owner, reason = reason, span = owner.span})
}

@(private="package", require_results)
retained_false_disabled_signature :: proc(input: Retained_Check_Input, signature: Type_ID, present: bool, report: ^Uncovered_Report) -> Error {
	if !present {return .None}
	count, count_error := proc_result_count((^Retained_Checker_Data)(input.checker).artifact, signature)
	if count_error != .None {return count_error}
	if count != 0 {return retained_uncovered_node(input, report)}
	return .None
}

@(private="package", require_results)
retained_apply_require_results :: proc(input: Retained_Check_Input, signature: Type_ID, report: ^Uncovered_Report) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return artifact_error}
	if signature == 0 || u64(signature) > u64(len(artifact.types)) ||
	   artifact.types[int(signature) - 1].kind != .Proc {return .Invalid_Type}
	count, count_error := proc_result_count(data.artifact, signature)
	if count_error != .None {return count_error}
	if count == 0 {
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		signature_node, signature_error := syntax.first_child(input.tree, input.node)
		if signature_error != .None || signature_node == 0 {return .Invalid_Value}
		node, node_error := syntax.node(input.tree, signature_node)
		if node_error != .None || node.kind != .Procedure_Type {return .Invalid_Value}
		if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM039", severity = .Error, primary = node.span,
			message = "'require_results' is not needed on a procedure with no results",
		}); error != .None {return error}
		artifact.types[int(signature) - 1].retained_proc_invalid = true
	} else {
		for previous in data.require_results_types {
			if previous == signature {return .None}
		}
		if len(data.require_results_types) == max(int) {return .Too_Large}
		if data.require_results_types == nil {
			items, allocation_error := make([dynamic]Type_ID, 0, 4, data.allocator)
			if allocation_error != nil || cap(items) < 4 {delete(items); return .Allocation_Failed}
			data.require_results_types = items
		}
		if reserve(&data.require_results_types, len(data.require_results_types) + 1) != nil {return .Allocation_Failed}
		append(&data.require_results_types, signature)
	}
	return .None
}

@(private="package")
retained_procedure_requires_results :: proc(checker: Retained_Checker, signature: Type_ID) -> bool {
	data := (^Retained_Checker_Data)(checker)
	for required in data.require_results_types {
		if required == signature {return true}
	}
	return false
}
