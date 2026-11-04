package semantic

import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3_array_count_proof_accept and m3_array_count_proof_reject.
@(test)
retained_array_count_proof_fails_closed_in_composites :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	byte_type, _ := retained_typed_basic(artifact, .U8)
	small, _ := artifact_array(artifact, byte_type, 32767)
	large, _ := artifact_array(artifact, byte_type, 268435456)
	pointer, _ := artifact_pointer(artifact, large)
	fixed, _ := retained_fixed_dynamic_array(artifact, byte_type, 268435456)
	data, _ := artifact_data(artifact)
	path: [65]Type_ID
	testing.expect(t, retained_type_proven(data, small, &path, 0))
	testing.expect(t, !retained_type_proven(data, large, &path, 0))
	testing.expect(t, !retained_type_proven(data, pointer, &path, 0))
	testing.expect(t, !retained_type_proven(data, fixed, &path, 0))
	_, typeid_error := retained_typeid_value(artifact, large, .Canonical_SipHash24, false, context.allocator)
	testing.expect_value(t, typeid_error, Error.Uncovered_Construct)
}

@(test)
retained_array_resolution_does_not_accept_unproven_counts :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, digits: []u8, error: Error}{
		{"[32767]u8", []u8{3, 2, 7, 6, 7}, .None},
		{"[268435456]u8", []u8{2, 6, 8, 4, 3, 5, 4, 5, 6}, .Uncovered_Construct},
	}) {
		text := example.text
		count_end := u64(len(text) - 3)
		end := u64(len(text))
		snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Open_Bracket, span = {1, 0, 1}},
			{kind = .Integer, span = {1, 1, count_end}},
			{kind = .Close_Bracket, span = {1, count_end, count_end + 1}},
			{kind = .Identifier, span = {1, count_end + 1, end}},
			{kind = .EOF, span = {1, end, end}},
		}

		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 5}},
			{kind = .Array_Type, parent = 1, span = {1, 0, end}, tokens = {0, 4}},
			{kind = .Type_Parameters, parent = 2, span = {1, 0, count_end + 1}, tokens = {0, 3}},
			{kind = .Literal_Expression, parent = 3, span = {1, 1, count_end}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 2, span = {1, count_end + 1, end}, tokens = {3, 4}},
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
		universe, _ := artifact_scope(artifact, 0, .Universe)
		description := target.windows_amd64()
		testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
		scope, _ := artifact_scope(artifact, universe, .File)
		number := literal.Number{kind = .Integer, base = 10, digits = example.digits}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
			number_reader = {user_data = &number, decode = retained_literal_test_operand_number},
		}
		report: Uncovered_Report
		_, error := retained_resolve_type(input, &report)
		testing.expect_value(t, error, example.error)
	}
}

@(test)
retained_sparse_enumerated_array_requires_proven_span :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	integer, _ := retained_typed_basic(artifact, .Int)
	members, _ := artifact_scope(artifact, 0, .Block)
	enum_type, _ := retained_enum_type(artifact, members, integer, description)
	_, _ = retained_enum_add(artifact, enum_type, 0, "A", exact_test_int("0"), false, {}, description, context.allocator)
	_, _ = retained_enum_add(artifact, enum_type, 0, "B", exact_test_int("32767"), false, {}, description, context.allocator)
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	_, error := retained_enumerated_array(artifact, integer, enum_type, context.allocator, true)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
