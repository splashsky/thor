package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package", require_results)
retained_generic_type_argument :: proc(input: Retained_Check_Input, id: syntax.Node_ID) -> (Type_ID, Error) {
	if input.conditional_lookup_guard {return 0, .Uncovered_Construct}
	original := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(original.artifact)
	if artifact_error != .None {return 0, artifact_error}
	type_count := len(artifact.types)
	fork, fork_error := fork_artifact(original.artifact, input.scratch)
	if fork_error != .None {return 0, fork_error}
	defer destroy_artifact(&fork)
	checker, checker_error := retained_generic_trial_checker(input.checker, fork, input.scratch)
	if checker_error != .None {return 0, checker_error}
	defer destroy_retained_checker(&checker)
	trial := input
	trial.checker, trial.node, trial.expected_type = checker, id, 0
	trial.diagnostics, trial.retention_owner, trial.file_reader = nil, 0, {}
	trial.lexical_body, trial.control_flow = nil, nil
	report: Uncovered_Report
	value, error := check_retained_expression(trial, &report)
	if error != .None {return 0, error}
	if value.mode != .Type || value.type == 0 || u64(value.type) > u64(type_count) {
		return 0, .Uncovered_Construct
	}
	path: [65]Type_ID
	if !retained_type_proven(artifact, value.type, &path, 0) {return 0, .Uncovered_Construct}
	return value.type, .None
}

@(private="package", require_results)
retained_generic_value_type :: proc(input: Retained_Check_Input, id: syntax.Node_ID, bindings: []Retained_Polymorphic_Syntax_Binding, report: ^Uncovered_Report) -> (Type_ID, Error) {
	inner, node, shape_error := retained_builtin_unparen(input.tree, id)
	if shape_error != .None {return 0, shape_error}
	name := ""
	if node.kind == .Polymorphic_Type {
		error: Error
		name, _, error = retained_generic_syntax_name(input, inner)
		if error != .None {return 0, error}
	} else if node.kind == .Identifier_Expression {
		error: Error
		name, error = retained_generic_syntax_identifier(input, inner)
		if error != .None {return 0, error}
	} else {
		return 0, .Uncovered_Construct
	}
	for binding in bindings {
		if binding.name != name {continue}
		if binding.kind != .Type {return 0, .Uncovered_Construct}
		return binding.type, .None
	}
	if node.kind == .Polymorphic_Type {return 0, .Uncovered_Construct}
	nested := input
	nested.node, nested.diagnostics = inner, nil
	return retained_resolve_type(nested, report)
}

@(private="package", require_results)
retained_generic_value_argument :: proc(input: Retained_Check_Input, id: syntax.Node_ID, destination: Type_ID, allow_scalar := false) -> (Retained_Operand, Error) {
	original := (^Retained_Checker_Data)(input.checker)
	fork, fork_error := fork_artifact(original.artifact, input.scratch)
	if fork_error != .None {return {}, fork_error}
	defer destroy_artifact(&fork)
	checker, checker_error := retained_generic_trial_checker(input.checker, fork, input.scratch)
	if checker_error != .None {return {}, checker_error}
	defer destroy_retained_checker(&checker)
	trial := input
	trial.checker, trial.diagnostics, trial.expected_type = checker, nil, 0
	trial.file_reader = {}
	report: Uncovered_Report
	value: Retained_Operand
	error: Error
	if trial.lexical_body == nil && trial.control_flow == nil {
		trial.node = id
		value, error = check_retained_expression(trial, &report)
	} else {
		value, error = retained_generic_trial_operand(trial, id, &report)
	}
	if error != .None {return {}, error}
	trial_data := (^Retained_Checker_Data)(checker)
	if value.mode != .Constant || value.exact == 0 || u64(value.exact) > u64(len(trial_data.values)) {
		return {}, .Uncovered_Construct
	}
	class, class_error := retained_value_class(original.artifact, destination)
	if class_error != .None ||
	   class != .Integer && class != .Bool && (!allow_scalar || class != .Float && class != .String) {
		return {}, .Uncovered_Construct
	}
	original_artifact, original_error := artifact_data(original.artifact)
	if original_error != .None {return {}, original_error}
	if value.type == 0 {return {}, .Uncovered_Construct}
	if u64(value.type) > u64(len(original_artifact.types)) {
		basic, basic_error := retained_basic_info(fork, value.type)
		if basic_error != .None || basic.untyped == .Invalid {return {}, .Uncovered_Construct}
		value.type, error = retained_untyped_basic(original.artifact, basic.untyped)
		if error != .None {return {}, error}
	}
	exact, exact_error := retained_store_exact(original, 0, trial_data.values[int(value.exact) - 1].value)
	if exact_error != .None {return {}, exact_error}
	value.exact, value.symbol = exact, 0
	converted, convert_error := retained_convert_to_typed(input, value, destination)
	if convert_error == .Invalid_Kind || convert_error == .Invalid_Value ||
	   convert_error == .Overflow || convert_error == .Truncates {return {}, .Uncovered_Construct}
	if convert_error != .None {return {}, convert_error}
	if class == .Float {
		unchanged, unchanged_error := retained_generic_float_conversion_exact(input, value, converted)
		if unchanged_error != .None {return {}, unchanged_error}
		if !unchanged {return {}, .Uncovered_Construct}
	}
	equal, equal_error := types_equal(original.artifact, converted.type, destination)
	if equal_error != .None {return {}, equal_error}
	if !equal {return {}, .Uncovered_Construct}
	return converted, .None
}

