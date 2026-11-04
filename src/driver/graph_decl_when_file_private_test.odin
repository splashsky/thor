package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3decl_when_file_private and m3decl_when_private_universe.
@(test)
retained_when_ignores_other_file_private_names :: proc(t: ^testing.T) {
	for example in ([?]struct {other: string, selected, universe: bool}{
		{"package p\n@(private=\"file\") FLAG :: false\n", true, false},
		{"#+private file\npackage p\nFLAG :: false\n", true, false},
		{"package p\nwhen false { @(private=\"file\") FLAG :: false }\n", true, false},
		{"#+private file\npackage p\n@(private=\"package\") FLAG :: false\n", false, false},
		{"package p\nFLAG :: false\n", false, false},
		{"package p\n@(private=\"file\") ODIN_OS :: false\n", true, true},
		{"package p\nODIN_OS :: false\n", false, true},
	}) {
		text := "package p\n@(private=\"file\") FLAG :: true\nwhen FLAG { chosen :: 1 }\n"
		if example.universe {text = "package p\nwhen ODIN_OS == .Windows { chosen :: 1 }\n"}
		first := check_text("first.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		second := check_text("other.odin", example.other, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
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
			reader := semantic.Text_Literal_Reader{user_data = bundle, decode = graph_decode_text_literal}
			files[i] = {file = source.File_ID(i + 1), scope = scope, snapshot = bundle.snapshot, tree = trees[i], text_reader = reader}
			initial: [2]semantic.Collected_Declaration
			collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, scope, bundle.snapshot, trees[i], initial[:], reader)
			if !testing.expect_value(t, collect_error, semantic.Error.None) {return}
			if i == 0 {when_node = collected.first.id}
			for declaration in initial[:collected.count] {
				if !testing.expect_value(t, semantic.retained_register_declaration(checker, scope, declaration), semantic.Error.None) {return}
			}
		}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = trees[0], scope = files[0].scope, node = when_node, snapshot = first.snapshot,
			description = default_check_description(), scratch = context.allocator,
			text_reader = files[0].text_reader, declaration_files = files[:], conditional_sources_complete = true,
		}
		report: semantic.Uncovered_Report
		active: [1]semantic.Collected_Declaration
		count, error := semantic.retained_collect_when(input, active[:], &report)
		if example.selected {
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, count, 1)
		} else {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, count, 0)
		}
	}
}
