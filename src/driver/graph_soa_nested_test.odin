package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_nested_soa_layout :: proc(t: ^testing.T) {
	text := "package p\nS :: struct{x:int, y:u8}\nT :: #soa[2]#soa[3]S\nU :: #soa[2]#soa[]S\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
	defer check_free(&bundle)
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, _ := semantic.create_artifact(context.allocator)
	defer semantic.destroy_artifact(&artifact)
	checker, _ := semantic.create_retained_checker(artifact, context.allocator)
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [3]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect(t, collection_error == .None && collected.count == 3) {return}
	for declaration in declarations {
		testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
	}
	files := [?]semantic.Retained_Declaration_File{{
		file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	report: semantic.Uncovered_Report
	for expected, i in ([?]u64{56, 48}) {
		operand, error := semantic.retained_resolve_declaration(input, declarations[i + 1].symbol, &report)
		if !testing.expectf(t, error == .None, "nested SOA %d: %v at %v", i, error, report.first_kind) {continue}
		testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Type)
		size, alignment, extent_error := semantic.type_extent(artifact, operand.type, input.description)
		testing.expect_value(t, extent_error, semantic.Error.None)
		testing.expect_value(t, size, expected)
		testing.expect_value(t, alignment, u64(8))
		info, info_error := semantic.type_info(artifact, operand.type)
		testing.expect_value(t, info_error, semantic.Error.None)
		field, field_error := semantic.lookup_name(artifact, info.members, "y")
		testing.expect_value(t, field_error, semantic.Error.None)
		offset, offset_error := semantic.field_offset(artifact, operand.type, field, input.description)
		testing.expect_value(t, offset_error, semantic.Error.None)
		expected_offset := u64(48) if i == 0 else u64(16)
		testing.expect_value(t, offset, expected_offset)
	}
}
