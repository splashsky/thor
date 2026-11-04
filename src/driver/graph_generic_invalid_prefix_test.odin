package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_group_invalid_c_vararg.
@(test)
retained_generic_group_does_not_publish_invalid_c_vararg :: proc(t: ^testing.T) {
	text := "package main\na :: proc(#c_vararg x: int, y: $T) -> T {return y}\nb :: proc(x: int, y: bool) -> int {return x}\ng :: proc{a, b}\nmain :: proc() {}\n"
	bundle := check_text("main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [4]semantic.Collected_Declaration
	reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 4) {return}
	for declaration in declarations {testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot, node = declarations[1].declaration,
		retention_owner = declarations[1].symbol,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	signature, _, _, signature_error := semantic.retained_prepare_entity_procedure(input, declarations[1].symbol, &report)
	if !testing.expect_value(t, signature_error, semantic.Error.None) {return}
	testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declarations[1].symbol, signature), semantic.Error.None)
	testing.expect_value(t, semantic.retained_register_resolved_entity(checker, declarations[1].symbol, .Value), semantic.Error.None)
	input.node, input.retention_owner = declarations[2].declaration, 0
	_, error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	kind, kind_error := semantic.symbol_kind(artifact, declarations[2].symbol)
	testing.expect_value(t, kind_error, semantic.Error.None)
	testing.expect_value(t, kind, semantic.Symbol_Kind.Constant)
}
