package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_syntax_matrix and m3generics_syntax_matrix_conflict.
@(test)
retained_generic_syntax_deduces_matrix_dimensions :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package p\nf :: proc(a: matrix[$R, $C]$T, b: matrix[R, C]T) {}\n",
		"package p\nf :: (proc(a: matrix[($R), ($C)]($T), b: matrix[(R), (C)](T)) {})\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		patterns: [2]syntax.Node_ID
		pattern_count := 0
		for node, index in nodes {
			if node.kind == .Matrix_Type && pattern_count < len(patterns) {
				patterns[pattern_count] = syntax.Node_ID(index + 1)
				pattern_count += 1
			}
		}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		scope, _ := semantic.artifact_scope(artifact, universe, .Package)
		symbol, _ := semantic.lookup_name(artifact, scope, "f32")
		element, _ := semantic.symbol_type(artifact, symbol)
		actual, _ := semantic.artifact_matrix(artifact, element, 2, 3)
		wrong, _ := semantic.artifact_matrix(artifact, element, 2, 4)
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		bindings: [3]semantic.Retained_Polymorphic_Syntax_Binding
		count := 0
		matched, error := semantic.retained_deduce_polymorphic_syntax(input, patterns[0], actual, bindings[:], &count, &report)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect(t, matched)
		testing.expect_value(t, count, 3)
		testing.expect_value(t, bindings[0].name, "R")
		testing.expect_value(t, bindings[0].count, u64(2))
		testing.expect_value(t, bindings[1].name, "C")
		testing.expect_value(t, bindings[1].count, u64(3))
		testing.expect_value(t, bindings[2].name, "T")
		matched, error = semantic.retained_deduce_polymorphic_syntax(input, patterns[1], wrong, bindings[:], &count, &report)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, matched, false)
		testing.expect_value(t, count, 3)
		testing.expect_value(t, bindings[1].count, u64(3))
		matched, error = semantic.retained_deduce_polymorphic_syntax(input, patterns[1], actual, bindings[:], &count, &report)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect(t, matched)
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
