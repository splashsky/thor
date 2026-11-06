package semantic

import "core:testing"

@(test)
retained_type_proof_tracks_interleaved_scope_mutation_and_rollback :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	pkg, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, pkg, .Block)
	other, _ := artifact_scope(artifact, pkg, .Block)
	integer, _ := retained_typed_basic(artifact, .Int)
	_, _ = artifact_symbol(artifact, "first", fields, .Variable, integer, false, {})
	_, _ = artifact_symbol(artifact, "unrelated", other, .Variable, 0, false, {})
	_, _ = artifact_symbol(artifact, "second", fields, .Variable, integer, false, {})
	record, record_error := retained_struct_type(artifact, fields)
	if !testing.expect_value(t, record_error, Error.None) {return}
	data := (^Artifact_Data)(artifact)
	path: [65]Type_ID
	testing.expect(t, retained_type_proven(data, record, &path, 0))
	checkpoint := retained_generic_checkpoint(checker)
	bad, _ := artifact_symbol(artifact, "bad", fields, .Variable, 0, false, {})
	testing.expect(t, !retained_type_proven(data, record, &path, 0))
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	retained_generic_rollback(checker, checkpoint)
	testing.expect(t, retained_type_proven(data, record, &path, 0))
	reused, _ := artifact_symbol(artifact, "replacement", fields, .Variable, integer, false, {})
	testing.expect_value(t, reused, bad)
	testing.expect(t, retained_type_proven(data, record, &path, 0))
	testing.expect(t, !retained_type_proven((^Artifact_Data)(fork), record, &path, 0))
}

@(test)
retained_type_proof_preserves_interleaved_signature_order :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	pkg, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, pkg, .Block)
	results, _ := artifact_scope(artifact, pkg, .Block)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "a", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "first", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "b", boolean, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "second", boolean, {}), Error.None)
	signature, signature_error := retained_proc_type(artifact, params, results, "")
	if !testing.expect_value(t, signature_error, Error.None) {return}
	data := (^Artifact_Data)(artifact)
	path: [65]Type_ID
	testing.expect(t, retained_type_proven(data, signature, &path, 0))
	result_type := data.types[int(signature) - 1].elem_a
	for &tuple in data.tuples {
		if tuple.owner != result_type {continue}
		a, b := tuple.start, tuple.start + 1
		data.tuple_elements[a], data.tuple_elements[b] = data.tuple_elements[b], data.tuple_elements[a]
		break
	}
	testing.expect(t, !retained_type_proven(data, signature, &path, 0))
}
