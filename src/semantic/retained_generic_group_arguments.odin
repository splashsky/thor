package semantic

import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_group_argument_types :: proc(input: Retained_Check_Input, first: syntax.Node_ID, scratch: mem.Allocator) -> ([]string, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	checkpoint := retained_generic_checkpoint(input.checker)
	defer retained_generic_rollback(input.checker, checkpoint)
	fork := checker.artifact
	trial := input
	trial.diagnostics, trial.expected_type, trial.file_reader, trial.retention_owner = nil, 0, {}, 0
	report: Uncovered_Report
	types := make([dynamic]string, 0, 0, scratch)
	for argument := first; argument != 0; {
		actual := argument
		name := ""
		node, node_error := syntax.node(input.tree, argument)
		if node_error != .None {return nil, .Invalid_Value}
		if node.kind == .Named_Argument {
			named_name, named_value, named_error := retained_named_call_argument(input, argument)
			if named_error != .None {return nil, named_error}
			name, actual = named_name, named_value
		}
		value, value_error := retained_generic_trial_operand(trial, actual, &report)
		if value_error != .None {return nil, value_error}
		if value.mode != .Value && value.mode != .Variable && value.mode != .Constant {return nil, .Uncovered_Construct}
		basic, basic_error := retained_basic_info(fork, value.type)
		class, class_error := retained_value_class(fork, value.type)
		type_text := ""
		if basic_error == .Invalid_Kind {
			artifact, artifact_error := artifact_data(fork)
			if artifact_error != .None {return nil, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, value.type, &path, 0) {return nil, .Uncovered_Construct}
			rendered: bool
			type_text, rendered = render_member_type(fork, value.type, input.description, scratch)
			if !rendered {return nil, .Uncovered_Construct}
		} else {
			if basic_error != .None {return nil, basic_error}
			if class_error != .None || class != .Bool && class != .Integer && class != .Float && class != .String {
				return nil, .Uncovered_Construct
			}
			type_text = retained_basic_spelling(basic)
		}
		if type_text == "" {return nil, .Uncovered_Construct}
		if name != "" {
			if len(name) > max(int) - len(type_text) - 3 {return nil, .Too_Large}
			text := make([]u8, len(name) + 3 + len(type_text), scratch)
			if text == nil {return nil, .Allocation_Failed}
			at := copy(text, name)
			at += copy(text[at:], " = ")
			at += copy(text[at:], type_text)
			type_text = string(text[:at])
		}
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
		actual := argument
		node, node_error := syntax.node(input.tree, argument)
		if node_error != .None {return .Invalid_Value}
		if node.kind == .Named_Argument {
			_, named_value, named_error := retained_named_call_argument(input, argument)
			if named_error != .None {return named_error}
			actual = named_value
		}
		_, argument_error := retained_generic_trial_operand(recheck, actual, report)
		if argument_error != .None {return argument_error}
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return .Invalid_Value}
		argument = next
	}
	return .None
}
