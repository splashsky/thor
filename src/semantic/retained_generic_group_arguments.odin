package semantic

import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_group_argument_types :: proc(input: Retained_Check_Input, first: syntax.Node_ID, scratch: mem.Allocator) -> ([]string, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	fork, fork_error := fork_artifact(checker.artifact, scratch)
	if fork_error != .None {return nil, fork_error}
	defer destroy_artifact(&fork)
	trial_checker, checker_error := retained_generic_trial_checker(input.checker, fork, scratch)
	if checker_error != .None {return nil, checker_error}
	defer destroy_retained_checker(&trial_checker)
	trial := input
	trial.checker, trial.diagnostics, trial.expected_type = trial_checker, nil, 0
	report: Uncovered_Report
	types := make([dynamic]string, 0, 0, scratch)
	for argument := first; argument != 0; {
		value, value_error := retained_generic_trial_operand(trial, argument, &report)
		if value_error != .None {return nil, value_error}
		if value.mode != .Value && value.mode != .Variable && value.mode != .Constant {return nil, .Uncovered_Construct}
		basic, basic_error := retained_basic_info(fork, value.type)
		class, class_error := retained_value_class(fork, value.type)
		if basic_error != .None || class_error != .None ||
		   (class != .Bool && class != .Integer && class != .Float) {return nil, .Uncovered_Construct}
		type_text := retained_basic_spelling(basic)
		if type_text == "" {return nil, .Uncovered_Construct}
		if append(&types, type_text) != 1 {return nil, .Allocation_Failed}
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return nil, .Invalid_Value}
		argument = next
	}
	return types[:], .None
}

@(private="package", require_results)
retained_generic_group_recheck_arguments :: proc(input: Retained_Check_Input, first: syntax.Node_ID, report: ^Uncovered_Report) -> Error {
	recheck := input
	recheck.diagnostics, recheck.expected_type = nil, 0
	for argument := first; argument != 0; {
		_, argument_error := retained_generic_trial_operand(recheck, argument, report)
		if argument_error != .None {return argument_error}
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return .Invalid_Value}
		argument = next
	}
	return .None
}
