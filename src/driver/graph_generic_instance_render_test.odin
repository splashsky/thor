package driver

import "../semantic"
import "../syntax"
import "core:mem"
import "core:testing"

// Reference: m3generics_record_instance_render.
@(test)
retained_generic_record_names_from_parsed_instances :: proc(t: ^testing.T) {
	text := "package main\nMaybe :: union(T: typeid) {T, string}\nPair :: struct(T, U: typeid) {a: T, b: U}\nCount :: struct($N: int) {a: [N]int}\nm :: Maybe(int)\np :: Pair(int, string)\nc :: Count(3)\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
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
	declarations: [6]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 6) {return}
	for declaration in declarations[:3] {
		testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
	}
	reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = reader}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:], number_reader = reader,
	}
	report: semantic.Uncovered_Report
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	expected := [?]string{"Maybe($T=int)", "Pair($T=int, $U=string)", "Count($N=3)"}
	count := 0
	for node, index in nodes {
		if node.kind != .Call_Expression {continue}
		if count >= len(expected) {testing.expect(t, false); break}
		input.node = syntax.Node_ID(index + 1)
		value, error := semantic.check_retained_expression(input, &report)
		testing.expectf(t, error == .None, "call %v: %v at %v", count, error, report.first_kind)
		if error == .None {
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Type)
			spelling, ok := semantic.render_member_type(artifact, value.type, input.description, scratch)
			testing.expect(t, ok)
			testing.expect_value(t, spelling, expected[count])
		}
		count += 1
	}
	testing.expect_value(t, count, len(expected))
}
