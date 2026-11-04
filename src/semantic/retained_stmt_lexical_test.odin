package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3stmt_lexical_signature_bindings.
@(test)
retained_body_lexical_proof_checks_signature_bindings :: proc(t: ^testing.T) {
	spec := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Procedure_Expression, 1}, {.Block_Statement, 2},
		{.Expression_Statement, 3}, {.Expression_List, 4}, {.Identifier_Expression, 5},
	}
	snapshot, tree, valid := retained_flow_test_tree(spec[:])
	if !testing.expect(t, valid) {return}
	defer source.destroy_snapshot(&snapshot)
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	file_package, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, file_package, .File)
	procedure, _ := artifact_scope(artifact, file, .Procedure)
	block, _ := artifact_scope(artifact, procedure, .Block)
	params, _ := artifact_scope(artifact, file, .Block)
	results, _ := artifact_scope(artifact, file, .Block)
	testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
	integer, _ := retained_typed_basic(artifact, .Int)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "arg", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "result", integer, {}), Error.None)
	signature, signature_error := retained_proc_type(artifact, params, results, "")
	if !testing.expect_value(t, signature_error, Error.None) {return}
	body := Retained_Lexical_Body_Data{tree = tree, snapshot = snapshot, body = 3,
	                                   procedure_scope = procedure, signature = signature}
	body.scopes = make([dynamic]Retained_Lexical_Scope, 0, 0, context.allocator)
	defer delete(body.scopes)
	input := Retained_Check_Input{
		checker = checker, tree = tree, snapshot = snapshot, scope = block, node = 6,
		enclosing_procedure = signature, lexical_body = Retained_Lexical_Body(&body), scratch = context.allocator,
	}
	testing.expect_value(t, retained_body_note_lexical_scope(input, procedure, 3), Error.None)
	testing.expect_value(t, retained_body_note_lexical_scope(input, block, 3), Error.None)
	proven, proof_error := retained_body_lexical_bindings_proven(input)
	testing.expect_value(t, proof_error, Error.None)
	testing.expect(t, !proven)
	testing.expect_value(t, retained_body_bind_signature(input, signature, procedure), Error.None)
	proven, proof_error = retained_body_lexical_bindings_proven(input)
	testing.expect_value(t, proof_error, Error.None)
	testing.expect(t, proven)
	input.conditional_lookup_guard = true
	input.unverified_package_scope = true
	report: Uncovered_Report
	local, lookup_error := retained_lookup_checked(input, "arg", &report)
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect(t, local != 0)
	_, lookup_error = retained_lookup_checked(input, "int", &report)
	testing.expect_value(t, lookup_error, Error.Uncovered_Construct)
	other, _ := artifact_scope(artifact, procedure, .Block)
	input.scope = other
	proven, proof_error = retained_body_lexical_bindings_proven(input)
	testing.expect_value(t, proof_error, Error.None)
	testing.expect(t, !proven)
	input.scope = block
	_, extra_error := artifact_symbol(artifact, "extra", procedure, .Variable, integer, false, {})
	testing.expect_value(t, extra_error, Error.None)
	proven, proof_error = retained_body_lexical_bindings_proven(input)
	testing.expect_value(t, proof_error, Error.None)
	testing.expect(t, !proven)
}
