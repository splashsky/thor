package semantic

import "../source"
import "../syntax"
import "core:testing"

// Reference: m3_typeid_private_file.
@(test)
retained_private_typeid_requires_authoritative_source_path :: proc(t: ^testing.T) {
	text := "package main\nE"
	snapshot, source_error := source.create_snapshot(1, "hidden.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Package, span = {1, 0, 7}},
		{kind = .Identifier, span = {1, 8, 12}},
		{kind = .Identifier, span = {1, 13, 14}},
		{kind = .EOF, span = {1, 14, 14}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 14}, tokens = {0, 4}},
		{kind = .Package_Clause, parent = 1, span = {1, 0, 12}, tokens = {0, 2}},
		{kind = .Name, parent = 2, span = {1, 8, 12}, tokens = {1, 2}},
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
	pkg, _ := artifact_scope(artifact, 0, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	symbol, _ := artifact_symbol(artifact, "E", file, .Constant, 0, true, {1, 13, 14})
	integer, _ := retained_typed_basic(artifact, .Int)
	named, _ := artifact_distinct(artifact, integer)
	paths := [?]Retained_Source_Location_File{{file = 1, path = `C:\work\hidden.odin`}, {file = 1, path = `C:\other\hidden.odin`}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = snapshot,
		scratch = context.allocator, source_location_files = paths[:1],
	}
	found, error := retained_typeid_bind_package_declaration(input, named, symbol)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !found)
	input.typeid_source_paths_proven = true
	input.source_location_files = paths[:]
	_, error = retained_typeid_bind_package_declaration(input, named, symbol)
	testing.expect_value(t, error, Error.Invalid_Value)
	input.source_location_files = paths[:1]
	found, error = retained_typeid_bind_package_declaration(input, named, symbol)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, found)
	value, value_error := retained_typeid_value(artifact, named, .Canonical_SipHash24, false, context.allocator)
	testing.expect_value(t, value_error, Error.None)
	testing.expect_value(t, value, u64(9437325520569527809))
}
