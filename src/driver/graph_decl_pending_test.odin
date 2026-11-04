package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_pending_collection_defers_only_direct_imports_and_whens :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nimport local \"core:fmt\"\nimport other \"core:mem\"\nX :: 1\nwhen true { Y :: 2 }\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	for deferred in ([?]bool{false, true}) {
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [8]semantic.Collected_Declaration
		result: semantic.Collection_Result
		error: semantic.Error
		if deferred {
			result, error = semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		} else {
			result, error = semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		}
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, result.count, 1)
		testing.expect_value(t, result.uncovered, 0 if deferred else 3)
		if !deferred {
			testing.expect_value(t, result.uncovered_kinds[int(syntax.Kind.Import_Declaration)], u64(2))
			testing.expect_value(t, result.uncovered_kinds[int(syntax.Kind.When_Statement)], u64(1))
			first_import := result.uncovered_first[int(syntax.Kind.Import_Declaration)]
			first_when := result.uncovered_first[int(syntax.Kind.When_Statement)]
			testing.expect_value(t, first_import, result.first)
			import_node, import_error := syntax.node(tree, first_import.id)
			when_node, when_error := syntax.node(tree, first_when.id)
			testing.expect_value(t, import_error, syntax.Error.None)
			testing.expect_value(t, when_error, syntax.Error.None)
			testing.expect_value(t, import_node.kind, syntax.Kind.Import_Declaration)
			testing.expect_value(t, when_node.kind, syntax.Kind.When_Statement)
			testing.expect_value(t, when_node.span, first_when.span)
			testing.expect(t, first_import.span.start < first_when.span.start)
		} else {
			testing.expect_value(t, result.uncovered_first[int(syntax.Kind.Import_Declaration)].id, syntax.Node_ID(0))
			testing.expect_value(t, result.uncovered_first[int(syntax.Kind.When_Statement)].id, syntax.Node_ID(0))
		}
		_, absent := semantic.lookup_name(artifact, file, "Y")
		testing.expect_value(t, absent, semantic.Error.Unresolved)
		semantic.destroy_artifact(&artifact)
	}
}
