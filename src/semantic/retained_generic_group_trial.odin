package semantic

import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_group_trial_template :: proc(input: Retained_Check_Input, owner: Symbol_ID, callee_id, args_id: syntax.Node_ID, signature: ^string, scratch: mem.Allocator) -> (bool, i64, Error) {
	first, first_error := syntax.first_child(input.tree, args_id)
	if first_error != .None {return false, 0, .Invalid_Value}
	count := 0
	for argument := first; argument != 0; {
		node, node_error := syntax.node(input.tree, argument)
		if node_error != .None {return false, 0, .Invalid_Value}
		if node.kind == .Named_Argument || node.kind == .Spread_Argument {return false, 0, .Uncovered_Construct}
		count += 1
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return false, 0, .Invalid_Value}
		argument = next
	}
	original := (^Retained_Checker_Data)(input.checker)
	fork, fork_error := fork_artifact(original.artifact, input.scratch)
	if fork_error != .None {return false, 0, fork_error}
	defer destroy_artifact(&fork)
	checker, checker_error := retained_generic_trial_checker(input.checker, fork, input.scratch)
	if checker_error != .None {return false, 0, checker_error}
	defer destroy_retained_checker(&checker)
	trial := input
	trial.checker, trial.diagnostics, trial.file_reader = checker, nil, {}
	template, known, template_error := retained_generic_group_template(trial, owner)
	if template_error != .None {return false, 0, template_error}
	if !known {return false, 0, .Uncovered_Construct}
	if count != template.count {return false, 0, .None}
	instance: Retained_Generic_Call
	defer if instance.binding_storage != nil {delete(instance.binding_storage, input.scratch)}
	defer if instance.values != nil {delete(instance.values, input.scratch)}
	report: Uncovered_Report
	callee, generic, prepare_error := retained_generic_call_prepare(trial, callee_id, args_id, &report, &instance, owner)
	if prepare_error != .None {return false, 0, prepare_error}
	if !generic || callee.type == 0 {return false, 0, .Uncovered_Construct}
	matched, score, trial_error := retained_generic_group_trial(trial, callee.type, first)
	if trial_error != .None || !matched {return matched, score, trial_error}
	text, text_error := retained_generic_group_instance_text(trial, callee.type, scratch)
	if text_error != .None {return false, 0, text_error}
	signature^ = text
	if score < min(i64) + 2 {return false, 0, .Too_Large}
	return true, score - 2, .None
}
