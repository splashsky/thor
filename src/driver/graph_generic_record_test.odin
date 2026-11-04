package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_record_type_parameter.
@(test)
retained_generic_record_from_parsed_declaration :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nBox :: struct(T: typeid) {value: T}\nx :: Box(i32)\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	call := syntax.Node_ID(0)
	for node, i in nodes {
		if node.kind == .Call_Expression {call = syntax.Node_ID(i + 1)}
	}
	if !testing.expect(t, call != 0) {return}
	artifact, _ := semantic.create_artifact(context.allocator)
	defer semantic.destroy_artifact(&artifact)
	checker, _ := semantic.create_retained_checker(artifact, context.allocator)
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [2]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 2) {return}
	testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = call, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	value, error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, value.mode, semantic.Addressing_Mode.Type)
	again, again_error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, again_error, semantic.Error.None)
	testing.expect_value(t, again.type, value.type)
}
