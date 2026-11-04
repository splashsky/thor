package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_scope_proof_requires_complete_unchanged_evidence :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "package p", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [3]syntax.Token{
		{kind = .Kw_Package, span = {1, 0, 7}},
		{kind = .Identifier, span = {1, 8, 9}, origin = 1},
		{kind = .EOF, span = {1, 9, 9}, origin = 2},
	}
	nodes := [2]syntax.Node{
		{kind = .File, span = {1, 0, 9}, tokens = {0, 3}},
		{kind = .Package_Clause, parent = 1, span = {1, 0, 9}, tokens = {0, 2}},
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
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	input := Retained_Check_Input{
		checker = checker, scope = file, node = 1, tree = tree, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
		declaration_files = files[:], conditional_sources_complete = true,
	}
	checker_data := (^Retained_Checker_Data)(checker)
	data, _ := artifact_data(artifact)
	pool := make([]u8, len(data.pool), context.allocator)
	defer delete(pool, context.allocator)
	copy(pool, data.pool[:])
	names := make([]string, len(checker_data.universe), context.allocator)
	defer delete(names, context.allocator)
	for binding, i in checker_data.universe {
		symbol := data.symbols[int(binding.symbol) - 1]
		names[i] = string(pool[int(symbol.name_off):int(symbol.name_off + symbol.name_len)])
	}
	evidence := Retained_Package_Scope_Evidence{
		selected_graph_complete = true, import_bindings_complete = true,
		universe_complete = true, universe_names = names,
	}
	complete, error := retained_package_bindings_complete(input, evidence)
	testing.expect(t, error == .None && complete)
	evidence.universe_complete = false
	complete, error = retained_package_bindings_complete(input, evidence)
	testing.expect(t, error == .None && !complete)
	evidence.universe_complete = true
	evidence.universe_names = names[:len(names) - 1]
	complete, error = retained_package_bindings_complete(input, evidence)
	testing.expect(t, error == .None && !complete)
	evidence.universe_names = names
	input.conditional_sources_complete = false
	complete, error = retained_package_bindings_complete(input, evidence)
	testing.expect(t, error == .None && !complete)
	input.conditional_sources_complete = true
	int_symbol, lookup_error := lookup_name(artifact, universe, "int")
	if !testing.expect_value(t, lookup_error, Error.None) {return}
	if !testing.expect_value(t, artifact_assign_symbol_kind(artifact, int_symbol, .Constant), Error.None) {return}
	complete, error = retained_package_bindings_complete(input, evidence)
	testing.expect(t, error == .None && !complete)
	if !testing.expect_value(t, artifact_assign_symbol_kind(artifact, int_symbol, .Type_Name), Error.None) {return}
	other, scope_error := artifact_scope(artifact, pkg, .File)
	if !testing.expect_value(t, scope_error, Error.None) {return}
	complete, error = retained_package_bindings_complete(input, evidence)
	testing.expect(t, error == .None && !complete)

	duplicate, duplicate_error := source.create_snapshot(2, "duplicate", "package p\nx: int\nx: int", context.allocator)
	if !testing.expect_value(t, duplicate_error, source.Error.None) {return}
	defer source.destroy_snapshot(&duplicate)
	duplicate_tokens := [9]syntax.Token{
		{kind = .Kw_Package, span = {2, 0, 7}},
		{kind = .Identifier, span = {2, 8, 9}, origin = 1},
		{kind = .Identifier, span = {2, 10, 11}, origin = 2},
		{kind = .Colon, span = {2, 11, 12}, origin = 3},
		{kind = .Identifier, span = {2, 13, 16}, origin = 4},
		{kind = .Identifier, span = {2, 17, 18}, origin = 5},
		{kind = .Colon, span = {2, 18, 19}, origin = 6},
		{kind = .Identifier, span = {2, 20, 23}, origin = 7},
		{kind = .EOF, span = {2, 23, 23}, origin = 8},
	}
	duplicate_nodes := [8]syntax.Node{
		{kind = .File, span = {2, 0, 23}, tokens = {0, 9}},
		{kind = .Package_Clause, parent = 1, span = {2, 0, 9}, tokens = {0, 2}},
		{kind = .Value_Declaration, parent = 1, span = {2, 10, 16}, tokens = {2, 5}},
		{kind = .Name, parent = 3, span = {2, 10, 11}, tokens = {2, 3}},
		{kind = .Type_Region, parent = 3, span = {2, 13, 16}, tokens = {4, 5}},
		{kind = .Value_Declaration, parent = 1, span = {2, 17, 23}, tokens = {5, 8}},
		{kind = .Name, parent = 6, span = {2, 17, 18}, tokens = {5, 6}},
		{kind = .Type_Region, parent = 6, span = {2, 20, 23}, tokens = {7, 8}},
	}
	duplicate_tree, duplicate_tree_error := syntax.create_tree(duplicate, duplicate_tokens[:], duplicate_nodes[:], context.allocator)
	if !testing.expect_value(t, duplicate_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&duplicate_tree)
	declarations: [2]Collected_Declaration
	collected, collect_error := collect_retained_pending_file_declarations(artifact, pkg, other, duplicate, duplicate_tree, declarations[:])
	if !testing.expect(t, collect_error == .None && collected.count == 2) {return}
	both_files := [?]Retained_Declaration_File{
		files[0], {file = 2, scope = other, snapshot = duplicate, tree = duplicate_tree},
	}
	input.declaration_files = both_files[:]
	enumerated, enumeration_error := retained_package_bindings_enumerated(input)
	testing.expect(t, enumeration_error == .None && enumerated)
	complete, error = retained_package_bindings_complete(input, evidence)
	testing.expect(t, error == .None && !complete)
}
