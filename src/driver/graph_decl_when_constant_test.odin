package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3decl_when_package_constants.
@(test)
retained_when_package_constant_dependencies_are_guarded :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, selected, preload: bool}{
		{"package p\nBASE :: ODIN_OS == .Windows\nFLAG :: BASE && #config(FEATURE, true)\nwhen FLAG && FLAG { selected :: 1 }\n", true, false},
		{"package p\nBASE :: (ODIN_OS == .Windows)\nFLAG :: ((BASE) && (#config((FEATURE), (true))))\nwhen (FLAG) && (FLAG) { selected :: 1 }\n", true, false},
		{"package p\nFLAG :: true\nwhen FLAG { selected :: 1 }\n", false, true},
		{"package p\nFLAG :: ODIN_OS == .Windows\nwhen FLAG { selected :: 1 }\nwhen false { ODIN_OS :: false }\n", false, false},
		{"package p\nFLAG :: true\nwhen FLAG { FLAG :: false }\n", false, false},
		{"package p\nFLAG :: OTHER\nOTHER :: FLAG\nwhen FLAG { selected :: 1 }\n", false, false},
	}) {
		bundle := check_text("conditional.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		initial: [4]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, initial[:])
		if !testing.expect(t, collect_error == .None && collected.first_kind == .When_Statement) {return}
		for declaration in initial[:collected.count] {
			if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None) {return}
		}

		@(test)
		retained_when_package_constant_uses_declaring_file :: proc(t: ^testing.T) {
			first := check_text("first.odin", "package p\nwhen (FLAG) { selected :: 1 }\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
			second := check_text("second.odin", "package p\nBASE :: ODIN_OS == .Windows\nFLAG :: BASE\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
			defer check_free(&first)
			defer check_free(&second)
			bundles := [?]^Check_Bundle{&first, &second}
			trees: [2]syntax.Tree
			defer for &tree in trees {syntax.destroy_tree(&tree)}
			for bundle, i in bundles {
				if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
				nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
				tree, error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
				if !testing.expect_value(t, error, syntax.Error.None) {return}
				trees[i] = tree
			}
			artifact, artifact_error := semantic.create_artifact(context.allocator)
			if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
			defer semantic.destroy_artifact(&artifact)
			checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
			if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
			defer semantic.destroy_retained_checker(&checker)
			universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
			if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
			pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
			files: [2]semantic.Retained_Declaration_File
			when_node := syntax.Node_ID(0)
			for bundle, i in bundles {
				scope, scope_error := semantic.artifact_scope(artifact, pkg, .File)
				if !testing.expect_value(t, scope_error, semantic.Error.None) {return}
				files[i] = {file = source.File_ID(i + 1), scope = scope, snapshot = bundle.snapshot, tree = trees[i]}
				initial: [2]semantic.Collected_Declaration
				collected, collect_error := semantic.collect_file_declarations(artifact, pkg, scope, bundle.snapshot, trees[i], initial[:])
				if !testing.expect_value(t, collect_error, semantic.Error.None) {return}
				if i == 0 {when_node = collected.first.id}
				for declaration in initial[:collected.count] {
					if !testing.expect_value(t, semantic.retained_register_declaration(checker, scope, declaration), semantic.Error.None) {return}
				}
			}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = trees[0], scope = files[0].scope, node = when_node, snapshot = first.snapshot,
				description = default_check_description(), scratch = context.allocator,
				declaration_files = files[:], conditional_sources_complete = true,
			}
			report: semantic.Uncovered_Report
			active: [1]semantic.Collected_Declaration
			count, error := semantic.retained_collect_when(input, active[:], &report)
			testing.expect(t, error == .None && count == 1)
		}
		files := [?]semantic.Retained_Declaration_File{
			{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
			 number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			 text_reader = {user_data = &bundle, decode = graph_decode_text_literal}},
		}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = collected.first.id, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator,
			number_reader = files[0].number_reader, text_reader = files[0].text_reader,
			declaration_files = files[:], conditional_sources_complete = true, unverified_package_scope = true,
		}
		report: semantic.Uncovered_Report
		if example.preload {
			symbol, lookup_error := semantic.lookup_name(artifact, file, "FLAG")
			if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
			preload_input := input
			preload_input.unverified_package_scope = false
			_, resolve_error := semantic.retained_resolve_declaration(preload_input, symbol, &report)
			if !testing.expect_value(t, resolve_error, semantic.Error.None) {return}
		}
		active: [2]semantic.Collected_Declaration
		count, error := semantic.retained_collect_when(input, active[:], &report)
		if example.selected {
			testing.expect(t, error == .None && count == 1)
		} else {
			testing.expect(t, error == .Uncovered_Construct && count == 0)
		}
	}
}
