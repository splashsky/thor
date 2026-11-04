package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_when_lookup_accepts_proven_bindings_without_complete_scope :: proc(t: ^testing.T) {
	for example in ([?]struct {attested, unverified, covered: bool}{
		{false, false, false},
		{true, true, true},
		{true, false, true},
	}) {
		text := "package p\nwhen (ODIN_OS) == (.Windows) { selected :: 1 }\n"
		bundle := check_text("conditional.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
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
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		initial: [1]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, initial[:])
		if !testing.expect(t, collect_error == .None && collected.first_kind == .When_Statement) {return}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = collected.first.id, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
			conditional_sources_complete = example.attested, unverified_package_scope = example.unverified,
		}

		@(test)
		retained_when_import_still_needs_target_scope_proof :: proc(t: ^testing.T) {
			text := "package p\nimport intrinsics \"base:intrinsics\"\nwhen intrinsics.type_is_integer(int) { selected :: 1 }\n"
			bundle := check_text("conditional.odin", text, context.allocator, Build_Config{"windows", "amd64"},
			                     inspect_package = true, file_id = 1, keep_parsed = true)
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
			pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
			intrinsics, _ := semantic.artifact_scope(artifact, universe, .Package)
			file, _ := semantic.artifact_scope(artifact, pkg, .File)
			if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
			if !testing.expect_value(t, semantic.retained_initialize_intrinsics(checker, intrinsics), semantic.Error.None) {return}
			for node in nodes {
				if node.kind != .Name {continue}
				parent, parent_error := syntax.node(tree, node.parent)
				if parent_error == .None && parent.kind == .Import_Declaration {
					_, import_error := semantic.collect_retained_import(checker, file, intrinsics, "intrinsics", node.span)
					if !testing.expect_value(t, import_error, semantic.Error.None) {return}
				}
			}
			initial: [1]semantic.Collected_Declaration
			collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, initial[:])
			if !testing.expect(t, collect_error == .None && collected.first_kind == .Import_Declaration) {return}
			when_node := syntax.Node_ID(0)
			for node, i in nodes {
				if node.kind == .When_Statement {when_node = syntax.Node_ID(i + 1)}
			}
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = when_node, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
				conditional_sources_complete = true, unverified_package_scope = true,
			}
			report: semantic.Uncovered_Report
			active: [1]semantic.Collected_Declaration
			count, error := semantic.retained_collect_when(input, active[:], &report)
			testing.expect(t, error == .Uncovered_Construct && count == 0)
			input.unverified_package_scope = false
			report = {}
			count, error = semantic.retained_collect_when(input, active[:], &report)
			testing.expect(t, error == .None && count == 1)
		}
		report: semantic.Uncovered_Report
		active: [1]semantic.Collected_Declaration
		count, error := semantic.retained_collect_when(input, active[:], &report)
		if example.covered {
			testing.expect(t, error == .None && count == 1)
		} else {
			testing.expect(t, error == .Uncovered_Construct && count == 0)
		}
	}
}
