package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_syntax_specialized_slice and m3generics_syntax_plain_distinct_slice.
@(test)
retained_generic_specialization_preserves_distinct_type :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package p\nf :: proc(a: $T/[]$E, b: []$F) {}\n",
		"package p\nf :: (proc(a: ($T/([]($E))), b: ([]($F))) {})\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		specialized, plain := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, index in nodes {
			if node.kind == .Polymorphic_Type && node.span.end - node.span.start >= 3 &&
			   text[int(node.span.start):int(node.span.start) + 3] == "$T/" {
				specialized = syntax.Node_ID(index + 1)
			}
			if node.kind == .Slice_Type {plain = syntax.Node_ID(index + 1)}
		}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		scope, _ := semantic.artifact_scope(artifact, 0, .Package)
		element, _ := semantic.artifact_integer(artifact, true, 32)
		slice, _ := semantic.artifact_slice(artifact, element)
		named, _ := semantic.artifact_distinct(artifact, slice)
		other_element, _ := semantic.artifact_integer(artifact, true, 64)
		other_slice, _ := semantic.artifact_slice(artifact, other_element)
		other_named, _ := semantic.artifact_distinct(artifact, other_slice)
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		bindings: [3]semantic.Retained_Polymorphic_Syntax_Binding
		count := 0
		matched, error := semantic.retained_deduce_polymorphic_syntax(input, specialized, named, bindings[:], &count, &report)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect(t, matched)
		testing.expect_value(t, count, 2)
		testing.expect_value(t, bindings[0].name, "E")
		testing.expect_value(t, bindings[0].type, element)
		testing.expect_value(t, bindings[1].name, "T")
		testing.expect_value(t, bindings[1].type, named)
		matched, error = semantic.retained_deduce_polymorphic_syntax(input, specialized, other_named, bindings[:], &count, &report)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, matched, false)
		testing.expect_value(t, count, 2)
		testing.expect_value(t, bindings[1].type, named)
		_, error = semantic.retained_deduce_polymorphic_syntax(input, plain, named, bindings[:], &count, &report)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, count, 2)
		matched, error = semantic.retained_deduce_polymorphic_syntax(input, plain, slice, bindings[:], &count, &report)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect(t, matched)
		testing.expect_value(t, count, 3)
		testing.expect_value(t, bindings[2].name, "F")
		testing.expect_value(t, bindings[2].type, element)
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
