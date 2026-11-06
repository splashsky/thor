package semantic

import "../source"
import "../syntax"
import "core:testing"

// Reference: m3fmt_deprecation_use, m3fmt_deprecation_alias and their wrapped forms.
@(test)
retained_deprecation_blocks_use_and_follows_trial_lifetime :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "old", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 3}}, {kind = .EOF, span = {1, 3, 3}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 3}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 3}, tokens = {0, 1}},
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
	symbol, _ := artifact_symbol(artifact, "old", scope, .Procedure, 0, false, {})
	data := (^Retained_Checker_Data)(checker)
	message, message_error := retained_store_exact(data, 0, exact_string("use new"))
	if !testing.expect_value(t, message_error, Error.None) {return}
	input := Retained_Check_Input{checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot, scratch = context.allocator}
	report: Uncovered_Report
	before := retained_generic_checkpoint(checker)
	if !testing.expect_value(t, retained_record_procedure_deprecation(checker, symbol, message), Error.None) {return}
	_, lookup_error := retained_lookup_checked(input, "old", &report)
	testing.expect_value(t, lookup_error, Error.Uncovered_Construct)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if !testing.expect_value(t, trial_error, Error.None) {return}
	defer destroy_retained_checker(&trial)
	retained_generic_rollback(checker, before)
	found: Symbol_ID
	found, lookup_error = retained_lookup_checked(input, "old", &report)
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, symbol)
	input.checker = trial
	_, lookup_error = retained_lookup_checked(input, "old", &report)
	testing.expect_value(t, lookup_error, Error.Uncovered_Construct)
	trial_data := (^Retained_Checker_Data)(trial)
	if testing.expect_value(t, len(trial_data.procedure_deprecations), 1) {
		entry := trial_data.procedure_deprecations[0]
		testing.expect_value(t, trial_data.values[int(entry.message) - 1].value.string_value, "use new")
	}
}
