package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_call_diagnostics_clean :: proc(input: Retained_Check_Input, start: int) -> bool {
	if input.diagnostics == nil {return true}
	for finding in input.diagnostics.messages[start:input.diagnostics.message_count] {
		if finding.severity == .Error {return false}
	}
	return true
}

@(private="package")
retained_convert_call_argument :: proc(input: Retained_Check_Input, value: Retained_Operand, destination: Type_ID) -> (Retained_Operand, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	basic, basic_error := retained_basic_info(checker.artifact, value.type)
	if basic_error == .Invalid_Kind {return value, .None}
	if basic_error != .None {return {}, basic_error}
	if basic.untyped == .Nil {
		if value.mode != .Value || value.exact != 0 {return {}, .Invalid_Kind}
		artifact, artifact_error := artifact_data(checker.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, destination, &path, 0) {return {}, .Invalid_Kind}
		nilable, nil_error := retained_nilable(checker.artifact, destination)
		if nil_error != .None {return {}, nil_error}
		if !nilable {return {}, .Invalid_Kind}
		converted := value
		converted.type = destination
		return converted, .None
	}
	if basic.untyped != .Invalid {return retained_convert_to_typed(input, value, destination)}
	return value, .None
}

@(private="package")
retained_call_argument_matches :: proc(input: Retained_Check_Input, value: Retained_Operand, destination: Type_ID, any_int: bool) -> (bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	equal, error := types_equal(checker.artifact, value.type, destination)
	if error != .None || equal {return equal, error}
	source, underlying_error := retained_underlying_type(checker.artifact, value.type)
	if underlying_error == .Invalid_Kind || underlying_error == .Unresolved {return false, .None}
	if underlying_error != .None {return false, underlying_error}
	source_info, source_info_error := type_info(checker.artifact, source)
	if source_info_error != .None {return false, source_info_error}
	if source_info.kind == .Pointer || source_info.kind == .Multi_Pointer ||
	   retained_legacy_basic(source_info) == .Rawptr {
		target, target_error := type_identity(checker.artifact, destination)
		if target_error != .None {return false, target_error}
		target_info, target_info_error := type_info(checker.artifact, target)
		if target_info_error != .None {return false, target_info_error}
		if target_info.kind == .Raw_Pointer ||
		   target_info.kind == .Basic && target_info.basic.typed == .Rawptr {
			relation, relation_error := retained_type_assignment_relation(checker.artifact, value.type, destination)
			if relation_error == .Uncovered_Construct {return false, .None}
			if relation_error != .None {return false, relation_error}
			return relation.kind == .Pointer_To_Raw, .None
		}
	}
	if !any_int {return false, .None}
	target, target_error := retained_underlying_type(checker.artifact, destination)
	if target_error != .None {return false, target_error}
	info, info_error := type_info(checker.artifact, target)
	if info_error != .None {return false, info_error}
	if info.kind == .Enum {return false, .None}
	valid_target, valid_error := is_any_int_parameter_type(checker.artifact, destination)
	if valid_error != .None || !valid_target {return false, valid_error}
	valid_source, source_error := is_any_int_parameter_type(checker.artifact, value.type)
	if source_error != .None || !valid_source {return false, source_error}
	if value.mode != .Constant {return true, .None}
	if value.exact == 0 || u64(value.exact) > u64(len(checker.values)) {return false, .None}
	exact := checker.values[int(value.exact) - 1].value
	if exact.kind != .Integer {return false, .None}
	destination_exact, destination_error := retained_exact_destination(input.description, retained_legacy_basic(info))
	if destination_error == .Invalid_Kind {return false, .None}
	if destination_error != .None {return false, destination_error}
	_, conversion_error := retained_convert_exact(input, exact, destination_exact, false)
	if conversion_error == .Invalid_Kind || conversion_error == .Invalid_Value ||
	   conversion_error == .Overflow || conversion_error == .Truncates {return false, .None}
	return conversion_error == .None, conversion_error
}

