package semantic

import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_program_registers_selected_promoted_types :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "T::int", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 6}},
		{kind = .EOF, span = {1, 6, 6}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 6}, tokens = {0, 5}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 6}, tokens = {0, 4}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 6}, tokens = {3, 4}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 6}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 3, 6}, tokens = {3, 4}},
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
	declarations: [1]Collected_Declaration
	collected, collection_error := collect_retained_pending_file_declarations(artifact, pkg, file, snapshot, tree, declarations[:])
	if !testing.expect_value(t, collection_error, Error.None) || !testing.expect_value(t, collected.count, 1) {return}
	declaration := declarations[0]
	if !testing.expect_value(t, retained_register_entity_declaration(checker, file, declaration), Error.None) {return}
	if !testing.expect_value(t, artifact_assign_symbol_kind(artifact, declaration.symbol, .Type_Name), Error.None) {return}
	input := Retained_Program_File{snapshot = snapshot, tree = tree}
	_, error := retained_program_register_declarations(checker, input, file, declarations[:], false, true)
	testing.expect_value(t, error, Error.None)
	data := (^Retained_Checker_Data)(checker)
	if !testing.expect_value(t, len(data.declarations), 1) {return}
	testing.expect(t, data.declarations[0].conditional_selected)
}
