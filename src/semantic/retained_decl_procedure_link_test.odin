package semantic

import "core:testing"

@(test)
retained_procedure_link_facts_follow_trial_and_rollback :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	pkg, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, pkg, .Block)
	results, _ := artifact_scope(artifact, pkg, .Block)
	signature, signature_error := retained_proc_type(artifact, params, results, "contextless")
	if !testing.expect_value(t, signature_error, Error.None) {return}
	owner, _ := artifact_symbol(artifact, "work", pkg, .Procedure, signature, false, {1, 0, 4})
	data := (^Retained_Checker_Data)(checker)
	prefix, prefix_error := retained_store_exact(data, 0, exact_string("api_"))
	if !testing.expect_value(t, prefix_error, Error.None) {return}
	input := Retained_Check_Input{checker = checker, retention_owner = owner, scratch = context.allocator}
	link := Retained_Procedure_Link{prefix = prefix, required = true, linkage = .Strong}
	saved := retained_generic_checkpoint(checker)
	report: Uncovered_Report
	testing.expect_value(t, retained_record_procedure_link(input, signature, link, &report), Error.None)
	testing.expect_value(t, retained_record_procedure_link(input, signature, link, &report), Error.None)
	if testing.expect_value(t, len(data.procedure_links), 1) {
		name, name_error := retained_foreign_link_string(data, data.procedure_links[0].name)
		testing.expect_value(t, name_error, Error.None)
		testing.expect_value(t, name, "api_work")
		testing.expect_value(t, data.procedure_links[0].linkage, Retained_Procedure_Linkage.Strong)
	}
	count, count_error := retention_root_count(artifact)
	testing.expect_value(t, count_error, Error.None)
	if testing.expect_value(t, count, 1) {
		root, root_error := retention_root_at(artifact, 0)
		testing.expect_value(t, root_error, Error.None)
		testing.expect_value(t, root, Retention_Root{symbol = owner, reason = .Required, span = {1, 0, 4}})
	}
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if testing.expect_value(t, trial_error, Error.None) {
		trial_data := (^Retained_Checker_Data)(trial)
		if testing.expect_value(t, len(trial_data.procedure_links), 1) {
			name, name_error := retained_foreign_link_string(trial_data, trial_data.procedure_links[0].name)
			testing.expect_value(t, name_error, Error.None)
			testing.expect_value(t, name, "api_work")
		}
		destroy_retained_checker(&trial)
	}
	destroy_artifact(&fork)
	retained_generic_rollback(checker, saved)
	testing.expect_value(t, len(data.procedure_links), 0)
	count, _ = retention_root_count(artifact)
	testing.expect_value(t, count, 0)
}
