package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
Retained_Global_Procedure :: struct {
	owner: Symbol_ID,
	file: source.File_ID,
	expression, body: syntax.Node_ID,
	signature: Type_ID,
}

@(private="package")
retained_expr_global_procedure :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	if !data.global_procedures_enabled || input.control_flow != nil || input.enclosing_procedure != 0 ||
	   input.retention_owner == 0 || input.foreign_syntax {
		return retained_expr_uncovered(input, report)
	}
	entry, found, entry_error := retained_generic_declaration(data, input.retention_owner)
	if entry_error != .None {return {}, entry_error}
	if !found || !entry.variable || entry.state != .Resolving || entry.declaring_scope != entry.file_scope ||
	   entry.file_scope != input.scope {
		return retained_expr_uncovered(input, report)
	}
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None || node.span.file != entry.collected.file {return {}, .Invalid_Value}
	for procedure in data.global_procedures {
		if procedure.owner == input.retention_owner && procedure.expression == input.node && procedure.file == node.span.file {
			return {mode = .Value, type = procedure.signature, provenance = {input.node, node.span}}, .None
		}
	}
	signature_node, signature_node_error := syntax.first_child(input.tree, input.node)
	if signature_node_error != .None || signature_node == 0 {return {}, .Invalid_Value}
	part, part_error := syntax.first_child(input.tree, signature_node)
	if part_error != .None {return {}, .Invalid_Value}
	for part != 0 {
		part_node, part_node_error := syntax.node(input.tree, part)
		if part_node_error != .None {return {}, .Invalid_Value}
		if part_node.kind == .Procedure_Tag_List {return retained_expr_uncovered(input, report)}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return {}, .Invalid_Value}
	}
	signature, body, signature_error := retained_prepare_procedure_literal_signature(input, report)
	if signature_error != .None {return {}, signature_error}
	if data.global_procedures == nil {
		procedures, allocation_error := make([dynamic]Retained_Global_Procedure, 0, 0, data.allocator)
		if allocation_error != nil {return {}, .Allocation_Failed}
		data.global_procedures = procedures
	}
	if len(data.global_procedures) == max(int) {return {}, .Too_Large}
	if append(&data.global_procedures, Retained_Global_Procedure{
		owner = input.retention_owner, file = node.span.file,
		expression = input.node, body = body, signature = signature,
	}) != 1 {return {}, .Allocation_Failed}
	return {mode = .Value, type = signature, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_expr_procedure :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	if input.lexical_body == nil {return retained_expr_global_procedure(input, report)}
	if input.lexical_body == nil || input.control_flow == nil || input.retention_owner == 0 ||
	   input.enclosing_procedure == 0 || input.foreign_syntax {
		return retained_expr_uncovered(input, report)
	}
	parent := (^Retained_Lexical_Body_Data)(input.lexical_body)
	if node.parent == 0 {return {}, .Invalid_Value}
	for entry in parent.procedures {
		if entry.owner != input.retention_owner || entry.expression != input.node {continue}
		return {mode = .Value, type = entry.signature, provenance = {input.node, node.span}}, .None
	}
	data := (^Retained_Checker_Data)(input.checker)
	cold := Retained_Cold_Policy.Unknown
	require_results := false
	entry, found, entry_error := retained_generic_declaration(data, input.retention_owner)
	if entry_error != .None {return {}, entry_error}
	if found && entry.declaring_scope == input.scope && entry.state == .Resolving {
		declaration, declaration_error := syntax.node(input.tree, entry.collected.declaration)
		if declaration_error != .None || declaration.parent == 0 {return {}, .Invalid_Value}
		outer, outer_error := syntax.node(input.tree, declaration.parent)
		if outer_error != .None {return {}, .Invalid_Value}
		if outer.kind == .Attributed_Declaration {
			type_node := syntax.Node_ID(0)
			value, value_error := retained_declaration_value_node(input, entry.collected, &type_node, report)
			if value_error != .None {return {}, value_error}
			procedure, _, procedure_error := retained_procedure_value(input, value, report)
			if procedure_error != .None {return {}, procedure_error}
			if type_node != 0 || procedure != input.node {return retained_expr_uncovered(input, report)}
			attribute_error: Error
			require_results, attribute_error = retained_procedure_attributes(
				input, entry.collected.declaration, true, report, cold = &cold,
			)
			if attribute_error != .None {return {}, attribute_error}
		}
	}
	signature, body, signature_error := retained_prepare_procedure_literal_signature(input, report, allow_bodyless = true)
	if signature_error != .None {return {}, signature_error}
	if body == 0 {
		if !found || entry.declaring_scope != input.scope || entry.state != .Resolving || input.diagnostics == nil {
			return retained_expr_uncovered(input, report)
		}
		type_node := syntax.Node_ID(0)
		value, value_error := retained_declaration_value_node(input, entry.collected, &type_node, report)
		if value_error != .None {return {}, value_error}
		procedure, _, procedure_error := retained_procedure_value(input, value, report)
		if procedure_error != .None {return {}, procedure_error}
		if type_node != 0 || procedure != input.node {return retained_expr_uncovered(input, report)}
		span, span_error := symbol_span(data.artifact, input.retention_owner)
		if span_error != .None {return {}, span_error}
		point := source.Span{span.file, span.start, span.start}
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM070", severity = .Error, primary = point,
			message = "Only a foreign procedure cannot have a body",
		}); diagnostic_error != .None {return {}, diagnostic_error}
	}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if signature == 0 || u64(signature) > u64(len(artifact.types)) {return {}, .Invalid_Type}
	if require_results {
		if requirement_error := retained_apply_require_results(input, signature, report); requirement_error != .None {
			return {}, requirement_error
		}
	}
	if cold != .Unknown {
		if cold_error := retained_record_cold(input.checker, input.retention_owner, cold); cold_error != .None {
			return {}, cold_error
		}
	}
	scope := Scope_ID(0)
	if body != 0 {
		scope_error: Error
		scope, scope_error = artifact_scope(data.artifact, input.scope, .Nested)
		if scope_error != .None {return {}, scope_error}
		if binding_error := retained_body_bind_signature(input, signature, scope); binding_error != .None {
			return {}, binding_error
		}
	}
	if parent.procedures == nil {
		entries, allocation_error := make([dynamic]Retained_Lexical_Procedure, 0, 0, input.scratch)
		if allocation_error != nil {return {}, .Allocation_Failed}
		parent.procedures = entries
	}
	if len(parent.procedures) == max(int) {return {}, .Too_Large}
	if reserve(&parent.procedures, len(parent.procedures) + 1) != nil {return {}, .Allocation_Failed}
	append(&parent.procedures, Retained_Lexical_Procedure{
		owner = input.retention_owner, expression = input.node, body = body, signature = signature,
		scope = scope, input = input, requires_clean = input.expected_type != 0,
	})
	return {mode = .Value, type = signature, provenance = {input.node, node.span}}, .None
}

