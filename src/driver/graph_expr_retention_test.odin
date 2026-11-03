package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3decl_lexical_constants.
@(test)
retained_identifier_references_record_declaring_owners :: proc(t: ^testing.T) {
	text := "package p\nx :: 1\ny :: x\nz :: y\nw :: z\nbad :: missing\nu :: T\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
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
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	declarations: [6]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 6) {return}
	for declaration in declarations {
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None) {return}
	}
	basic_symbol, _ := semantic.lookup_name(artifact, file, "int")
	basic_type, _ := semantic.symbol_type(artifact, basic_symbol)
	type_symbol, type_error := semantic.artifact_symbol(artifact, "T", pkg, .Type_Name, basic_type, false, {1, 0, 1})
	if !testing.expect_value(t, type_error, semantic.Error.None) {return}
	files := [?]semantic.Retained_Declaration_File{
		{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
		 number_reader = {user_data = &bundle, decode = graph_decode_number_literal}},
	}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	value, error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
	if !testing.expect_value(t, error, semantic.Error.None) ||
	   !testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant) {return}
	count, count_error := semantic.retention_dependency_count(artifact)
	testing.expect_value(t, count_error, semantic.Error.None)
	testing.expect_value(t, count, 2)
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	for expected, i in ([?]struct {owner, target: semantic.Symbol_ID, name: string}{
		{declarations[1].symbol, declarations[0].symbol, "x"},
		{declarations[2].symbol, declarations[1].symbol, "y"},
	}) {
		dependency, dependency_error := semantic.retention_dependency_at(artifact, i)
		testing.expect_value(t, dependency_error, semantic.Error.None)
		testing.expect_value(t, dependency.owner, expected.owner)
		testing.expect_value(t, dependency.symbol, expected.target)
		testing.expect_value(t, dependency.reason, semantic.Retention_Dependency_Reason.Reference)
		testing.expect_value(t, dependency.span.file, source.File_ID(1))
		testing.expect_value(t, dependency.span.end - dependency.span.start, u64(1))
		testing.expect_value(t, view.text[int(dependency.span.start):int(dependency.span.end)], expected.name)
	}
	for node, i in nodes {
		if node.kind != .Identifier_Expression {continue}
		name := view.text[int(node.span.start):int(node.span.end)]
		if name != "z" && name != "missing" && name != "T" {continue}
		input.node = syntax.Node_ID(i + 1)
		if name == "z" {
			_, no_owner_error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, no_owner_error, semantic.Error.None)
			count, _ = semantic.retention_dependency_count(artifact)
			testing.expect_value(t, count, 2)
			input.retention_owner = declarations[3].symbol
			for _ in 0..<2 {
				_, reference_error := semantic.check_retained_expression(input, &report)
				testing.expect_value(t, reference_error, semantic.Error.None)
			}
		} else if name == "missing" {
			input.retention_owner = declarations[4].symbol
			_, missing_error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, missing_error, semantic.Error.Uncovered_Construct)
		} else {
			input.retention_owner = declarations[5].symbol
			_, type_reference_error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, type_reference_error, semantic.Error.None)
		}
	}
	count, _ = semantic.retention_dependency_count(artifact)
	testing.expect_value(t, count, 4)
	for expected, i in ([?]struct {owner, target: semantic.Symbol_ID}{
		{declarations[3].symbol, declarations[2].symbol},
		{declarations[5].symbol, type_symbol},
	}) {
		dependency, dependency_error := semantic.retention_dependency_at(artifact, i + 2)
		testing.expect_value(t, dependency_error, semantic.Error.None)
		testing.expect_value(t, dependency.owner, expected.owner)
		testing.expect_value(t, dependency.symbol, expected.target)
		testing.expect_value(t, dependency.reason, semantic.Retention_Dependency_Reason.Reference)
	}
}
