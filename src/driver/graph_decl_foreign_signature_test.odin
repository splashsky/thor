package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_foreign_procedure_prepares_inherited_signature :: proc(t: ^testing.T) {
	text := "package p\n@(default_calling_convention=\"contextless\") foreign { first :: proc(x: int) -> int ---; second :: proc \"odin\" () ---; third :: proc(x: missing) --- }\n"
	bundle := check_text("foreign_signature.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	declarations: [3]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
	if !testing.expect(t, collect_error == .None && collected.count == 3) {return}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
		declaration_files = files[:], text_reader = reader,
		description = default_check_description(), scratch = context.allocator,
	}

	@(test)
	retained_foreign_variable_prepares_explicit_type :: proc(t: ^testing.T) {
		text := "package p\nforeign { left, right: ^int; callback: proc(); inferred := 3 }\n"
		bundle := check_text("foreign_variable_type.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [4]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect(t, collect_error == .None && collected.count == 4) {return}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
			declaration_files = files[:], description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		first := semantic.Type_ID(0)
		for declaration, index in declarations {
			if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
			input.node = declaration.declaration
			type, error := semantic.retained_prepare_foreign_variable_type(input, declaration.symbol, &report)
			if index == 3 {
				testing.expect(t, error == .Uncovered_Construct && type == 0)
				continue
			}
			if !testing.expect(t, error == .None && type != 0) {return}
			info, info_error := semantic.type_info(artifact, type)
			if !testing.expect_value(t, info_error, semantic.Error.None) {return}
			testing.expect_value(t, info.kind, semantic.Type_Kind.Proc if index == 2 else semantic.Type_Kind.Pointer)
			if index == 0 {first = type}
			if index == 1 {
				equal, equal_error := semantic.types_equal(artifact, first, type)
				testing.expect(t, equal_error == .None && equal)
			}
			if index == 2 {
				head, found := semantic.proc_calling_head(artifact, type, context.allocator)
				testing.expect(t, found && head == "proc \"cdecl\" ")
				delete(head, context.allocator)
			}
			stored, stored_error := semantic.symbol_type(artifact, declaration.symbol)
			testing.expect(t, stored_error == .None && stored == 0)
		}
	}
	for node, index in nodes {
		if node.kind == .Foreign_Block_Declaration {input.node = syntax.Node_ID(index + 1)}
	}
	report: semantic.Uncovered_Report
	attributes, valid, attributes_error := semantic.retained_check_foreign_block_attributes(input, &report)
	if !testing.expect(t, attributes_error == .None && valid && attributes.default_convention == "contextless") {return}
	for declaration, index in declarations {
		if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
		input.node = declaration.declaration
		signature, error := semantic.retained_prepare_foreign_procedure(input, declaration.symbol, attributes, &report)
		if index == 2 {
			testing.expect(t, error == .Uncovered_Construct && signature == 0)
			continue
		}
		if !testing.expect(t, error == .None && signature != 0) {return}
		testing.expect_value(t, semantic.proc_is_contextless(artifact, signature), index == 0)
		stored, stored_error := semantic.symbol_type(artifact, declaration.symbol)
		testing.expect(t, stored_error == .None && stored == 0)
	}
}
