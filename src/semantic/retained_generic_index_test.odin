package semantic

import "core:testing"

@(test)
retained_generic_declaration_index_tracks_rollback_and_forks :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	pkg, _ := artifact_scope(artifact, 0, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	first, _ := artifact_symbol(artifact, "first", pkg, .Procedure, 0, false, {1, 0, 5})
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {first, 1, 1, 0}), Error.None)
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {first, 1, 1, 0}), Error.None)
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {first, 1, 2, 0}), Error.Invalid_Value)
	data := (^Retained_Checker_Data)(checker)
	entry, found, error := retained_generic_declaration(data, first)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, found)
	testing.expect_value(t, entry.collected.symbol, first)
	saved := retained_generic_checkpoint(checker)
	second, _ := artifact_symbol(artifact, "second", pkg, .Procedure, 0, false, {1, 6, 12})
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {second, 1, 2, 0}), Error.None)
	entry, found, error = retained_generic_declaration(data, second)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, found)
	testing.expect_value(t, entry.collected.declaration, 2)
	retained_generic_rollback(checker, saved)
	reused, _ := artifact_symbol(artifact, "reused", pkg, .Procedure, 0, false, {1, 13, 19})
	testing.expect_value(t, reused, second)
	_, found, error = retained_generic_declaration(data, reused)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !found)
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {reused, 1, 3, 0}), Error.None)
	entry, found, error = retained_generic_declaration(data, reused)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, found)
	testing.expect_value(t, entry.collected.declaration, 3)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if !testing.expect_value(t, trial_error, Error.None) {return}
	defer destroy_retained_checker(&trial)
	entry, found, error = retained_generic_declaration((^Retained_Checker_Data)(trial), reused)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, found)
	testing.expect_value(t, entry.collected.declaration, 3)
}