@(private="package", require_results)
retained_generic_nonconstant_value :: proc(input: Retained_Check_Input, id: syntax.Node_ID, destination: Type_ID, owner: Symbol_ID, callee_span: source.Span, report: ^Uncovered_Report, allow_type := false) -> (bool, Error) {
	if input.diagnostics == nil {return false, .None}
	node, node_error := syntax.node(input.tree, id)
	if node_error != .None {return false, .Invalid_Value}
	_, inner, shape_error := retained_builtin_unparen(input.tree, id)
	if shape_error != .None {return false, shape_error}
	if inner.kind != .Identifier_Expression {return false, .None}
	trial := input
	trial.diagnostics, trial.retention_owner, trial.expected_type = nil, 0, 0
	value, value_error := retained_generic_trial_operand(trial, id, report)
	if value_error == .Uncovered_Construct {return false, .None}
	if value_error != .None {return false, value_error}
	if value.mode != .Value && value.mode != .Variable && !(allow_type && value.mode == .Type) {return false, .None}
	checker := (^Retained_Checker_Data)(input.checker)
	if value.mode == .Type {
		artifact, artifact_error := artifact_data(checker.artifact)
		if artifact_error != .None {return false, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, value.type, &path, 0) {return false, .None}
		_, known := retained_generic_self_cycle(input, artifact, value.type, 0, &path, 0, false)
		if !known {return false, .None}
	}
	class, class_error := retained_value_class(checker.artifact, destination)
	if class_error != .None {return false, class_error}
	if class != .Integer && class != .Bool {
		if value.mode == .Type {
			if class != .Float && class != .String {return false, .None}
		} else {
			equal, equal_error := types_equal(checker.artifact, value.type, destination)
			if equal_error != .None {return false, equal_error}
			if !equal {return false, .None}
		}
	}
	if source.validate_span(input.snapshot, node.span) != .None {return false, .Invalid_Value}
	if node.span.end - node.span.start > u64(max(int)) {return false, .Too_Large}
	size := int(node.span.end - node.span.start)
	prefix := "Expected a constant value for this polymorphic name parameter, got "
	if size > max(int) - len(prefix) {return false, .Too_Large}
	message := make([]u8, len(prefix) + size, input.scratch)
	if message == nil {return false, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	length, spelling_error := retained_generic_where_spelling(input, id, message[at:])
	if spelling_error != .None {return false, spelling_error}
	recheck := input
	recheck.node, recheck.expected_type, recheck.diagnostics = id, 0, nil
	if _, recheck_error := check_retained_expression(recheck, report); recheck_error != .None {return false, recheck_error}
	if dependency_error := retained_reference_dependency(input, owner, callee_span); dependency_error != .None {return false, dependency_error}
	if obligation_error := retained_program_record_obligation(input.checker, "Generic_Value_Recovery", node.span, node.kind); obligation_error != .None {
		return false, obligation_error
	}
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM015", severity = .Error, primary = node.span, message = string(message[:at + length]),
	})
	return error == .None, error
}

@(private="package", require_results)
retained_generic_value_mismatch :: proc(input: Retained_Check_Input, id: syntax.Node_ID, destination: Type_ID, owner: Symbol_ID, callee_span: source.Span, report: ^Uncovered_Report) -> (bool, Error) {
	if input.diagnostics == nil {return false, .None}
	trial := input
	trial.diagnostics, trial.retention_owner, trial.expected_type = nil, 0, 0
	value, value_error := retained_generic_trial_operand(trial, id, report)
	if value_error == .Uncovered_Construct {return false, .None}
	if value_error != .None {return false, value_error}
	return retained_scalar_conversion_error(input, id, value, destination, owner, callee_span, report)
}

@(private="package", require_results)
retained_scalar_conversion_error :: proc(input: Retained_Check_Input, id: syntax.Node_ID, value: Retained_Operand, destination: Type_ID, owner: Symbol_ID, callee_span: source.Span, report: ^Uncovered_Report) -> (bool, Error) {
	if input.diagnostics == nil {return false, .None}
	if value.mode != .Constant {return false, .None}
	checker := (^Retained_Checker_Data)(input.checker)
	basic, basic_error := retained_basic_info(checker.artifact, value.type)
	if basic_error == .Invalid_Kind {return false, .None}
	if basic_error != .None {return false, basic_error}
	class, class_error := retained_value_class(checker.artifact, destination)
	if class_error == .Invalid_Kind && owner == 0 {return false, .None}
	if class_error != .None {return false, class_error}
	if (basic.untyped == .Integer || basic.untyped == .Float) && (class == .Bool || class == .String) ||
	   basic.untyped == .String && (class == .Integer || class == .Bool || class == .Float) ||
	   basic.untyped == .Bool && (class == .Float || class == .String) {
		return retained_generic_value_conversion_error(input, id, value, destination, owner, callee_span, report)
	}
	if basic.untyped != .Bool || class != .Integer {return false, .None}
	if owner != 0 {
		if dependency_error := retained_reference_dependency(input, owner, callee_span); dependency_error != .None {return false, dependency_error}
	}
	return retained_generic_bool_conversion(input, id, value, destination)
}
