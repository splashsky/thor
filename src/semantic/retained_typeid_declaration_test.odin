package semantic

import "../source"
import "../syntax"
import "core:testing"

// Reference: m3_typeid_package and m3_typeid_package_wrapped.
@(test)
retained_typeid_package_declaration_provenance :: proc(t: ^testing.T) {
	for example in ([?]struct {package_name, text: string, value: u64}{
		{"main", "package main\nE", 14079016571532950362},
		{"child", "package child\nE", 9897791384193187344},
	}) {
		text := example.text
		name_start := u64(len("package "))
		name_end := name_start + u64(len(example.package_name))
		snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Kw_Package, span = {1, 0, 7}, origin = 0},
			{kind = .Identifier, span = {1, name_start, name_end}, origin = 1},
			{kind = .Identifier, span = {1, name_end + 1, name_end + 2}, origin = 2},
			{kind = .EOF, span = {1, name_end + 2, name_end + 2}, origin = 3},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, name_end + 2}, tokens = {0, 4}},
			{kind = .Package_Clause, parent = 1, span = {1, 0, name_end}, tokens = {0, 2}},
			{kind = .Name, parent = 2, span = {1, name_start, name_end}, tokens = {1, 2}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		package_scope, _ := artifact_scope(artifact, 0, .Package)
		file_scope, _ := artifact_scope(artifact, package_scope, .File)
		symbol, _ := artifact_symbol(artifact, "E", package_scope, .Constant, 0, false, {1, name_end + 1, name_end + 2})
		integer, _ := retained_typed_basic(artifact, .Int)
		named, _ := artifact_distinct(artifact, integer)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		input := Retained_Check_Input{checker = checker, tree = tree, scope = file_scope, snapshot = snapshot, scratch = context.allocator}
		found, bind_error := retained_typeid_bind_package_declaration(input, named, symbol)
		testing.expect_value(t, bind_error, Error.None)
		testing.expect(t, found)
		value, value_error := retained_typeid_value(artifact, named, false, context.allocator)
		testing.expect_value(t, value_error, Error.None)
		testing.expect_value(t, value, example.value)
		private, _ := artifact_symbol(artifact, "E", file_scope, .Constant, 0, true, {1, name_end + 1, name_end + 2})
		unknown, _ := artifact_distinct(artifact, integer)
		found, bind_error = retained_typeid_bind_package_declaration(input, unknown, private)
		testing.expect_value(t, bind_error, Error.None)
		testing.expect(t, !found)
		_, value_error = retained_typeid_value(artifact, unknown, false, context.allocator)
		testing.expect_value(t, value_error, Error.Uncovered_Construct)
	}
}
