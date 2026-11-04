package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_qualified_types_in_constructors :: proc(t: ^testing.T) {
	first := check_text("a.odin", "package p\nA :: q.B\nP :: ^q.B\nMP :: [^]q.B\nS :: []q.B\nD :: [dynamic]q.B\nR :: [3](q.B)\nM :: map[q.B]q.B\nF :: proc(p: q.B) -> ^q.B\nX :: ^q.V\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&first)
	second := check_text("b.odin", "package q\nB :: struct {x: int}\nV :: 42\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
	defer check_free(&second)
	bundles := [?]^Check_Bundle{&first, &second}
	trees: [2]syntax.Tree
	defer for &tree in trees {syntax.destroy_tree(&tree)}
	for bundle, i in bundles {
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		error: syntax.Error
		trees[i], error = syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, error, syntax.Error.None) {return}
	}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	child, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	child_file, _ := semantic.artifact_scope(artifact, child, .File)
	description := default_check_description()
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None)
	_, import_error := semantic.collect_retained_import(checker, file, child, "q", {1, 0, 1})
	testing.expect_value(t, import_error, semantic.Error.None)
	local: [9]semantic.Collected_Declaration
	imported: [2]semantic.Collected_Declaration
	local_count, local_error := semantic.collect_file_declarations(artifact, pkg, file, first.snapshot, trees[0], local[:])
	child_count, child_error := semantic.collect_file_declarations(artifact, child, child_file, second.snapshot, trees[1], imported[:])
	if !testing.expect(t, local_error == .None && local_count.count == len(local) &&
	                   child_error == .None && child_count.count == len(imported)) {return}
	for declaration in local {
		testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
	}
	for declaration in imported {
		testing.expect_value(t, semantic.retained_register_declaration(checker, child_file, declaration), semantic.Error.None)
	}
	files := [?]semantic.Retained_Declaration_File{
		{file = 1, scope = file, snapshot = first.snapshot, tree = trees[0], number_reader = {user_data = &first, decode = graph_decode_number_literal}},
		{file = 2, scope = child_file, snapshot = second.snapshot, tree = trees[1], number_reader = {user_data = &second, decode = graph_decode_number_literal}},
	}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = trees[0], scope = file, snapshot = first.snapshot, node = 1,
		description = description, scratch = context.allocator, declaration_files = files[:],
		number_reader = {user_data = &first, decode = graph_decode_number_literal},
	}
	report: semantic.Uncovered_Report
	first_pointer, pointer_error := semantic.retained_resolve_declaration(input, local[1].symbol, &report)
	testing.expect_value(t, pointer_error, semantic.Error.None)
	testing.expect_value(t, first_pointer.mode, semantic.Addressing_Mode.Type)
	alias, alias_error := semantic.retained_resolve_declaration(input, local[0].symbol, &report)
	if !testing.expect_value(t, alias_error, semantic.Error.None) {return}
	testing.expect_value(t, alias.mode, semantic.Addressing_Mode.Type)
	kinds := [?]semantic.Type_Kind{.Pointer, .Multi_Pointer, .Slice, .Dynamic_Array, .Array, .Map}
	for expected, i in kinds {
		value, error := semantic.retained_resolve_declaration(input, local[i + 1].symbol, &report)
		if !testing.expect_value(t, error, semantic.Error.None) {continue}
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Type)
		info, info_error := semantic.type_info(artifact, value.type)
		if !testing.expect_value(t, info_error, semantic.Error.None) {continue}
		testing.expect_value(t, info.kind, expected)
		equal, equal_error := semantic.types_equal(artifact, info.elem_a, alias.type)
		testing.expect_value(t, equal_error, semantic.Error.None)
		testing.expect(t, equal)
		if expected == .Map {
			equal_value, value_error := semantic.types_equal(artifact, info.elem_b, alias.type)
			testing.expect_value(t, value_error, semantic.Error.None)
			testing.expect(t, equal_value)
		}
	}
	procedure, procedure_error := semantic.retained_resolve_declaration(input, local[7].symbol, &report)
	if testing.expect_value(t, procedure_error, semantic.Error.None) {
		testing.expect_value(t, procedure.mode, semantic.Addressing_Mode.Type)
		nominal, nominal_error := semantic.type_info(artifact, procedure.type)
		if testing.expect_value(t, nominal_error, semantic.Error.None) {
			testing.expect_value(t, nominal.kind, semantic.Type_Kind.Distinct)
			signature, signature_error := semantic.type_info(artifact, nominal.elem_a)
			if testing.expect_value(t, signature_error, semantic.Error.None) {
				testing.expect_value(t, signature.kind, semantic.Type_Kind.Proc)
				parameter, lookup_error := semantic.lookup_name(artifact, signature.params, "p")
				if testing.expect_value(t, lookup_error, semantic.Error.None) {
					parameter_type, type_error := semantic.symbol_type(artifact, parameter)
					testing.expect_value(t, type_error, semantic.Error.None)
					equal, equal_error := semantic.types_equal(artifact, parameter_type, alias.type)
					testing.expect_value(t, equal_error, semantic.Error.None)
					testing.expect(t, equal)
				}
			}
		}
	}
	_, value_error := semantic.retained_resolve_declaration(input, local[8].symbol, &report)
	testing.expect_value(t, value_error, semantic.Error.Uncovered_Construct)
}
