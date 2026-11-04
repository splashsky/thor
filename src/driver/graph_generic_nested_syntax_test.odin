package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_syntax_nested_map and its wrapped form.
@(test)
retained_generic_syntax_deduces_nested_map_pointer :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package p\nf :: proc(a: map[$K]^[$N]$T) {}\n",
		"package p\nf :: (proc(a: (map[($K)](^[($N)]($T)))) {})\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		pattern := syntax.Node_ID(0)
		for node, index in nodes {if node.kind == .Map_Type {pattern = syntax.Node_ID(index + 1)}}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		scope, _ := semantic.artifact_scope(artifact, 0, .Package)
		key, _ := semantic.artifact_integer(artifact, true, 64)
		element, _ := semantic.artifact_integer(artifact, true, 32)
		array, _ := semantic.artifact_array(artifact, element, 3)
		pointer, _ := semantic.artifact_pointer(artifact, array)
		actual, _ := semantic.artifact_map(artifact, key, pointer)
		other_array, _ := semantic.artifact_array(artifact, element, 4)
		other_pointer, _ := semantic.artifact_pointer(artifact, other_array)
		other, _ := semantic.artifact_map(artifact, key, other_pointer)
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		bindings: [3]semantic.Retained_Polymorphic_Syntax_Binding
		count := 0
		matched, error := semantic.retained_deduce_polymorphic_syntax(input, pattern, actual, bindings[:2], &count, &report)
		testing.expect_value(t, error, semantic.Error.Too_Small)
		testing.expect_value(t, matched, false)
		testing.expect_value(t, count, 0)
		matched, error = semantic.retained_deduce_polymorphic_syntax(input, pattern, actual, bindings[:], &count, &report)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect(t, matched)
		testing.expect_value(t, count, 3)
		testing.expect_value(t, bindings[0].name, "K")
		testing.expect_value(t, bindings[0].type, key)
		testing.expect_value(t, bindings[1].name, "N")
		testing.expect_value(t, bindings[1].count, u64(3))
		testing.expect_value(t, bindings[2].name, "T")
		testing.expect_value(t, bindings[2].type, element)
		matched, error = semantic.retained_deduce_polymorphic_syntax(input, pattern, other, bindings[:], &count, &report)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, matched, false)
		testing.expect_value(t, count, 3)
		testing.expect_value(t, bindings[1].count, u64(3))
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