@(private="package", require_results)
retained_prepare_procedure_parts :: proc(input: Retained_Check_Input, list: syntax.Node_ID, results: bool, report: ^Uncovered_Report) -> Error {
	part, part_error := syntax.first_child(input.tree, list)
	if part_error != .None {return .Invalid_Value}
	for part != 0 {
		info, info_error := retained_proc_part_type(input, part, results, report)
		if info_error != .None {return info_error}
		if info.no_broadcast {
			uncovered := input
			uncovered.node = part
			return retained_uncovered_node(uncovered, report)
		}
		if info.c_vararg {return retained_uncovered_node(input, report)}
		if info.any_int && info.type_node != 0 {
			polymorphic, polymorphic_error := retained_generic_call_polymorphic_count(input, info.type_node)
			if polymorphic_error != .None {return polymorphic_error}
			if polymorphic != 0 || len(input.polymorphic_bindings) != 0 {
				valid, valid_error := retained_generic_concrete_any_int(input, info.type_node)
				if valid_error != .None {return valid_error}
				if !valid {return retained_uncovered_node(input, report)}
			}
		}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return .Invalid_Value}
	}
	return .None
}

@(private="package", require_results)
retained_prepare_procedure_signature :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, polymorphic_scope := Scope_ID(0)) -> (Type_ID, syntax.Node_ID, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return 0, 0, error}
	if node.kind != .Procedure_Expression || input.retention_owner == 0 ||
	   input.enclosing_procedure != 0 || input.foreign_syntax {
		return 0, 0, retained_uncovered_node(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	entry, found, entry_error := retained_generic_declaration(data, input.retention_owner)
	if entry_error != .None {return 0, 0, entry_error}
	if !found || entry.file_scope != input.scope || entry.declaring_scope != input.scope ||
	   entry.collected.file != node.span.file || entry.collected.value_index != 0 {
		return 0, 0, retained_uncovered_node(input, report)
	}
	owner_kind, owner_error := symbol_kind(data.artifact, input.retention_owner)
	if owner_error != .None {return 0, 0, owner_error}
	if owner_kind != .Procedure {return 0, 0, retained_uncovered_node(input, report)}
	matching_file := false
	for file in input.declaration_files {
		if file.file != entry.collected.file {continue}
		if matching_file {return 0, 0, .Invalid_Value}
		if file.scope != input.scope || file.tree != input.tree || file.snapshot != input.snapshot {
			return 0, 0, retained_uncovered_node(input, report)
		}
		matching_file = true
	}
	if !matching_file {return 0, 0, retained_uncovered_node(input, report)}
	declaration, declaration_error := syntax.node(input.tree, entry.collected.declaration)
	if declaration_error != .None {return 0, 0, .Invalid_Value}
	if declaration.kind != .Value_Declaration {
		return 0, 0, retained_uncovered_node(input, report)
	}
	disabled_init_fini := false
	require_results := false
	disabled_false := false
	lifecycle := Retention_Root_Reason.Invalid
	deferred: Retained_Deferred_Procedure
	link: Retained_Procedure_Link
	instrumentation := Retained_Instrumentation_Policy.Default
	optimization := Retained_Procedure_Optimization_Mode.Default
	cold := Retained_Cold_Policy.Unknown
	deprecation := Exact_ID(0)
	features: Retained_Procedure_Features
	no_sanitize := u8(0)
	if declaration.parent != 1 {
		if input.options.disable_init_fini && input.diagnostics != nil && polymorphic_scope == 0 {
			attribute_error: Error
			disabled_init_fini, attribute_error = retained_single_init_fini_attribute(input, entry.collected.declaration, declaration)
			if attribute_error != .None {return 0, 0, attribute_error}
		}
		if !disabled_init_fini {
			attribute_error: Error
			require_results, attribute_error = retained_procedure_attributes(input, entry.collected.declaration, entry.conditional_selected, report, &disabled_false, &lifecycle, &deferred, &link, &instrumentation, &optimization, &features, &no_sanitize, &cold, &deprecation)
			if attribute_error != .None {return 0, 0, attribute_error}
		}
	}
	if instrumentation == .Default {
		file_disabled := false
		_, supported, file_policy_error := retained_body_using_policy(input, &file_disabled)
		if file_policy_error != .None {return 0, 0, file_policy_error}
		if supported && file_disabled {instrumentation = .Disabled}
	}
	name, name_error := syntax.first_child(input.tree, entry.collected.declaration)
	if name_error != .None || name == 0 {return 0, 0, .Invalid_Value}
	name_node, name_node_error := syntax.node(input.tree, name)
	region, region_error := syntax.next_sibling(input.tree, name)
	if name_node_error != .None || region_error != .None || region == 0 {return 0, 0, .Invalid_Value}
	region_node, region_node_error := syntax.node(input.tree, region)
	after_region, after_region_error := syntax.next_sibling(input.tree, region)
	if region_node_error != .None || after_region_error != .None {return 0, 0, .Invalid_Value}
	if name_node.kind != .Name || region_node.kind != .Value_Region || after_region != 0 {
		return 0, 0, retained_uncovered_node(input, report)
	}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || name_node.span.end < name_node.span.start ||
	   name_node.span.end > u64(len(view.text)) {return 0, 0, .Invalid_Value}
	owner_name, owner_name_error := symbol_name(data.artifact, input.retention_owner)
	if owner_name_error != .None {return 0, 0, owner_name_error}
	if owner_name != view.text[int(name_node.span.start):int(name_node.span.end)] {
		return 0, 0, retained_uncovered_node(input, report)
	}
	type_node := syntax.Node_ID(0)
	value, value_error := retained_declaration_value_node(input, entry.collected, &type_node, report)
	if value_error != .None {return 0, 0, value_error}
	inline_policy: Retained_Procedure_Inline_Policy
	value, inline_policy, value_error = retained_procedure_value(input, value, report)
	if value_error != .None {return 0, 0, value_error}
	if value != input.node || type_node != 0 {return 0, 0, retained_uncovered_node(input, report)}
	if polymorphic_scope != 0 {
		if lifecycle != .Invalid || deferred.kind != .None || link.seen_name || link.seen_prefix ||
		   link.seen_suffix || link.seen_linkage || link.seen_require || link.seen_export ||
		   instrumentation != .Default || optimization != .Default || no_sanitize != 0 || deprecation != 0 {
			return 0, 0, retained_uncovered_node(input, report)
		}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return 0, 0, artifact_error}
		if u64(polymorphic_scope) > u64(len(artifact.scopes)) {return 0, 0, .Invalid_Scope}
		scope := artifact.scopes[int(polymorphic_scope) - 1]
		if scope.kind != .Block || scope.parent != input.scope {return 0, 0, .Invalid_Scope}
		nested := input
		nested.scope = polymorphic_scope
		signature, body, signature_error := retained_prepare_procedure_literal_signature(nested, report)
		if signature_error != .None {return 0, 0, signature_error}
		if features.required != 0 || features.enabled != 0 {
			required, enabled := "", ""
			if features.required != 0 {required = data.values[int(features.required) - 1].value.string_value}
			if features.enabled != 0 {enabled = data.values[int(features.enabled) - 1].value.string_value}
			if feature_error := retained_proc_set_target_features(data.artifact, signature, required, enabled); feature_error != .None {
				return 0, 0, feature_error
			}
		}
		if disabled_error := retained_false_disabled_signature(input, signature, disabled_false, report); disabled_error != .None {
			return 0, 0, disabled_error
		}
		if require_results {
			if requirement_error := retained_apply_require_results(input, signature, report); requirement_error != .None {
				return 0, 0, requirement_error
			}
		}
		if policy_error := retained_record_procedure_inline_policy(input.checker, input.retention_owner, inline_policy); policy_error != .None {
			return 0, 0, policy_error
		}
		if cold != .Unknown {
			if cold_error := retained_record_cold(input.checker, input.retention_owner, cold); cold_error != .None {
				return 0, 0, cold_error
			}
		}
		return signature, body, .None
	}
	signature, body, signature_error := retained_prepare_procedure_literal_signature(input, report)
	if signature_error != .None {return 0, 0, signature_error}
	if features.required != 0 || features.enabled != 0 {
		required, enabled := "", ""
		if features.required != 0 {required = data.values[int(features.required) - 1].value.string_value}
		if features.enabled != 0 {enabled = data.values[int(features.enabled) - 1].value.string_value}
		if feature_error := retained_proc_set_target_features(data.artifact, signature, required, enabled); feature_error != .None {
			return 0, 0, feature_error
		}
	}
	if optimization == .None && inline_policy == .Force_Inline {
		if input.diagnostics == nil {return 0, 0, retained_uncovered_node(input, report)}
		point := source.Span{name_node.span.file, name_node.span.start, name_node.span.start}
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM_OPTIMIZATION", severity = .Error, primary = point,
			message = "#force_inline cannot be used in conjunction with the attribute 'optimization_mode' with neither \"none\" nor \"minimal\"",
		}); diagnostic_error != .None {return 0, 0, diagnostic_error}
		return signature, body, .None
	}
	if optimization != .Default {
		if optimization_error := retained_record_optimization(input.checker, input.retention_owner, optimization); optimization_error != .None {
			return 0, 0, optimization_error
		}
		if cold != .Unknown {
			if cold_error := retained_record_cold(input.checker, input.retention_owner, cold); cold_error != .None {
				return 0, 0, cold_error
			}
		}
	}
	if lifecycle != .Invalid {
		if lifecycle_error := retained_record_lifecycle_root(input, signature, lifecycle, report); lifecycle_error != .None {
			return 0, 0, lifecycle_error
		}
	}
	if deferred.kind != .None {
		if deferred_error := retained_check_foreign_deferred(input, deferred.owner, signature, deferred.target, deferred.kind, report); deferred_error != .None {
			return 0, 0, deferred_error
		}
		if record_error := retained_record_deferred_procedure(input, signature, deferred); record_error != .None {
			return 0, 0, record_error
		}
	}
	if link.seen_name || link.seen_prefix || link.seen_suffix || link.seen_linkage || link.seen_require || link.seen_export {
		if link_error := retained_record_procedure_link(input, signature, link, report); link_error != .None {
			return 0, 0, link_error
		}
		if link.required {inline_policy = .Force_No_Inline}
	}
	if instrumentation != .Default || no_sanitize != 0 {
		if instrumentation_error := retained_record_instrumentation(input.checker, input.retention_owner, instrumentation, no_sanitize); instrumentation_error != .None {
			return 0, 0, instrumentation_error
		}
	}
	if disabled_error := retained_false_disabled_signature(input, signature, disabled_false, report); disabled_error != .None {
		return 0, 0, disabled_error
	}
	if require_results {
		if requirement_error := retained_apply_require_results(input, signature, report); requirement_error != .None {
			return 0, 0, requirement_error
		}
	}
	if disabled_init_fini {
		finding := diagnostic.Message{
			code = "SEM112", severity = .Error, primary = name_node.span,
			message = "@(init) and @(fini) have been disabled with '-disable-init-fini'",
		}
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {
			return 0, 0, diagnostic_error
		}
	}
	if policy_error := retained_record_procedure_inline_policy(input.checker, input.retention_owner, inline_policy); policy_error != .None {
		return 0, 0, policy_error
	}
	if deprecation != 0 {
		if deprecation_error := retained_record_procedure_deprecation(input.checker, input.retention_owner, deprecation); deprecation_error != .None {
			return 0, 0, deprecation_error
		}
	}
	return signature, body, .None
}

