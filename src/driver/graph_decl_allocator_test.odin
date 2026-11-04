package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3decl_allocator_default, m3decl_allocator_nil and m3decl_allocator_panic.
@(test)
retained_when_allocator_modes_use_injected_constants :: proc(t: ^testing.T) {
	for text in ([4]string{
		"package p\nwhen ODIN_DEFAULT_TO_NIL_ALLOCATOR { selected :: 1 }\n",
		"package p\nwhen (ODIN_DEFAULT_TO_NIL_ALLOCATOR) { selected :: 1 }\n",
		"package p\nwhen ODIN_DEFAULT_TO_PANIC_ALLOCATOR { selected :: 1 }\n",
		"package p\nwhen (ODIN_DEFAULT_TO_PANIC_ALLOCATOR) { selected :: 1 }\n",
	}) {
		for enabled in ([2]bool{false, true}) {
			bundle := check_text("allocator.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
			metadata := semantic.Retained_Universe_Metadata{
				nil_allocator_known = true, nil_allocator = enabled,
				panic_allocator_known = true, panic_allocator = enabled,
			}
			if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}, metadata), semantic.Error.None) {return}
			pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
			file, _ := semantic.artifact_scope(artifact, pkg, .File)
			initial: [1]semantic.Collected_Declaration
			collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, initial[:])
			if !testing.expect(t, collect_error == .None && collected.first_kind == .When_Statement) {return}
			files := [?]semantic.Retained_Declaration_File{
				{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
				 number_reader = {user_data = &bundle, decode = graph_decode_number_literal}},
			}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = collected.first.id, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator,
				declaration_files = files[:], conditional_sources_complete = true,
			}
			report: semantic.Uncovered_Report
			active: [1]semantic.Collected_Declaration
			count, error := semantic.retained_collect_when(input, active[:], &report)
			testing.expect(t, error == .None && count == (1 if enabled else 0))
			_, lookup_error := semantic.lookup_name(artifact, file, "selected")
			testing.expect_value(t, lookup_error, semantic.Error.None if enabled else semantic.Error.Unresolved)
		}
	}
}
