package semantic

import "../syntax"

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
retained_generic_value_argument :: proc(input: Retained_Check_Input, id: syntax.Node_ID, destination: Type_ID) -> (Retained_Operand, Error) {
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
	if class_error != .None || class != .Integer {return {}, .Uncovered_Construct}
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
	equal, equal_error := types_equal(original.artifact, converted.type, destination)
	if equal_error != .None {return {}, equal_error}
	if !equal {return {}, .Uncovered_Construct}
	return converted, .None
}
