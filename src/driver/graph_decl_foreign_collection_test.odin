package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_foreign_import_collection_preserves_visibility_and_uncovered :: proc(t: ^testing.T) {
	for example in ([?]struct{text: string, count: int, exported: bool, kind: syntax.Kind}{
		{"package p\nforeign import libc \"system:c\"\n", 1, false, .Region},
		{"package p\n@(export) foreign import libc \"system:c\"\n", 1, true, .Attributed_Declaration},
		{"package p\n@export foreign import libc \"system:c\"\n", 1, true, .Attributed_Declaration},
		{"package p\n@(unknown, export = missing) foreign import libc \"system:c\"\n", 1, true, .Attributed_Declaration},
		{"package p\nforeign import \"system:c\"\n", 0, false, .Region},
		{"package p\nforeign libc { ext :: proc() --- }\n", 0, false, .Region},
	}) {
		bundle := check_text("foreign.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		other, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [1]semantic.Collected_Declaration
		result, error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, error, semantic.Error.None) {return}
		testing.expect_value(t, result.count, example.count)
		testing.expect_value(t, result.uncovered, 1)
		testing.expect_value(t, result.first_kind, example.kind)
		symbol, lookup_error := semantic.lookup_name(artifact, file, "libc")
		if example.count == 0 {
			testing.expect_value(t, lookup_error, semantic.Error.Unresolved)
			continue
		}
		testing.expect_value(t, lookup_error, semantic.Error.None)
		testing.expect_value(t, symbol, declarations[0].symbol)
		kind, kind_error := semantic.symbol_kind(artifact, symbol)
		testing.expect_value(t, kind_error, semantic.Error.None)
		testing.expect_value(t, kind, semantic.Symbol_Kind.Library_Name)
		foreign_decl, foreign_error := syntax.node(tree, declarations[0].declaration)
		testing.expect_value(t, foreign_error, syntax.Error.None)
		testing.expect_value(t, foreign_decl.kind, syntax.Kind.Foreign_Import_Declaration)
		other_symbol, other_error := semantic.lookup_name(artifact, other, "libc")
		if example.exported {
			testing.expect_value(t, other_error, semantic.Error.None)
			testing.expect_value(t, other_symbol, symbol)
		} else {
			testing.expect_value(t, other_error, semantic.Error.Unresolved)
		}
	}
}

@(test)
retained_when_collects_only_active_foreign_imports :: proc(t: ^testing.T) {
	for example in ([?]struct{text: string, count: int, error: semantic.Error}{
		{"package p\nwhen true { foreign import libc \"system:c\" }\n", 1, .Uncovered_Construct},
		{"package p\nwhen false { foreign import libc \"system:c\" }\n", 0, .None},
	}) {
		bundle := check_text("when_foreign.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		declarations: [1]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) ||
		   !testing.expect_value(t, collected.first_kind, syntax.Kind.When_Statement) {return}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = collected.first.id,
			snapshot = bundle.snapshot, description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		count, error := semantic.retained_collect_when(input, declarations[:], &report)
		testing.expect_value(t, error, example.error)
		testing.expect_value(t, count, example.count)
		testing.expect_value(t, report.node_total, u64(example.count))
		_, lookup_error := semantic.lookup_name(artifact, file, "libc")
		testing.expect_value(t, lookup_error, semantic.Error.None if example.count == 1 else semantic.Error.Unresolved)
	}
}
