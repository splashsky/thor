package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3_type_valued_alias and m3_type_valued_alias_wrapped.
@(test)
retained_type_valued_aliases_preserve_checked_type :: proc(t: ^testing.T) {
	for text in ([2]string{
		"package p\nA :: type_of(ODIN_DEFAULT_CALLING_CONVENTION)\nN: int : 1\nB :: type_of(N)\n",
		"package p\nA :: (type_of((ODIN_DEFAULT_CALLING_CONVENTION)))\nN: int : 1\nB :: (type_of((N)))\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		declarations: [3]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect(t, collect_error == .None && collected.count == 3) {
			semantic.destroy_retained_checker(&checker); semantic.destroy_artifact(&artifact); syntax.destroy_tree(&tree); check_free(&bundle); return
		}
		for declaration in declarations {
			testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
		}
		reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = reader}}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot, number_reader = reader,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		}
		report: semantic.Uncovered_Report
		for position, i in ([2]int{0, 2}) {
			declaration := declarations[position]
			value, error := semantic.retained_resolve_declaration(input, declaration.symbol, &report)
			if !testing.expectf(t, error == .None, "alias %d: %v at %v", i, error, report.first_kind) {continue}
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Type)
			testing.expect_value(t, value.symbol, declaration.symbol)
			kind, kind_error := semantic.symbol_kind(artifact, declaration.symbol)
			alias, alias_error := semantic.symbol_alias(artifact, declaration.symbol)
			testing.expect_value(t, kind_error, semantic.Error.None)
			testing.expect_value(t, kind, semantic.Symbol_Kind.Type_Name)
			testing.expect_value(t, alias_error, semantic.Error.None)
			testing.expect(t, alias)
			name := "ODIN_DEFAULT_CALLING_CONVENTION" if i == 0 else "int"
			expected_symbol, _ := semantic.lookup_name(artifact, file, name)
			expected_type, _ := semantic.symbol_type(artifact, expected_symbol)
			equal, equal_error := semantic.types_equal(artifact, value.type, expected_type)
			testing.expect_value(t, equal_error, semantic.Error.None)
			testing.expect(t, equal)
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
