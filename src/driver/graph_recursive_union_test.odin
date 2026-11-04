package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_recursive_named_union :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, count: int}{
		{"package p\nU :: union{^U, int}\n", 1},
		{"package p\nU :: (union{(^(U)), (int)})\n", 1},
		{"package p\nU :: union{^S, int}\nS :: struct{u: ^U}\n", 2},
		{"package p\nU :: (union{(^(S)), (int)})\nS :: (struct{u: (^(U))})\n", 2},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [2]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, example.count) {return}
		for declaration in declarations[:example.count] {
			testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		}
		report: semantic.Uncovered_Report
		first, first_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		if testing.expect_value(t, first_error, semantic.Error.None) {
			target := first.type
			if example.count == 2 {
				second, second_error := semantic.retained_resolve_declaration(input, declarations[1].symbol, &report)
				testing.expect_value(t, second_error, semantic.Error.None)
				target = second.type
				named_struct, _ := semantic.type_info(artifact, second.type)
				structure, _ := semantic.type_info(artifact, named_struct.elem_a)
				field, _ := semantic.lookup_name(artifact, structure.members, "u")
				field_type, _ := semantic.symbol_type(artifact, field)
				pointer, _ := semantic.type_info(artifact, field_type)
				testing.expect_value(t, pointer.elem_a, first.type)
			}
			named, _ := semantic.type_info(artifact, first.type)
			variants: [2]semantic.Type_ID
			count, variant_error := semantic.union_variant_types(artifact, named.elem_a, variants[:])
			testing.expect_value(t, variant_error, semantic.Error.None)
			testing.expect_value(t, count, 2)
			pointer, _ := semantic.type_info(artifact, variants[0])
			testing.expect_value(t, pointer.kind, semantic.Type_Kind.Pointer)
			testing.expect_value(t, pointer.elem_a, target)
			size, _, size_error := semantic.type_extent(artifact, first.type, input.description)
			testing.expect_value(t, size_error, semantic.Error.None)
			testing.expect_value(t, size, u64(16))
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
