package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3runtime_require_results_void and its wrapped form.
@(test)
retained_require_results_rejects_void_signature :: proc(t: ^testing.T) {
	text := "proc(){}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Close_Paren, span = {1, 5, 6}}, {kind = .Open_Brace, span = {1, 6, 7}},
		{kind = .Close_Brace, span = {1, 7, 8}}, {kind = .EOF, span = {1, 8, 8}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 8}, tokens = {0, 6}},
		{kind = .Procedure_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 5}},
		{kind = .Procedure_Type, parent = 2, span = {1, 0, 6}, tokens = {0, 3}},
		{kind = .Block_Statement, parent = 2, span = {1, 6, 8}, tokens = {3, 5}},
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
	scope, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, scope, .Block)
	results, _ := artifact_scope(artifact, scope, .Block)
	signature, signature_error := retained_proc_type(artifact, params, results, "contextless")
	if !testing.expect_value(t, signature_error, Error.None) {return}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	testing.expect_value(t, retained_apply_require_results(input, signature, &report), Error.Uncovered_Construct)
	messages: [1]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	testing.expect_value(t, retained_apply_require_results(input, signature, &report), Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 6})
		testing.expect_value(t, messages[0].message, "'require_results' is not needed on a procedure with no results")
	}
}

// Reference: m3runtime_require_results and m3runtime_require_results_unused.
@(test)
retained_required_results_follow_the_procedure_type :: proc(t: ^testing.T) {
	for example in ([?]struct {required, used: bool}{
		{true, false}, {true, true}, {false, false},
	}) {
		text := "_=f()" if example.used else "f()"
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		unused_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .EOF, span = {1, 3, 3}},
		}
		unused_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 3}, tokens = {0, 4}},
			{kind = .Expression_Statement, parent = 1, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Expression_List, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Call_Expression, parent = 3, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 4, span = {1, 1, 3}, tokens = {1, 3}},
		}
		used_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Assign, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
			{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .EOF, span = {1, 5, 5}},
		}
		used_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
			{kind = .Assignment_Statement, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Expression_List, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Expression_List, parent = 2, span = {1, 2, 5}, tokens = {2, 5}},
			{kind = .Call_Expression, parent = 6, span = {1, 2, 5}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 7, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Argument_List, parent = 7, span = {1, 3, 5}, tokens = {3, 5}},
		}
		tree, tree_error := syntax.create_tree(snapshot, used_tokens[:] if example.used else unused_tokens[:],
		                                      used_nodes[:] if example.used else unused_nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
		integer, _ := retained_typed_basic(artifact, .Int)
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, scope, .Block)
		testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", integer, {}), Error.None)
		signature, signature_error := retained_proc_type(artifact, params, results, "contextless")
		if !testing.expect_value(t, signature_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 7 if example.used else 4,
			snapshot = snapshot, description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		if example.required {
			checkpoint := retained_generic_checkpoint(checker)
			testing.expect_value(t, retained_apply_require_results(input, signature, &report), Error.None)
			retained_generic_rollback(checker, checkpoint)
			testing.expect(t, !retained_procedure_requires_results(checker, signature))
			testing.expect_value(t, retained_apply_require_results(input, signature, &report), Error.None)
			fork, fork_error := fork_artifact(artifact, context.allocator)
			if !testing.expect_value(t, fork_error, Error.None) {return}
			trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
			if testing.expect_value(t, trial_error, Error.None) {
				testing.expect(t, retained_procedure_requires_results(trial, signature))
				destroy_retained_checker(&trial)
			}
			destroy_artifact(&fork)
		}
		_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "f", .Variable, {mode = .Value, type = signature})
		if !testing.expect_value(t, add_error, Error.None) {return}
		value, error := check_retained_expression(input, &report)
		if example.required && !example.used {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Value)
			testing.expect_value(t, value.type, integer)
		}
	}
}