@(private="package")
retained_fixed_call_argument_matches :: proc(input: Retained_Check_Input, value: Retained_Operand, destination: Type_ID, any_int: bool) -> (bool, Error) {
	matched, error := retained_call_argument_matches(input, value, destination, any_int)
	if error != .None || matched {return matched, error}
	checker := (^Retained_Checker_Data)(input.checker)
	source, source_error := retained_underlying_type(checker.artifact, value.type)
	target, target_error := retained_underlying_type(checker.artifact, destination)
	if source_error == .Invalid_Kind || source_error == .Unresolved ||
	   target_error == .Invalid_Kind || target_error == .Unresolved {return false, .None}
	if source_error != .None {return false, source_error}
	if target_error != .None {return false, target_error}
	source_info, source_info_error := type_info(checker.artifact, source)
	target_info, target_info_error := type_info(checker.artifact, target)
	if source_info_error != .None {return false, source_info_error}
	if target_info_error != .None {return false, target_info_error}
	if (source_info.kind == .Pointer || source_info.kind == .Multi_Pointer) &&
	   (target_info.kind == .Pointer || target_info.kind == .Multi_Pointer) &&
	   source_info.kind != target_info.kind {
		artifact, artifact_error := artifact_data(checker.artifact)
		if artifact_error != .None {return false, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, value.type, &path, 0) ||
		   !retained_type_proven(artifact, destination, &path, 0) {return false, .None}
		assignable, assign_error := retained_is_assignable_to(input, value, destination, false)
		if assign_error == .Invalid_Kind {return false, .None}
		return assignable, assign_error
	}
	if source_info.kind == .Basic && target_info.kind == .Basic &&
	   source_info.basic.untyped == .Invalid && target_info.basic.untyped == .Invalid {
		#partial switch target_info.basic.typed {
		case .Complex32, .Complex64, .Complex128, .Quaternion64, .Quaternion128, .Quaternion256:
			assignable, assign_error := retained_is_assignable_to(input, value, destination, false)
			if assign_error == .Invalid_Kind {return false, .None}
			return assignable, assign_error
		}
	}
	return false, .None
}

@(private="package")
retained_named_call_argument :: proc(input: Retained_Check_Input, id: syntax.Node_ID) -> (string, syntax.Node_ID, Error) {
	name_id, name_error := syntax.first_child(input.tree, id)
	if name_error != .None || name_id == 0 {return "", 0, .Invalid_Value}
	operator_id, operator_error := syntax.next_sibling(input.tree, name_id)
	if operator_error != .None || operator_id == 0 {return "", 0, .Invalid_Value}
	value_id, value_error := syntax.next_sibling(input.tree, operator_id)
	if value_error != .None || value_id == 0 {return "", 0, .Invalid_Value}
	after_value, after_error := syntax.next_sibling(input.tree, value_id)
	name_node, name_node_error := syntax.node(input.tree, name_id)
	operator, operator_node_error := syntax.node(input.tree, operator_id)
	view, view_error := source.view(input.snapshot)
	if after_error != .None || after_value != 0 || name_node_error != .None ||
	   operator_node_error != .None || view_error != .None {return "", 0, .Invalid_Value}
	if name_node.kind != .Identifier_Expression || operator.kind != .Operator ||
	   u64(operator.tokens.end) != u64(operator.tokens.start) + 1 ||
	   name_node.span.file != view.file || name_node.span.end < name_node.span.start ||
	   name_node.span.end > u64(len(view.text)) {
		return "", 0, .Uncovered_Construct
	}
	token, token_error := syntax.token(input.tree, operator.tokens.start)
	if token_error != .None || token.span != operator.span || token.kind != .Assign {
		return "", 0, .Invalid_Value
	}
	return view.text[int(name_node.span.start):int(name_node.span.end)], value_id, .None
}