@(private="package", require_results)
retained_prepare_procedure_literal_signature :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, allow_bodyless := false) -> (Type_ID, syntax.Node_ID, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return 0, 0, error}
	if node.kind != .Procedure_Expression {return 0, 0, retained_uncovered_node(input, report)}
	signature, signature_error := syntax.first_child(input.tree, input.node)
	if signature_error != .None || signature == 0 {return 0, 0, .Invalid_Value}
	signature_node, signature_node_error := syntax.node(input.tree, signature)
	body, body_error := syntax.next_sibling(input.tree, signature)
	if signature_node_error != .None || body_error != .None || body == 0 {return 0, 0, .Invalid_Value}
	after_body, after_body_error := syntax.next_sibling(input.tree, body)
	if after_body_error != .None {return 0, 0, .Invalid_Value}
	if signature_node.kind != .Procedure_Type || after_body != 0 {
		return 0, 0, retained_uncovered_node(input, report)
	}
	body_node, body_node_error := syntax.node(input.tree, body)
	if body_node_error != .None {return 0, 0, .Invalid_Value}
	if body_node.kind == .Region {
		wrapped, wrapped_error := syntax.first_child(input.tree, body)
		if wrapped_error != .None || wrapped == 0 {return 0, 0, .Invalid_Value}
		after_wrapped, after_wrapped_error := syntax.next_sibling(input.tree, wrapped)
		if after_wrapped_error != .None {return 0, 0, .Invalid_Value}
		if after_wrapped != 0 {return 0, 0, retained_uncovered_node(input, report)}
		body = wrapped
		body_node, body_node_error = syntax.node(input.tree, body)
		if body_node_error != .None {return 0, 0, .Invalid_Value}
	}
	if body_node.kind != .Block_Statement {
		if !allow_bodyless || body_node.kind != .Operator || body_node.tokens.end != body_node.tokens.start + 1 {
			return 0, 0, retained_uncovered_node(input, report)
		}
		marker, marker_error := syntax.token(input.tree, body_node.tokens.start)
		if marker_error != .None {return 0, 0, .Invalid_Value}
		if marker.kind != .Undefined || marker.span != body_node.span {
			return 0, 0, retained_uncovered_node(input, report)
		}
		body = 0
	}

	operator, operator_error := syntax.first_child(input.tree, signature)
	if operator_error != .None || operator == 0 {return 0, 0, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	parameters, parameters_error := syntax.next_sibling(input.tree, operator)
	if operator_node_error != .None || parameters_error != .None || parameters == 0 {return 0, 0, .Invalid_Value}
	if operator_node.kind != .Operator || u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return 0, 0, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_Proc || token.span != operator_node.span {return 0, 0, .Invalid_Value}
	parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
	if parameters_node_error != .None {return 0, 0, .Invalid_Value}
	if parameters_node.kind == .Calling_Convention {
		parameters, parameters_error = syntax.next_sibling(input.tree, parameters)
		if parameters_error != .None || parameters == 0 {return 0, 0, .Invalid_Value}
		parameters_node, parameters_node_error = syntax.node(input.tree, parameters)
		if parameters_node_error != .None {return 0, 0, .Invalid_Value}
	}
	if parameters_node.kind != .Parameter_List {return 0, 0, retained_uncovered_node(input, report)}
	if parts_error := retained_prepare_procedure_parts(input, parameters, false, report); parts_error != .None {
		return 0, 0, parts_error
	}
	arrow, arrow_error := syntax.next_sibling(input.tree, parameters)
	if arrow_error != .None {return 0, 0, .Invalid_Value}
	if arrow != 0 {
		arrow_node, arrow_node_error := syntax.node(input.tree, arrow)
		if arrow_node_error != .None {return 0, 0, .Invalid_Value}
		if arrow_node.kind == .Operator {
			if u64(arrow_node.tokens.end) != u64(arrow_node.tokens.start) + 1 {return 0, 0, .Invalid_Value}
			arrow_token, arrow_token_error := syntax.token(input.tree, arrow_node.tokens.start)
			if arrow_token_error != .None {return 0, 0, .Invalid_Value}
			if arrow_token.kind != .Arrow || arrow_token.span != arrow_node.span {
				return 0, 0, retained_uncovered_node(input, report)
			}
			results, results_error := syntax.next_sibling(input.tree, arrow)
			if results_error != .None || results == 0 {return 0, 0, .Invalid_Value}
			results_node, results_node_error := syntax.node(input.tree, results)
			after_results, after_results_error := syntax.next_sibling(input.tree, results)
			if results_node_error != .None || after_results_error != .None {return 0, 0, .Invalid_Value}
			if results_node.kind != .Result_List {return 0, 0, retained_uncovered_node(input, report)}
			first_result, first_result_error := syntax.first_child(input.tree, results)
			if first_result_error != .None {return 0, 0, .Invalid_Value}
			if first_result == 0 {return 0, 0, retained_uncovered_node(input, report)}
			first_node, first_node_error := syntax.node(input.tree, first_result)
			if first_node_error != .None {return 0, 0, .Invalid_Value}
			diverging := false
			if first_node.kind == .Operator && first_node.tokens.end == first_node.tokens.start + 1 {
				marker, marker_error := syntax.token(input.tree, first_node.tokens.start)
				after_marker, after_marker_error := syntax.next_sibling(input.tree, first_result)
				if marker_error != .None || after_marker_error != .None {return 0, 0, .Invalid_Value}
				diverging = marker.kind == .Not && marker.span == first_node.span && after_marker == 0
			}
			if !diverging {
				if parts_error := retained_prepare_procedure_parts(input, results, true, report); parts_error != .None {
					return 0, 0, parts_error
				}
			}
			arrow = after_results
		}
		if arrow != 0 {
			clause, clause_error := syntax.node(input.tree, arrow)
			after_clause, after_clause_error := syntax.next_sibling(input.tree, arrow)
			if clause_error != .None || after_clause_error != .None {return 0, 0, .Invalid_Value}
			if clause.kind == .Where_Clause {
				if len(input.polymorphic_bindings) == 0 || input.lexical_body != nil || input.enclosing_procedure != 0 {
					return 0, 0, retained_uncovered_node(input, report)
				}
				arrow = after_clause
			}
			if arrow != 0 {
				tags, tags_error := syntax.node(input.tree, arrow)
				after_tags, after_tags_error := syntax.next_sibling(input.tree, arrow)
				if tags_error != .None || after_tags_error != .None {return 0, 0, .Invalid_Value}
				if tags.kind != .Procedure_Tag_List || after_tags != 0 {
					return 0, 0, retained_uncovered_node(input, report)
				}
			}
		}
	}
	signature_input := input
	signature_input.node = signature
	signature_input.expected_type = 0
	type, type_error := retained_resolve_type(signature_input, report)
	if type_error != .None {return 0, 0, type_error}
	return type, body, .None
}
