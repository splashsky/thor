package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_program_collection_fails_closed :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "{}", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}},
		{kind = .Close_Brace, span = {1, 1, 2}},
		{kind = .EOF, span = {1, 2, 2}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 2}, tokens = {0, 3}},
		{kind = .Region, parent = 1, span = {1, 0, 2}, tokens = {0, 2}},
		{kind = .Block_Statement, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	files := [?]Retained_Program_File{{package_index = 0, snapshot = snapshot, tree = tree, declaration_capacity = len(nodes)}}
	input := Retained_Program_Input{package_count = 1, files = files[:], description = target.windows_amd64(), scratch = context.allocator}
	result, error := retained_check_program(input)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, Retained_Program_Stage.Collection)
	testing.expect_value(t, result.first_kind, syntax.Kind.Region)
	testing.expect_value(t, result.first, source.Span{1, 0, 2})
	input.files[0].package_index = 1
	_, invalid := retained_check_program(input)
	testing.expect_value(t, invalid, Error.Invalid_Value)
}

@(test)
retained_program_empty_collection_is_not_success :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{{kind = .EOF, span = {1, 0, 0}}}
	nodes := [?]syntax.Node{{kind = .File, span = {1, 0, 0}, tokens = {0, 1}}}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	files := [?]Retained_Program_File{{package_index = 0, snapshot = snapshot, tree = tree, declaration_capacity = 1}}
	result, error := retained_check_program({package_count = 1, files = files[:], description = target.windows_amd64(), scratch = context.allocator})
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, Retained_Program_Stage.Completeness)
	testing.expect_value(t, result.first_kind, syntax.Kind.File)
}
