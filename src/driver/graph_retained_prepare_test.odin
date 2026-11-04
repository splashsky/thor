package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_prepare_registered_source_procedure :: proc(t: ^testing.T) {
	text := "package p\nsimple :: proc() {}\ntyped :: proc(x: int) {}\nwrapped :: (proc() {})\n@(require_results) attributed :: proc() {}\nforeign { foreign_func :: proc() --- }\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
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
	declarations: [16]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_pending_file_declarations(
		artifact, pkg, file, bundle.snapshot, tree, declarations[:],
		{user_data = &bundle, decode = graph_decode_text_literal},
	)
	if !testing.expect_value(t, collect_error, semantic.Error.None) {return}
	if !testing.expect(t, collected.count > 0) {return}
	contexts := [?]semantic.Retained_Declaration_File{{
		file = declarations[0].file, scope = file, snapshot = bundle.snapshot, tree = tree,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}}
	for declaration in declarations[:collected.count] {
		kind, kind_error := semantic.symbol_kind(artifact, declaration.symbol)
		if !testing.expect_value(t, kind_error, semantic.Error.None) {return}
		if kind != .Procedure {continue}
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None) {return}
	}
	simple_decl: semantic.Collected_Declaration
	typed_decl: semantic.Collected_Declaration
	seen: [5]bool
	for declaration in declarations[:collected.count] {
		name, name_error := semantic.symbol_name(artifact, declaration.symbol)
		if !testing.expect_value(t, name_error, semantic.Error.None) {return}
		switch name {
		case "simple": seen[0] = true; simple_decl = declaration
		case "typed": seen[1] = true; typed_decl = declaration
		case "wrapped": seen[2] = true
		case "attributed": seen[3] = true
		case "foreign_func": seen[4] = true
		}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = declaration.declaration,
			snapshot = bundle.snapshot, description = description, scratch = context.allocator,
			declaration_files = contexts[:], retention_owner = declaration.symbol,
		}
		report: semantic.Uncovered_Report
		signature, body, error := semantic.retained_prepare_scope_independent_procedure(input, &report)
		if name == "simple" || name == "wrapped" {
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect(t, signature != 0 && body != 0)
			body_node, body_error := syntax.node(tree, body)
			if !testing.expect_value(t, body_error, syntax.Error.None) {return}
			testing.expect_value(t, body_node.kind, syntax.Kind.Block_Statement)
			region, region_error := syntax.node(tree, body_node.parent)
			if !testing.expect_value(t, region_error, syntax.Error.None) {return}
			procedure, procedure_error := syntax.node(tree, region.parent)
			if !testing.expect_value(t, procedure_error, syntax.Error.None) {return}
			testing.expect_value(t, procedure.kind, syntax.Kind.Procedure_Expression)
			decl_node, decl_error := syntax.node(tree, declaration.declaration)
			if !testing.expect_value(t, decl_error, syntax.Error.None) {return}
			testing.expect(t, procedure.span.start >= decl_node.span.start && procedure.span.end <= decl_node.span.end)
			symbol_type, type_error := semantic.symbol_type(artifact, declaration.symbol)
			testing.expect_value(t, type_error, semantic.Error.None)
			testing.expect_value(t, symbol_type, semantic.Type_ID(0))
		} else {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, signature, semantic.Type_ID(0))
			testing.expect_value(t, body, syntax.Node_ID(0))
		}
	}
	for found in seen {
		testing.expect(t, found)
	}
	if simple_decl.symbol == 0 || typed_decl.symbol == 0 {return}
	mismatched := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = simple_decl.declaration,
		snapshot = bundle.snapshot, description = description, scratch = context.allocator,
		declaration_files = contexts[:], retention_owner = typed_decl.symbol,
	}
	report: semantic.Uncovered_Report
	signature, body, error := semantic.retained_prepare_scope_independent_procedure(mismatched, &report)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, signature, semantic.Type_ID(0))
	testing.expect_value(t, body, syntax.Node_ID(0))
}