@(private="package")
retained_spread_call_argument :: proc(input: Retained_Check_Input, id: syntax.Node_ID) -> (syntax.Node_ID, Error) {
	marker, marker_error := syntax.first_child(input.tree, id)
	if marker_error != .None || marker == 0 {return 0, .Invalid_Value}
	value, value_error := syntax.next_sibling(input.tree, marker)
	if value_error != .None || value == 0 {return 0, .Invalid_Value}
	after, after_error := syntax.next_sibling(input.tree, value)
	marker_node, node_error := syntax.node(input.tree, marker)
	if after_error != .None || after != 0 || node_error != .None ||
	   marker_node.kind != .Operator || u64(marker_node.tokens.end) != u64(marker_node.tokens.start) + 1 {
		return 0, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, marker_node.tokens.start)
	if token_error != .None || token.kind != .Range || token.span != marker_node.span {return 0, .Invalid_Value}
	return value, .None
}

@(private="package")
retained_expr_call :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	return retained_expr_call_with_inline_policy(input, report, .Default)
}

@(private="package")
retained_expr_call_with_inline_policy :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, policy: Retained_Procedure_Inline_Policy) -> (Retained_Operand, Error) {
	instance: Retained_Generic_Call
	defer if instance.binding_storage != nil {delete(instance.binding_storage, input.scratch)}
	defer if instance.values != nil {delete(instance.values, input.scratch)}
	start := 0
	if input.diagnostics != nil {start = input.diagnostics.message_count}
	selected: Retained_Operand
	result, error := retained_expr_call_inner(input, report, &instance, policy, &selected)
	if error != .None {return result, error}
	if policy != .Default && selected.type != 0 && result.mode != .Invalid {
		if !retained_call_diagnostics_clean(input, start) {return retained_expr_uncovered(input, report)}
		if policy == .Force_Inline && selected.symbol != 0 {
			data := (^Retained_Checker_Data)(input.checker)
			kind, kind_error := symbol_kind(data.artifact, selected.symbol)
			if kind_error != .None {return {}, kind_error}
			if kind == .Procedure {
				declaration, found, declaration_error := retained_generic_declaration(data, selected.symbol)
				if declaration_error != .None {return {}, declaration_error}
				if !found || instance.owner == 0 && declaration.state != .Resolved {return retained_expr_uncovered(input, report)}
				for entry in data.inline_policies {
					if entry.symbol != selected.symbol || entry.policy != .Force_No_Inline {continue}
					if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
					node, node_error := syntax.node(input.tree, input.node)
					if node_error != .None {return {}, .Invalid_Value}
					if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
						code = "SEM010", severity = .Error, primary = node.span,
						message = "'#force_inline' cannot be applied to a procedure that has been marked as '#force_no_inline'",
					}); diagnostic_error != .None {return {}, diagnostic_error}
					break
				}
			}
		}
	}
	if selected.type != 0 && result.mode != .Invalid {
		reported, feature_error := retained_call_target_features(input, report, selected, policy, instance.owner != 0)
		if feature_error != .None {return {}, feature_error}
		if reported {
			node, node_error := syntax.node(input.tree, input.node)
			if node_error != .None {return {}, .Invalid_Value}
			return {mode = .Invalid, provenance = {input.node, node.span}}, .None
		}
	}
	if instance.owner == 0 || !retained_call_diagnostics_clean(input, start) {
		return result, error
	}
	valid, finish_error := retained_generic_call_finish(input, &instance, report)
	if finish_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
	if finish_error != .None {return {}, finish_error}
	if !valid {
		node, node_error := syntax.node(input.tree, input.node)
		if node_error != .None {return {}, .Invalid_Value}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	return result, .None
}

@(private="package")
retained_optional_call_result :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, operand: Retained_Operand, optional: bool) -> (Retained_Operand, Error) {
	if !optional || operand.mode == .Invalid {return operand, .None}
	if operand.mode != .Value || operand.type == 0 {return retained_expr_uncovered(input, report)}
	artifact := (^Retained_Checker_Data)(input.checker).artifact
	count, count_error := tuple_count(artifact, operand.type)
	if count_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if count_error != .None {return {}, count_error}
	if count != 2 {return retained_expr_uncovered(input, report)}
	first, first_error := tuple_element(artifact, operand.type, 0)
	if first_error != .None {return {}, first_error}
	result := operand
	result.mode, result.type, result.optional_results = .Optional_Ok, first, operand.type
	return result, .None
}

