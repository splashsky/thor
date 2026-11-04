package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3decl_import_builtin.
@(test)
retained_builtin_import_preserves_universe_type_identity :: proc(t: ^testing.T) {
	text := "package p\na :: b.u8\nb :: b.rawptr\nc :: b.no_such_member\nd :: local.u8\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	builtin, _ := semantic.artifact_scope(artifact, universe, .Package)
	local, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	if !testing.expect_value(t, semantic.retained_initialize_builtin_package(checker, builtin), semantic.Error.None) {return}
	_, builtin_error := semantic.collect_retained_import(checker, file, builtin, "b", {1, 0, 1})
	_, local_error := semantic.collect_retained_import(checker, file, local, "local", {1, 0, 1})
	if !testing.expect(t, builtin_error == .None && local_error == .None) {return}
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator,
	}

	found := 0
	for node, i in nodes {
		if node.kind != .Selector_Expression {continue}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		value, error := semantic.check_retained_expression(input, &report)
		switch spelling {
		case "b.u8", "b.rawptr":
			if !testing.expectf(t, error == .None, "%s: %v", spelling, error) {return}
			name := spelling[2:]
			symbol, lookup_error := semantic.lookup_name(artifact, universe, name)
			if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
			universe_type, universe_error := semantic.symbol_type(artifact, symbol)
			testing.expect(t, universe_error == .None && value.mode == .Type && value.type == universe_type)
		case "b.no_such_member", "local.u8":
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		case:
			testing.expect(t, false)
		}
		found += 1
	}
	testing.expect_value(t, found, 4)
}

@(test)
retained_program_binds_virtual_builtin_import :: proc(t: ^testing.T) {
	text := "package p\nimport b \"base:builtin\"\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	files := [?]semantic.Retained_Program_File{{
		package_index = 0, snapshot = bundle.snapshot, tree = tree, declaration_capacity = len(nodes),
	}}
	imports: [1]semantic.Retained_Program_Import
	for node in nodes {
		if node.kind != .Name {continue}
		parent, parent_error := syntax.node(tree, node.parent)
		if parent_error == .None && parent.kind == .Import_Declaration {
			imports[0] = {file_index = 0, declaration = node.parent, name = "b", name_span = node.span, builtin = true}
		}
	}
	if !testing.expect(t, imports[0].declaration != 0) {return}
	input := semantic.Retained_Program_Input{
		package_count = 1, files = files[:], imports = imports[:], description = default_check_description(),
		options = {no_entry_point = true}, conditional_sources_complete = true, scratch = context.allocator,
	}
	result, error := semantic.retained_check_program(input)
	testing.expect(t, error == .Uncovered_Construct && result.stage == .Completeness)
	imports[0].intrinsics = true
	_, invalid := semantic.retained_check_program(input)
	testing.expect_value(t, invalid, semantic.Error.Invalid_Value)
}
