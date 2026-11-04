package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(private="package")
retained_recursive_struct_test :: proc(t: ^testing.T, text: string, field_kind: semantic.Type_Kind, expected_size: u64) {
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
	declarations: [1]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 1) {return}
	testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
	files := [?]semantic.Retained_Declaration_File{{
		file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = declarations[0].declaration, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	first, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
	if field_kind == .Invalid {
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		kind, kind_error := semantic.symbol_kind(artifact, declarations[0].symbol)
		testing.expect_value(t, kind_error, semantic.Error.None)
		testing.expect_value(t, kind, semantic.Symbol_Kind.Constant)
		_, retry_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, retry_error, semantic.Error.Uncovered_Construct)
		return
	}
	if !testing.expect_value(t, error, semantic.Error.None) {return}
	testing.expect_value(t, first.mode, semantic.Addressing_Mode.Type)
	named, _ := semantic.type_info(artifact, first.type)
	testing.expect_value(t, named.kind, semantic.Type_Kind.Distinct)
	base, _ := semantic.type_info(artifact, named.elem_a)
	testing.expect_value(t, base.kind, semantic.Type_Kind.Struct)
	field, field_error := semantic.lookup_name(artifact, base.members, "next")
	if !testing.expect_value(t, field_error, semantic.Error.None) {return}
	field_type, _ := semantic.symbol_type(artifact, field)
	indirect, _ := semantic.type_info(artifact, field_type)
	testing.expect_value(t, indirect.kind, field_kind)
	if field_kind == .Proc {
		params, results: [1]semantic.Type_ID
		param_count, param_error := semantic.proc_param_types(artifact, field_type, params[:])
		result_count, result_error := semantic.proc_result_types(artifact, field_type, results[:])
		testing.expect_value(t, param_error, semantic.Error.None)
		testing.expect_value(t, result_error, semantic.Error.None)
		testing.expect_value(t, param_count, 1)
		testing.expect_value(t, result_count, 1)
		testing.expect_value(t, params[0], first.type)
		testing.expect_value(t, results[0], first.type)
	} else {
		recursive_elem := indirect.elem_b if field_kind == .Map else indirect.elem_a
		testing.expect_value(t, recursive_elem, first.type)
	}
	size, _, size_error := semantic.type_extent(artifact, first.type, input.description)
	testing.expect_value(t, size_error, semantic.Error.None)
	testing.expect_value(t, size, expected_size)
	again, again_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
	testing.expect_value(t, again_error, semantic.Error.None)
	testing.expect_value(t, again.type, first.type)
}

@(test)
retained_recursive_struct_indirect :: proc(t: ^testing.T) {
	retained_recursive_struct_test(t, "package p\nNode :: struct{next: ^Node}\n", .Pointer, 8)
	retained_recursive_struct_test(t, "package p\nNode :: struct{next: []Node}\n", .Slice, 16)
}

@(test)
retained_recursive_struct_inline_stays_uncovered :: proc(t: ^testing.T) {
	retained_recursive_struct_test(t, "package p\nNode :: struct{next: Node}\n", .Invalid, 0)
	retained_recursive_struct_test(t, "package p\nNode :: struct{next: [2]Node}\n", .Invalid, 0)
	retained_recursive_struct_test(t, "package p\nNode :: struct{next: ^Node, bad: Missing}\n", .Invalid, 0)
}

@(test)
retained_recursive_struct_map_value :: proc(t: ^testing.T) {
	retained_recursive_struct_test(t, "package p\nNode :: struct{next: map[int]Node}\n", .Map, 32)
	retained_recursive_struct_test(t, "package p\nNode :: struct{next: map[Node]int}\n", .Invalid, 0)
}

@(test)
retained_recursive_struct_multi_pointer :: proc(t: ^testing.T) {
	retained_recursive_struct_test(t, "package p\nNode :: struct{next: [^]Node}\n", .Multi_Pointer, 8)
	retained_recursive_struct_test(t, "package p\nNode :: (struct{next: ([^](Node))})\n", .Multi_Pointer, 8)
}

@(test)
retained_recursive_struct_dynamic_array :: proc(t: ^testing.T) {
	retained_recursive_struct_test(t, "package p\nNode :: struct{next: [dynamic]Node}\n", .Dynamic_Array, 40)
	retained_recursive_struct_test(t, "package p\nNode :: (struct{next: ([dynamic](Node))})\n", .Dynamic_Array, 40)
}

@(test)
retained_recursive_struct_procedure_signature :: proc(t: ^testing.T) {
	retained_recursive_struct_test(t, "package p\nNode :: struct{next: proc(x: Node) -> Node}\n", .Proc, 8)
	retained_recursive_struct_test(t, "package p\nNode :: (struct{next: (proc(x: (Node)) -> (Node))})\n", .Proc, 8)
	retained_recursive_struct_test(t, "package p\nNode :: struct{next: proc(x: Node, bad: Missing) -> Node}\n", .Invalid, 0)
}