@(private="package")
retained_expr_call_inner :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, instance: ^Retained_Generic_Call, policy := Retained_Procedure_Inline_Policy.Default, selected: ^Retained_Operand = nil) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	diagnostic_start := 0
	if input.diagnostics != nil {
		diagnostic_start = input.diagnostics.message_count
		if diagnostic_start < 0 || diagnostic_start > len(input.diagnostics.messages) {return {}, .Invalid_Value}
	}
	callee_id, callee_error := syntax.first_child(input.tree, input.node)
	if callee_error != .None || callee_id == 0 {return {}, .Invalid_Value}
	args_id, args_error := syntax.next_sibling(input.tree, callee_id)
	if args_error != .None || args_id == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, args_id)
	args, args_node_error := syntax.node(input.tree, args_id)
	if next_error != .None || next != 0 || args_node_error != .None || args.kind != .Argument_List {
		return {}, .Invalid_Value
	}
	callee_node, callee_node_error := syntax.node(input.tree, callee_id)
	if callee_node_error != .None {return {}, .Invalid_Value}
	if callee_node.kind == .Asm_Template || callee_node.kind == .Parenthesized_Expression {
		empty_asm, asm_error := retained_empty_asm_call(input, callee_id, args_id)
		if asm_error != .None {return {}, asm_error}
		if empty_asm {
			if policy != .Default {return retained_expr_uncovered(input, report)}
			return {mode = .No_Value, provenance = {input.node, node.span}, call_falls_through = true}, .None
		}
	}
	if callee_node.kind == .Basic_Directive {
		if policy != .Default {return retained_expr_uncovered(input, report)}
		hash_id, hash_error := syntax.first_child(input.tree, callee_id)
		if hash_error != .None || hash_id == 0 {return {}, .Invalid_Value}
		name_id, name_error := syntax.next_sibling(input.tree, hash_id)
		if name_error != .None || name_id == 0 {return {}, .Invalid_Value}
		after_name, after_name_error := syntax.next_sibling(input.tree, name_id)
		hash, hash_node_error := syntax.node(input.tree, hash_id)
		name, name_node_error := syntax.node(input.tree, name_id)
		view, view_error := source.view(input.snapshot)
		if after_name_error != .None || after_name != 0 || hash_node_error != .None ||
		   name_node_error != .None || view_error != .None || hash.kind != .Operator || name.kind != .Name ||
		   u64(hash.tokens.end) != u64(hash.tokens.start) + 1 ||
		   name.span.file != view.file || name.span.end < name.span.start || name.span.end > u64(len(view.text)) {
			return {}, .Invalid_Value
		}
		hash_token, hash_token_error := syntax.token(input.tree, hash.tokens.start)
		if hash_token_error != .None || hash_token.kind != .Hash || hash_token.span != hash.span {
			return {}, .Invalid_Value
		}
		directive := view.text[int(name.span.start):int(name.span.end)]
		if directive == "config" || directive == "defined" || directive == "assert" || directive == "panic" ||
		   directive == "load" || directive == "load_hash" || directive == "load_directory" || directive == "exists" || directive == "hash" {
			minimum := u64(2) if directive == "config" || directive == "load_hash" || directive == "hash" else u64(1)
			maximum := u64(2) if directive == "assert" || directive == "load" else minimum
			handled, operand, arity_error := retained_directive_arity(input, report, node, args_id, directive, minimum, maximum)
			if handled || arity_error != .None {return operand, arity_error}
		}
		if directive == "config" {
			return retained_decl_config(input, report)
		}
		if directive == "defined" {
			return retained_defined_context(input, report, node, args_id)
		}
		if directive == "assert" {
			return retained_expr_assert(input, args_id, report)
		}
		if directive == "panic" {
			return retained_expr_panic(input, args_id, report)
		}
		if directive == "caller_expression" {
			return retained_caller_expression_call(input, report, node, args_id)
		}
		if directive == "load" || directive == "load_hash" || directive == "load_directory" || directive == "exists" || directive == "hash" {
			return retained_file_directive(input, report, node, args_id, directive)
		}
		return retained_expr_uncovered(input, report)
	}
	callee_input := input
	callee_input.node = callee_id
	callee_input.expected_type = 0
	arrow, callee, receiver, arrow_error := retained_arrow_call_callee(input, report, callee_id)
	if arrow_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
	if arrow_error != .None {return {}, arrow_error}
	if !arrow {
		generic: bool
		check_error: Error
		callee, generic, check_error = retained_generic_call_prepare(input, callee_id, args_id, report, instance)
		if check_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
		if check_error != .None {return {}, check_error}
		if generic && callee.mode == .Invalid {return callee, .None}
		if !generic {
			callee, check_error = check_retained_expression(callee_input, report)
			if check_error != .None {return {}, check_error}
		}
	}
	if callee.mode == .Generic_Record {
		if policy != .Default {return retained_expr_uncovered(input, report)}
		record, recognized, record_error := retained_generic_record_call(input, report, callee, callee_id, args_id)
		if record_error != .None || recognized {return record, record_error}
		return retained_expr_uncovered(input, report)
	}
	if callee.mode == .Type {
		if policy != .Default {return retained_expr_uncovered(input, report)}
		if callee.type == 0 {return retained_expr_uncovered(input, report)}
		argument, argument_error := syntax.first_child(input.tree, args_id)
		if argument_error != .None {return {}, .Invalid_Value}
		if argument == 0 {return retained_expr_uncovered(input, report)}
		after_argument, after_error := syntax.next_sibling(input.tree, argument)
		if after_error != .None {return {}, .Invalid_Value}
		if after_argument != 0 {return retained_expr_uncovered(input, report)}
		argument_input := input
		argument_input.node, argument_input.expected_type = argument, callee.type
		value, value_error := check_retained_expression(argument_input, report)
		if value_error != .None {return {}, value_error}
		if value.mode == .Invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
		nonconstant, proof_error := retained_operand_nonconstant(input, value, argument)
		if proof_error != .None {return {}, proof_error}
		converted, convert_error := retained_cast_value(input, report, value, callee.type, false)
		if convert_error != .None {return {}, convert_error}
		converted.provenance = {input.node, node.span}
		converted.nonconstant_origin = input.node if nonconstant && converted.mode == .Value else 0
		converted.diverges, converted.call_falls_through, converted.optional_exit_statement = false, false, false
		return converted, .None
	}
	group_selected := callee.mode == .Procedure_Group
	group_arguments: []Retained_Group_Argument
	defer if group_arguments != nil {delete(group_arguments, input.scratch)}
	if group_selected {
		if policy != .Default {return retained_expr_uncovered(input, report)}
		first, first_error := syntax.first_child(input.tree, args_id)
		if first_error != .None {return {}, .Invalid_Value}
		hints, known, hint_error := retained_group_common_hints(input, callee.symbol, first)
		if hint_error != .None {return {}, hint_error}
		defer if hints != nil {delete(hints, input.scratch)}
		if known {
			argument_error: Error
			group_arguments, argument_error = retained_group_check_arguments(input, first, hints, report)
			if argument_error != .None {return {}, argument_error}
		}
		selected, select_error := retained_generic_group_select(input, callee, callee_id, args_id, report, group_arguments)
		if select_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
		if select_error != .None {return {}, select_error}
		if selected.mode == .Invalid {return selected, .None}
		if selected.type == 0 {
			prepared, selected_generic, prepare_error := retained_generic_call_prepare(input, callee_id, args_id, report, instance, selected.symbol, arguments = group_arguments)
			if prepare_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
			if prepare_error != .None {return {}, prepare_error}
			if !selected_generic {return retained_expr_uncovered(input, report)}
			selected = prepared
		}
		if dependency_error := retained_reference_dependency(input, selected.symbol, callee_node.span); dependency_error != .None {
			return {}, dependency_error
		}
		callee = selected
	}
	if callee.mode == .Invalid {
		return retained_expr_uncovered(input, report)
	}
	if callee.mode == .Builtin {
		if callee.builtin == 0 {return {}, .Invalid_Value}
		if policy != .Default {return retained_inline_builtin_call(input, report, callee, args_id)}
		if callee_error := retained_check_builtin_callee(input, report, callee, args_id); callee_error != .None {
			return {}, callee_error
		}
		result, builtin_error := retained_check_builtin_after_callee(input, callee.builtin, report)
		if builtin_error != .None {return {}, builtin_error}
		if result.mode == .No_Value && retained_call_diagnostics_clean(input, diagnostic_start) {
			#partial switch result.intrinsic_effect {
			case .Trap, .Unreachable:
				result.diverges = true
			case .Atomic_Store, .Memory_Copy, .Memory_Zero, .Memory_Zero_Volatile, .Unaligned_Store, .Volatile_Store, .Entry_Point:
				result.call_falls_through = true
			}
		}
		return result, .None
	}
	conditional, conditional_error := retained_conditional_call(input)
	if conditional_error != .None {return {}, conditional_error}
	if conditional {
		free, free_error := retained_deferred_free_call(input, callee)
		if free_error != .None {return {}, free_error}
		if !free {return retained_expr_uncovered(input, report)}
	}
	if (callee.mode != .Value && callee.mode != .Variable) || callee.type == 0 {
		return retained_expr_uncovered(input, report)
	}
	if selected != nil {selected^ = callee}
	if callee.symbol != 0 {
		if retained_instrumentation_enabled(input.checker, callee.symbol) {return retained_expr_uncovered(input, report)}
		for deferred in (^Retained_Checker_Data)(input.checker).deferred_procedures {
			if deferred.owner == callee.symbol {return retained_expr_uncovered(input, report)}
		}
		facts, facts_error := retained_foreign_entity_attributes(input.checker, callee.symbol)
		if facts_error == .None {
			if facts.deferred_kind != .None {return retained_expr_uncovered(input, report)}
			if facts.require_results {
				consumed, consumed_error := retained_required_call_consumed(input)
				if consumed_error != .None {return {}, consumed_error}
				if !consumed {return retained_expr_uncovered(input, report)}
			}
		} else if facts_error != .Invalid_Kind && facts_error != .Unresolved {
			return {}, facts_error
		}
	}
	checker := (^Retained_Checker_Data)(input.checker)
	type, type_error := retained_underlying_type(checker.artifact, callee.type)
	if type_error != .None {return {}, type_error}
	info, info_error := type_info(checker.artifact, type)
	if info_error != .None {return {}, info_error}
	if info.kind != .Proc || !info.retained_proc {
		return retained_expr_uncovered(input, report)
	}
	if retained_procedure_requires_results(input.checker, type) {
		consumed, consumed_error := retained_required_call_consumed(input)
		if consumed_error != .None {return {}, consumed_error}
		if !consumed {return retained_expr_uncovered(input, report)}
	}
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if info.retained_proc_diverging {
		for symbol in artifact.symbols {
			if symbol.scope == info.results {return retained_expr_uncovered(input, report)}
		}
	}
	convention, convention_ok := conv_canonical(artifact, info.conv_off, info.conv_len)
	if !convention_ok {return {}, .Invalid_Value}
	if convention == "" {
		if retained_body_context(input) != .Available {return retained_expr_uncovered(input, report)}
		_, runtime_error := retained_runtime_type(input, .Context)
		if runtime_error == .Unresolved {return retained_expr_uncovered(input, report)}
		if runtime_error != .None {return {}, runtime_error}
	} else {
		selected, convention_error := retained_proc_convention(convention, input.description)
		if convention_error == .Invalid_Kind || convention_error == .Invalid_Value || selected != convention {
			return retained_expr_uncovered(input, report)
		}
		if convention_error != .None {return {}, convention_error}
	}
	parameter_count := 0
	for symbol in artifact.symbols {
		if symbol.scope == info.params {parameter_count += 1}
	}
	if info.retained_proc_variadic {
		path: [65]Type_ID
		if !retained_type_proven(artifact, type, &path, 0) {return retained_expr_uncovered(input, report)}
		supported, signature_error := retained_call_signature_supported(input, info.params, info.results, true, !info.retained_proc_c_vararg)
		if signature_error != .None {return {}, signature_error}
		if !supported {return retained_expr_uncovered(input, report)}
	}
	argument, argument_error := syntax.first_child(input.tree, args_id)
	if argument_error != .None {return {}, .Invalid_Value}
	count := 1 if arrow else 0
	seen_named := false
	seen_positional := false
	for current := argument; current != 0; {
		arg_node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return {}, .Invalid_Value}
		if arrow && arg_node.kind == .Spread_Argument {
			return retained_expr_uncovered(input, report)
		}
		if arg_node.kind == .Named_Argument {
			seen_named = true
		} else if seen_named {
			if arrow {return retained_expr_uncovered(input, report)}
			span := arg_node.span
			if arg_node.kind == .Spread_Argument {
				value_id, value_error := retained_spread_call_argument(input, current)
				if value_error != .None {return {}, value_error}
				value_node, value_node_error := syntax.node(input.tree, value_id)
				if value_node_error != .None {return {}, .Invalid_Value}
				span = value_node.span
			} else if !retained_is_expression(arg_node.kind) {
				return retained_expr_uncovered(input, report)
			}
			if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
			messages: [1]diagnostic.Message
			text: [128]u8
			finding_count, finding_error := check_positional_after_named(span, messages[:], nil, text[:])
			if finding_error != .None {return {}, finding_error}
			if finding_count != 1 {return {}, .Invalid_Value}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, messages[0]); diagnostic_error != .None {
				return {}, diagnostic_error
			}
			return {mode = .Invalid, provenance = {input.node, node.span}}, .None
		} else {
			seen_positional = true
		}
		if arg_node.kind == .Spread_Argument && !info.retained_proc_variadic {
			return retained_expr_uncovered(input, report)
		}
		count += 1
		current, argument_error = syntax.next_sibling(input.tree, current)
		if argument_error != .None {return {}, .Invalid_Value}
	}
	if arrow {
		if info.retained_proc_variadic || count > parameter_count {return retained_expr_uncovered(input, report)}
		if seen_named && !seen_positional {
			for parameter in artifact.symbols {
				if parameter.scope != info.params {continue}
				name := member_name(artifact, parameter)
				if name == "" || name == "_" {return retained_expr_uncovered(input, report)}
				break
			}
		}
	}
	if info.retained_proc_variadic {
		result, call_error := retained_variadic_call(input, report, callee.type, info.params, info.results, argument, parameter_count, int(info.retained_proc_variadic_index), node, info.retained_proc_c_vararg, callee.symbol)
		if call_error != .None {return {}, call_error}
		if (result.mode == .No_Value || result.mode == .Value) && retained_call_diagnostics_clean(input, diagnostic_start) {
			result.diverges = info.retained_proc_diverging
			result.call_falls_through = !info.retained_proc_diverging
		}
		return retained_optional_call_result(input, report, result, info.retained_proc_optional)
	}
	if count > parameter_count && !seen_named {
		return retained_many_call_arguments(input, report, callee_id, args_id, info.params, info.results, node)
	}
	if seen_named || count < parameter_count {
		receiver_arg: ^Retained_Operand
		if arrow {receiver_arg = &receiver}
		result, partial_error := retained_partial_call(input, report, callee.type, info.params, info.results, argument, parameter_count, node, receiver_arg)
		if partial_error != .None {return {}, partial_error}
		if (result.mode == .No_Value || result.mode == .Value) && retained_call_diagnostics_clean(input, diagnostic_start) {
			result.diverges = info.retained_proc_diverging
			result.call_falls_through = !info.retained_proc_diverging
		}
		return retained_optional_call_result(input, report, result, info.retained_proc_optional)
	}
	Prepared_Argument :: struct {
		node: syntax.Node_ID,
		type: Type_ID,
		parameter: Symbol_ID,
		any_int: bool,
		receiver: bool,
	}
	prepared: []Prepared_Argument
	if count > 0 {
		prepared = make([]Prepared_Argument, count, input.scratch)
		if prepared == nil {return {}, .Allocation_Failed}
	}
	defer if prepared != nil {delete(prepared, input.scratch)}
	parameter := 0
	for i in 0..<count {
		for parameter < len(artifact.symbols) && artifact.symbols[parameter].scope != info.params {parameter += 1}
		if parameter >= len(artifact.symbols) {return {}, .Invalid_Value}
		if arrow && i == 0 {
			prepared[i] = {receiver.provenance.id, artifact.symbols[parameter].type, Symbol_ID(parameter + 1), artifact.symbols[parameter].any_int, true}
		} else {
			prepared[i] = {argument, artifact.symbols[parameter].type, Symbol_ID(parameter + 1), artifact.symbols[parameter].any_int, false}
			argument, argument_error = syntax.next_sibling(input.tree, argument)
			if argument_error != .None {return {}, .Invalid_Value}
		}
		parameter += 1
	}
	for item in prepared {
		value := receiver
		value_error: Error
		if !item.receiver {
			argument_input := input
			argument_input.node = item.node
			argument_input.expected_type = item.type
			if group_arguments != nil {
				found: bool
				value, found = retained_group_argument(group_arguments, item.node)
				if !found {return retained_expr_uncovered(input, report)}
			} else {
				value, value_error = check_retained_expression(argument_input, report)
			}
			if value_error != .None {return {}, value_error}
		}
		if value.mode == .Type && instance.owner != 0 && !item.receiver {
			basic, basic_error := retained_underlying_basic(checker.artifact, item.type)
			if basic_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
			if basic_error != .None {return {}, basic_error}
			if basic.typed != .Typeid {return retained_expr_uncovered(input, report)}
			matched := false
			name := member_name(artifact, artifact.symbols[int(item.parameter) - 1])
			for binding in instance.bindings {
				if binding.kind != .Type || binding.name != name {continue}
				equal, equal_error := types_equal(checker.artifact, binding.type, value.type)
				if equal_error != .None {return {}, equal_error}
				matched = equal
			}
			if !matched {return retained_expr_uncovered(input, report)}
			if input.retention_owner != 0 && !input.options.no_rtti {
				argument_node, node_error := syntax.node(input.tree, item.node)
				if node_error != .None {return {}, .Invalid_Value}
				if dependency_error := artifact_record_retention_dependency(checker.artifact, {
					owner = input.retention_owner, type = value.type, reason = .Type_Info, span = argument_node.span,
				}); dependency_error != .None {return {}, dependency_error}
			}
			continue
		}
		if (value.mode != .Value && value.mode != .Variable && value.mode != .Constant) || value.type == 0 {
			return retained_expr_uncovered(input, report)
		}
		original_value := value
		value, value_error = retained_convert_call_argument(input, value, item.type)
		if value_error == .Invalid_Kind || value_error == .Invalid_Value || value_error == .Overflow || value_error == .Truncates {
			if group_selected {
				handled, diagnostic_error := retained_generic_bool_conversion(input, item.node, original_value, item.type)
				if diagnostic_error != .None {return {}, diagnostic_error}
				if handled {continue}
			}
			return retained_expr_uncovered(input, report)
		}
		if value_error != .None {return {}, value_error}
		equal, equal_error := retained_fixed_call_argument_matches(input, value, item.type, item.any_int)
		if equal_error != .None {return {}, equal_error}
		if !equal {return retained_expr_uncovered(input, report)}
	}
	result_type, result_error := procedure_result_type(checker.artifact, callee.type)
	if result_error != .None {return {}, result_error}
	if result_type == 0 {
		return {
			mode = .No_Value, provenance = {input.node, node.span},
			diverges = info.retained_proc_diverging && retained_call_diagnostics_clean(input, diagnostic_start),
			call_falls_through = !info.retained_proc_diverging && retained_call_diagnostics_clean(input, diagnostic_start),
		}, .None
	}
	if info.retained_proc_diverging {return retained_expr_uncovered(input, report)}
	result := Retained_Operand{
		mode = .Value, type = result_type, provenance = {input.node, node.span},
		call_falls_through = retained_call_diagnostics_clean(input, diagnostic_start),
	}
	return retained_optional_call_result(input, report, result, info.retained_proc_optional)
}
