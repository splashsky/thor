package semantic

import "../syntax"
import "core:mem"

@(private="package")
Retained_Group_Argument :: struct {
	node: syntax.Node_ID,
	value: Retained_Operand,
}

@(private="package", require_results)
retained_group_argument :: proc(arguments: []Retained_Group_Argument, id: syntax.Node_ID) -> (Retained_Operand, bool) {
	for argument in arguments {
		if argument.node == id {return argument.value, true}
	}
	return {}, false
}

@(private="package", require_results)
retained_group_deferred_argument :: proc(tree: syntax.Tree, id: syntax.Node_ID) -> (bool, Error) {
	inner, node, error := retained_builtin_unparen(tree, id)
	if error != .None {return false, error}
	#partial switch node.kind {
	case .Implicit_Selector_Expression:
		return true, .None
	case .Composite_Expression:
		first, first_error := syntax.first_child(tree, inner)
		if first_error != .None || first == 0 {return false, .Invalid_Value}
		child, child_error := syntax.node(tree, first)
		if child_error != .None {return false, .Invalid_Value}
		return child.kind == .Element_List, .None
	case .Conditional_Expression:
		children: [5]syntax.Node_ID
		child, child_error := syntax.first_child(tree, inner)
		if child_error != .None || child == 0 {return false, .Invalid_Value}
		children[0] = child
		for i in 1..<len(children) {
			child, child_error = syntax.next_sibling(tree, children[i - 1])
			if child_error != .None || child == 0 {return false, .Invalid_Value}
			children[i] = child
		}
		operator, operator_error := syntax.node(tree, children[1])
		if operator_error != .None || operator.kind != .Operator || operator.tokens.end != operator.tokens.start + 1 {
			return false, .Invalid_Value
		}
		token, token_error := syntax.token(tree, operator.tokens.start)
		if token_error != .None {return false, .Invalid_Value}
		left := children[0]
		if token.kind == .Question {left = children[2]}
		first, first_error := retained_group_deferred_argument(tree, left)
		if first_error != .None || !first {return first, first_error}
		return retained_group_deferred_argument(tree, children[4])
	}
	return false, .None
}

@(private="package", require_results)
retained_group_check_arguments :: proc(input: Retained_Check_Input, first: syntax.Node_ID, hints: []Type_ID, report: ^Uncovered_Report) -> ([]Retained_Group_Argument, Error) {
	arguments := make([dynamic]Retained_Group_Argument, 0, 0, input.scratch)
	keep := false
	defer if !keep {delete(arguments)}
	index := 0
	for current := first; current != 0; {
		nested := input
		if index >= len(hints) {return nil, .Invalid_Value}
		nested.node, nested.expected_type = current, hints[index]
		if nested.expected_type == 0 {
			deferred, deferred_error := retained_group_deferred_argument(input.tree, current)
			if deferred_error != .None {return nil, deferred_error}
			if deferred {return nil, retained_uncovered_node(nested, report)}
		}
		value, value_error := check_retained_expression(nested, report)
		if value_error != .None {return nil, value_error}
		if value.type != 0 {
			is_tuple, tuple_error := retained_operand_is_tuple((^Retained_Checker_Data)(input.checker).artifact, value)
			if tuple_error != .None {return nil, tuple_error}
			if is_tuple {return nil, retained_uncovered_node(nested, report)}
		}
		if append(&arguments, Retained_Group_Argument{current, value}) != 1 {return nil, .Allocation_Failed}
		index += 1
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return nil, .Invalid_Value}
		current = next
	}
	keep = true
	return arguments[:], .None
}

@(private="package", require_results)
retained_generic_group_argument_types :: proc(input: Retained_Check_Input, first: syntax.Node_ID, scratch: mem.Allocator, arguments: []Retained_Group_Argument = nil) -> ([]string, Error) {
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
		value, value_error := retained_generic_trial_operand(trial, actual, &report, arguments)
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
