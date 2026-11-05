package semantic

import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_caller_expression_captures_owned_call_text :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "f(a!=nil,k=2)", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
		{kind = .Identifier, span = {1, 2, 3}}, {kind = .Not_Equal, span = {1, 3, 5}},
		{kind = .Identifier, span = {1, 5, 8}}, {kind = .Comma, span = {1, 8, 9}},
		{kind = .Identifier, span = {1, 9, 10}}, {kind = .Assign, span = {1, 10, 11}},
		{kind = .Integer, span = {1, 11, 12}}, {kind = .Close_Paren, span = {1, 12, 13}},
		{kind = .EOF, span = {1, 13, 13}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 13}, tokens = {0, 11}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 13}, tokens = {0, 10}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, 1, 13}, tokens = {1, 10}},
		{kind = .Binary_Expression, parent = 4, span = {1, 2, 8}, tokens = {2, 5}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Operator, parent = 5, span = {1, 3, 5}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 5, 8}, tokens = {4, 5}},
		{kind = .Named_Argument, parent = 4, span = {1, 9, 12}, tokens = {6, 9}},
		{kind = .Identifier_Expression, parent = 9, span = {1, 9, 10}, tokens = {6, 7}},
		{kind = .Operator, parent = 9, span = {1, 10, 11}, tokens = {7, 8}},
		{kind = .Literal_Expression, parent = 9, span = {1, 11, 12}, tokens = {8, 9}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Block)
	type, _ := retained_typed_basic(artifact, .String)
	x, _ := artifact_symbol(artifact, "x", scope, .Variable, type, false, {})
	k, _ := artifact_symbol(artifact, "k", scope, .Variable, type, false, {})
	z, _ := artifact_symbol(artifact, "z", scope, .Variable, type, false, {})
	parameters: [4]Symbol_ID
	for &parameter, index in parameters {
		names := [?]string{"one", "two", "three", "four"}
		parameter, _ = artifact_symbol(artifact, names[index], scope, .Variable, type, false, {})
		testing.expect_value(t, artifact_param_default(artifact, parameter, 0, "#caller_expression"), Error.None)
	}
	data := (^Retained_Checker_Data)(checker)
	data.parameter_defaults = make([dynamic]Retained_Parameter_Default, 0, len(parameters), context.allocator)
	append(&data.parameter_defaults, Retained_Parameter_Default{symbol = parameters[0], type = type, runtime = true, caller_expression = true, caller_target = x})
	append(&data.parameter_defaults, Retained_Parameter_Default{symbol = parameters[1], type = type, runtime = true, caller_expression = true, caller_target = k})
	append(&data.parameter_defaults, Retained_Parameter_Default{symbol = parameters[2], type = type, runtime = true, caller_expression = true, caller_target = z})
	append(&data.parameter_defaults, Retained_Parameter_Default{symbol = parameters[3], type = type, runtime = true, caller_expression = true, caller_whole_call = true})
	input := Retained_Check_Input{checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot, scratch = context.allocator}
	expected := [?]string{"a != nil", "2", "", "f(a != nil, k = 2)"}
	for parameter, index in parameters {
		captured, error := retained_capture_caller_expression(input, parameter, scope, 5)
		if !testing.expect_value(t, error, Error.None) || !testing.expect(t, captured) {return}
		entry := data.caller_expressions[index]
		testing.expect_value(t, entry.call, syntax.Node_Ref{2, nodes[1].span})
		testing.expect_value(t, entry.parameter, parameter)
		testing.expect_value(t, data.values[int(entry.value) - 1].value.string_value, expected[index])
	}
	saved := retained_generic_checkpoint(checker)
	captured, capture_error := retained_capture_caller_expression(input, parameters[0], scope, 5)
	testing.expect_value(t, capture_error, Error.None)
	testing.expect(t, captured)
	retained_generic_rollback(checker, saved)
	testing.expect_value(t, len(data.caller_expressions), len(parameters))
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if !testing.expect_value(t, trial_error, Error.None) {return}
	defer destroy_retained_checker(&trial)
	copy := (^Retained_Checker_Data)(trial)
	testing.expect_value(t, len(copy.caller_expressions), len(parameters))
	for entry, index in copy.caller_expressions {
		testing.expect_value(t, copy.values[int(entry.value) - 1].value.string_value, expected[index])
	}
	data.parameter_defaults[3].caller_whole_call = false
	captured, capture_error = retained_capture_caller_expression(input, parameters[3], scope, 5)
	testing.expect_value(t, capture_error, Error.None)
	testing.expect(t, !captured)
	testing.expect_value(t, len(data.caller_expressions), len(parameters))
}
